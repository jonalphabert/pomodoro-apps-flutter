// Bootstrap, loading/error states and navigation shell.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/app.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/app/router/app_router.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/features/music/domain/media_library_port.dart';
import 'package:focusflow/features/settings/domain/app_settings.dart';
import 'package:focusflow/features/settings/domain/settings_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_clock.dart';
import '../helpers/fake_media_library.dart';
import '../helpers/session_harness.dart';
import '../helpers/test_database.dart';

class _ControllableRepo implements SettingsRepository {
  _ControllableRepo(this.loadImpl);
  Future<AppSettings> Function() loadImpl;
  @override
  Future<AppSettings> load() => loadImpl();
  @override
  Future<void> save(AppSettings settings) async {}
}

Widget _app(List<Override> overrides) => ProviderScope(
  overrides: overrides,
  retry: (_, _) => null,
  child: const FocusFlowApp(),
);

void main() {
  group('startup states', () {
    testWidgets('shows loading, then the shell', (tester) async {
      final gate = Completer<AppSettings>();
      final repo = _ControllableRepo(() => gate.future);
      await tester.pumpWidget(
        _app([
          settingsRepositoryProvider.overrideWithValue(repo),
          sessionRepositoryProvider.overrideWithValue(
            InMemorySessionRepository(),
          ),
          sessionClockProvider.overrideWithValue(FakeSessionClock()),
        ]),
      );
      expect(find.bySemanticsLabel('Loading FocusFlow'), findsOneWidget);
      gate.complete(AppSettings.defaults);
      await tester.pumpAndSettle();
      expect(find.text('Focus'), findsWidgets);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('shows a safe error with retry, and retry recovers', (
      tester,
    ) async {
      var fail = true;
      final repo = _ControllableRepo(() async {
        if (fail) throw StateError('disk I/O error at /data/user/0/x.db');
        return AppSettings.defaults;
      });
      await tester.pumpWidget(
        _app([
          settingsRepositoryProvider.overrideWithValue(repo),
          sessionRepositoryProvider.overrideWithValue(
            InMemorySessionRepository(),
          ),
          sessionClockProvider.overrideWithValue(FakeSessionClock()),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('FocusFlow could not start'), findsOneWidget);
      expect(find.textContaining('/data/'), findsNothing); // no internals in UI
      fail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
    });
  });

  group('navigation shell (real in-memory DB)', () {
    late AppDatabase db;
    setUp(() => db = memoryDatabase());
    tearDown(() => db.close());

    Future<void> pumpShell(WidgetTester tester, {String? initial}) async {
      await tester.pumpWidget(
        _app([
          appDatabaseProvider.overrideWithValue(db),
          sessionClockProvider.overrideWithValue(FakeSessionClock()),
          // The real channel never answers under flutter_test.
          mediaLibraryProvider.overrideWithValue(
            FakeMediaLibrary(permission: MediaPermission.notGranted),
          ),
          if (initial != null)
            appRouterProvider.overrideWith(
              (ref) => buildRouter(initialLocation: initial),
            ),
        ]),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('three tabs switch between placeholder screens', (
      tester,
    ) async {
      await pumpShell(tester);
      // The Focus tab is the Phase 4 setup, restored from saved settings.
      expect(find.text('Start focus'), findsOneWidget);
      expect(find.text('2 h total'), findsOneWidget);
      await tester.tap(find.text('Music'));
      await tester.pumpAndSettle();
      expect(find.text('Use music you already own'), findsOneWidget);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Theme'), findsOneWidget);
      // Exactly three destinations (Design_System §5).
      expect(find.byType(NavigationDestination), findsNWidgets(3));
    });

    testWidgets(
      'theme selection persists and re-themes without losing the route',
      (tester) async {
        await pumpShell(tester);
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Theme'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dark'));
        await tester.pumpAndSettle();
        // Still on the theme page, now dark.
        expect(find.text('High Contrast Dark'), findsOneWidget);
        final ctx = tester.element(find.text('High Contrast Dark'));
        expect(Theme.of(ctx).brightness, Brightness.dark);
        final row = await db.select(db.settings).getSingle();
        expect(row.themeId, 'dark');
        // Shell state survived: Settings is still the selected tab.
        final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(bar.selectedIndex, 2);
      },
    );

    testWidgets('developer gallery route is absent when dev routes are off', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app([
          appDatabaseProvider.overrideWithValue(db),
          appRouterProvider.overrideWith(
            (ref) => buildRouter(
              initialLocation: '/dev/gallery',
              includeDevRoutes: false,
            ),
          ),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('Page not found'), findsOneWidget);
      expect(find.text('Component gallery'), findsNothing);
    });

    testWidgets('unknown route shows not-found with a way home', (
      tester,
    ) async {
      await pumpShell(tester, initial: '/does-not-exist');
      expect(find.text('Page not found'), findsOneWidget);
      await tester.tap(find.text('Back to Focus'));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('playlist route validates its id parameter', (tester) async {
      await pumpShell(tester, initial: '/music/playlists/not-a-uuid');
      expect(find.text('Playlist not found'), findsOneWidget);
    });

    testWidgets('valid but unknown playlist id shows not-found', (
      tester,
    ) async {
      await pumpShell(
        tester,
        initial: '/music/playlists/123e4567-e89b-42d3-a456-426614174000',
      );
      expect(find.text('Playlist not found'), findsOneWidget);
    });

    testWidgets('route guard: /session without a session goes to setup', (
      tester,
    ) async {
      final open = ValueNotifier<bool>(false);
      addTearDown(open.dispose);
      await tester.pumpWidget(
        _app([
          appDatabaseProvider.overrideWithValue(db),
          appRouterProvider.overrideWith(
            (ref) =>
                buildRouter(initialLocation: '/session', sessionOpen: open),
          ),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('Start focus'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
    });
  });
}
