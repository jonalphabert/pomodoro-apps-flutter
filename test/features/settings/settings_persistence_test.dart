// Settings repository + controller (Database_local.md §2; PRD §3/§7 defaults).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/core/design/theme/theme_registry.dart';
import 'package:focusflow/core/error/app_failure.dart';
import 'package:focusflow/features/settings/application/settings_controller.dart';
import 'package:focusflow/features/settings/data/drift_settings_repository.dart';
import 'package:focusflow/features/settings/domain/app_settings.dart';

import '../../helpers/test_database.dart';

void main() {
  group('AppSettings domain', () {
    test('defaults equal the SQL defaults and are valid', () {
      expect(AppSettings.defaults.validate(), isEmpty);
      expect(AppSettings.defaults.focusSeconds, 1500);
      expect(AppSettings.defaults.keepAwake, isTrue);
      expect(AppSettings.defaults.dndEnabled, isFalse);
    });

    test('validation mirrors the CHECK constraints', () {
      expect(const AppSettings(focusSeconds: 59).validate(), isNotEmpty);
      expect(const AppSettings(focusSeconds: 10860).validate(), isNotEmpty);
      expect(const AppSettings(focusSeconds: 90).validate(), isNotEmpty);
      expect(const AppSettings(breakSeconds: 3660).validate(), isNotEmpty);
      expect(const AppSettings(cycles: 0).validate(), isNotEmpty);
      expect(const AppSettings(musicGain: -0.1).validate(), isNotEmpty);
      expect(
        const AppSettings(
          focusSeconds: 10800,
          breakSeconds: 3600,
          cycles: 20,
        ).validate(),
        isEmpty,
      );
    });

    test(
      'stores any non-empty theme id verbatim (fallback is the registry)',
      () {
        expect(const AppSettings(themeId: 'premium_gold').validate(), isEmpty);
        expect(const AppSettings(themeId: '').validate(), isNotEmpty);
        expect(AppSettings.defaults.themeId, AppSettings.defaultThemeId);
      },
    );
  });

  group('DriftSettingsRepository', () {
    late AppDatabase db;
    late DriftSettingsRepository repo;
    setUp(() {
      db = memoryDatabase();
      repo = DriftSettingsRepository(db);
    });
    tearDown(() => db.close());

    test('loads seeded defaults', () async {
      expect(await repo.load(), AppSettings.defaults);
    });

    test('save then load round-trips every field', () async {
      const s = AppSettings(
        themeId: ThemeIds.highContrastDark,
        presetId: PresetId.custom,
        focusSeconds: 3000,
        breakSeconds: 600,
        cycles: 3,
        musicGain: 0.5,
        cueGain: 0.25,
        cueEnabled: false,
        hapticEnabled: true,
        dndEnabled: true,
        keepAwake: false,
        focusShuffle: true,
      );
      await repo.save(s);
      expect(await repo.load(), s);
    });

    test(
      'invalid settings are rejected before SQL with a validation failure',
      () async {
        await expectLater(
          repo.save(const AppSettings(cycles: 99)),
          throwsA(
            isA<AppFailure>().having(
              (f) => f.kind,
              'kind',
              FailureKind.validation,
            ),
          ),
        );
        expect((await repo.load()).cycles, 4);
      },
    );

    test(
      'dangling playlist reference maps to a database failure (FK enforced)',
      () async {
        await expectLater(
          repo.save(
            AppSettings.defaults.copyWith(focusPlaylistId: () => 'missing'),
          ),
          throwsA(
            isA<AppFailure>().having(
              (f) => f.kind,
              'kind',
              FailureKind.database,
            ),
          ),
        );
      },
    );

    test('missing singleton is reported, not silently recreated', () async {
      await db.customStatement('DELETE FROM settings');
      await expectLater(repo.load(), throwsA(isA<AppFailure>()));
    });

    test('persists across reopen of the same file', () async {
      final t = tempFileDatabase();
      addTearDown(() => t.dir.deleteSync(recursive: true));
      final a = t.open();
      await DriftSettingsRepository(a)
          .save(AppSettings.defaults.copyWith(themeId: ThemeIds.dark));
      await a.close();
      final b = t.open();
      expect((await DriftSettingsRepository(b).load()).themeId, ThemeIds.dark);
      await b.close();
    });
  });

  group('SettingsController via provider overrides', () {
    late AppDatabase db;
    late ProviderContainer container;
    setUp(() {
      db = memoryDatabase();
      container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        retry: (_, _) => null,
      );
    });
    tearDown(() async {
      container.dispose();
      await db.close();
    });

    test('loads and updates', () async {
      expect(
        await container.read(settingsControllerProvider.future),
        AppSettings.defaults,
      );
      await container
          .read(settingsControllerProvider.notifier)
          .change((s) => s.copyWith(themeId: ThemeIds.dark));
      expect(
        container.read(settingsControllerProvider).value?.themeId,
        ThemeIds.dark,
      );
      expect((await DriftSettingsRepository(db).load()).themeId, ThemeIds.dark);
    });

    test('concurrent changes of different fields are serialised', () async {
      await container.read(settingsControllerProvider.future);
      final notifier = container.read(settingsControllerProvider.notifier);
      // Not awaited in between: each must apply to the previous result.
      final a = notifier.change((s) => s.copyWith(themeId: ThemeIds.pastel));
      final b = notifier.change((s) => s.copyWith(keepAwake: false));
      final c = notifier.change((s) => s.copyWith(cycles: 6));
      await Future.wait([a, b, c]);
      final stored = await DriftSettingsRepository(db).load();
      expect(stored.themeId, ThemeIds.pastel);
      expect(stored.keepAwake, isFalse);
      expect(stored.cycles, 6);
    });

    test('a failed change does not block later changes', () async {
      await container.read(settingsControllerProvider.future);
      final notifier = container.read(settingsControllerProvider.notifier);
      final bad = notifier.change((s) => s.copyWith(cycles: 0));
      final good = notifier.change((s) => s.copyWith(cycles: 5));
      await expectLater(bad, throwsA(isA<AppFailure>()));
      await good;
      expect((await DriftSettingsRepository(db).load()).cycles, 5);
    });

    test('failed save keeps previous state', () async {
      await container.read(settingsControllerProvider.future);
      await expectLater(
        container
            .read(settingsControllerProvider.notifier)
            .change((s) => s.copyWith(cycles: 0)),
        throwsA(isA<AppFailure>()),
      );
      expect(
        container.read(settingsControllerProvider).value,
        AppSettings.defaults,
      );
    });
  });
}
