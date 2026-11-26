// ThemeController: persistence via the settings repository, fallback, rapid
// selections and failure handling (PRD P-07, §7; Architecture §6).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/core/design/theme/theme_registry.dart';
import 'package:focusflow/core/error/app_failure.dart';
import 'package:focusflow/features/settings/application/settings_controller.dart';
import 'package:focusflow/features/settings/data/drift_settings_repository.dart';
import 'package:focusflow/features/settings/domain/app_settings.dart';
import 'package:focusflow/features/settings/domain/settings_repository.dart';
import 'package:focusflow/features/themes/application/theme_controller.dart';

import '../../helpers/test_database.dart';

/// In-memory repository whose saves can be delayed or failed per theme ID.
class _ScriptedRepo implements SettingsRepository {
  _ScriptedRepo([AppSettings initial = AppSettings.defaults])
    : stored = initial;

  AppSettings stored;
  final saves = <String>[];
  final failIds = <String>{};
  final gates = <String, Completer<void>>{};

  @override
  Future<AppSettings> load() async => stored;

  @override
  Future<void> save(AppSettings s) async {
    saves.add(s.themeId);
    final gate = gates[s.themeId];
    if (gate != null) await gate.future;
    if (failIds.contains(s.themeId)) {
      throw const AppFailure(FailureKind.database, debugDetail: 'disk full');
    }
    stored = s;
  }
}

ProviderContainer _container(SettingsRepository repo) {
  final c = ProviderContainer(
    overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
    retry: (_, _) => null,
  );
  addTearDown(c.dispose);
  return c;
}

Future<ProviderContainer> _loaded(SettingsRepository repo) async {
  final c = _container(repo);
  // Keep the controller alive and listening like the app does.
  c.listen(themeControllerProvider, (_, _) {});
  await c.read(settingsControllerProvider.future);
  return c;
}

void main() {
  test('before settings load, Light is used; then the saved theme', () async {
    final repo = _ScriptedRepo(const AppSettings(themeId: ThemeIds.pastel));
    final c = _container(repo);
    c.listen(themeControllerProvider, (_, _) {});
    expect(c.read(themeControllerProvider).themeId, ThemeIds.light);
    await c.read(settingsControllerProvider.future);
    expect(c.read(themeControllerProvider).themeId, ThemeIds.pastel);
    expect(c.read(activeThemeProvider), same(ThemeRegistry.pastel));
  });

  test('unknown stored id falls back to Light and is flagged', () async {
    final repo = _ScriptedRepo(const AppSettings(themeId: 'retro_gold'));
    final c = await _loaded(repo);
    final s = c.read(themeControllerProvider);
    expect(s.themeId, ThemeIds.light);
    expect(s.storedIdUnavailable, isTrue);
    expect(
      repo.saves,
      isEmpty,
      reason: 'fallback never rewrites the stored id',
    );
  });

  test('select applies immediately, then persists the stable id', () async {
    final repo = _ScriptedRepo();
    repo.gates[ThemeIds.dark] = Completer<void>();
    final c = await _loaded(repo);
    final done = c.read(themeControllerProvider.notifier).select(ThemeIds.dark);
    // Applied before the save commits.
    expect(c.read(themeControllerProvider).themeId, ThemeIds.dark);
    expect(c.read(themeControllerProvider).saving, isTrue);
    expect(repo.stored.themeId, ThemeIds.light);
    repo.gates[ThemeIds.dark]!.complete();
    await done;
    expect(repo.stored.themeId, ThemeIds.dark);
    expect(c.read(themeControllerProvider).saving, isFalse);
  });

  test('unknown ids are rejected and nothing changes', () async {
    final repo = _ScriptedRepo();
    final c = await _loaded(repo);
    expect(
      () => c.read(themeControllerProvider.notifier).select('cyberpunk'),
      throwsArgumentError,
    );
    expect(c.read(themeControllerProvider).themeId, ThemeIds.light);
    expect(repo.saves, isEmpty);
  });

  test(
    'rapid selections coalesce; the newest wins on screen and on disk',
    () async {
      final repo = _ScriptedRepo();
      repo.gates[ThemeIds.dark] = Completer<void>();
      final c = await _loaded(repo);
      final n = c.read(themeControllerProvider.notifier);
      final seen = <String>[];
      c.listen(themeControllerProvider, (_, s) => seen.add(s.themeId));

      final f1 = n.select(ThemeIds.dark); // in flight (gated)
      final f2 = n.select(ThemeIds.pastel); // queued, superseded
      final f3 = n.select(ThemeIds.highContrastDark); // queued, newest
      expect(
        c.read(themeControllerProvider).themeId,
        ThemeIds.highContrastDark,
      );

      repo.gates[ThemeIds.dark]!.complete();
      await Future.wait([f1, f2, f3]);

      expect(repo.saves, [ThemeIds.dark, ThemeIds.highContrastDark]);
      expect(repo.stored.themeId, ThemeIds.highContrastDark);
      expect(
        c.read(themeControllerProvider).themeId,
        ThemeIds.highContrastDark,
      );
      // The committed intermediate (dark) never flashed back on screen.
      final afterNewest = seen.skipWhile(
        (id) => id != ThemeIds.highContrastDark,
      );
      expect(
        afterNewest.every((id) => id == ThemeIds.highContrastDark),
        isTrue,
      );
    },
  );

  test(
    'failure of the newest selection reverts to the last saved theme',
    () async {
      final repo = _ScriptedRepo(const AppSettings(themeId: ThemeIds.dark));
      repo.failIds.add(ThemeIds.pastel);
      final c = await _loaded(repo);
      await c.read(themeControllerProvider.notifier).select(ThemeIds.pastel);
      final s = c.read(themeControllerProvider);
      expect(s.themeId, ThemeIds.dark);
      expect(s.saveFailure?.kind, FailureKind.database);
      expect(s.saveFailure!.userMessage, isNot(contains('disk full')));
      expect(repo.stored.themeId, ThemeIds.dark);
      c.read(themeControllerProvider.notifier).acknowledgeFailure();
      expect(c.read(themeControllerProvider).saveFailure, isNull);
    },
  );

  test('a stale failure never overwrites a newer selection', () async {
    final repo = _ScriptedRepo();
    repo.failIds.add(ThemeIds.dark);
    repo.gates[ThemeIds.dark] = Completer<void>();
    final c = await _loaded(repo);
    final n = c.read(themeControllerProvider.notifier);
    final f1 = n.select(ThemeIds.dark); // will fail
    final f2 = n.select(ThemeIds.pastel); // newer, succeeds
    repo.gates[ThemeIds.dark]!.complete();
    await Future.wait([f1, f2]);
    final s = c.read(themeControllerProvider);
    expect(s.themeId, ThemeIds.pastel);
    expect(s.saveFailure, isNull);
    expect(repo.stored.themeId, ThemeIds.pastel);
  });

  test(
    'theme changes do not touch other settings (serialised writes)',
    () async {
      final db = memoryDatabase();
      addTearDown(db.close);
      final c = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        retry: (_, _) => null,
      );
      addTearDown(c.dispose);
      c.listen(themeControllerProvider, (_, _) {});
      await c.read(settingsControllerProvider.future);
      final theme = c
          .read(themeControllerProvider.notifier)
          .select(ThemeIds.highContrastLight);
      final awake = c
          .read(settingsControllerProvider.notifier)
          .change((s) => s.copyWith(keepAwake: false));
      await Future.wait([theme, awake]);
      final row = await db.select(db.settings).getSingle();
      expect(row.themeId, ThemeIds.highContrastLight);
      expect(row.keepAwake, 0);
    },
  );

  test('selection survives an app restart (same database file)', () async {
    final t = tempFileDatabase();
    addTearDown(() => t.dir.deleteSync(recursive: true));

    Future<ProviderContainer> boot(AppDatabase db) async {
      final c = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        retry: (_, _) => null,
      );
      c.listen(themeControllerProvider, (_, _) {});
      await c.read(settingsControllerProvider.future);
      return c;
    }

    final db1 = t.open();
    final c1 = await boot(db1);
    await c1.read(themeControllerProvider.notifier).select(ThemeIds.pastel);
    c1.dispose();
    await db1.close();

    final db2 = t.open();
    final c2 = await boot(db2);
    expect(c2.read(themeControllerProvider).themeId, ThemeIds.pastel);
    expect((await DriftSettingsRepository(db2).load()).themeId, 'pastel');
    c2.dispose();
    await db2.close();
  });
}
