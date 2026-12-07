// Setup → Active → Stop / Completion → Recovery through the real app shell,
// router guard and coordinator, with fake time (Testing T01–T06, T13,
// T20, T21, T24, T30).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/app.dart';
import 'package:focusflow/app/orientation/preferred_orientation.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/core/clock/clock.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/core/design/design_system.dart';
import 'package:focusflow/core/logging/app_logger.dart';
import 'package:focusflow/core/platform/orientation_port.dart';
import 'package:focusflow/features/pomodoro/domain/session_repository.dart';
import 'package:focusflow/features/pomodoro/domain/timer_engine.dart';
import 'package:focusflow/features/pomodoro/presentation/session_screen.dart';
import 'package:focusflow/features/themes/application/theme_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/design_harness.dart';
import '../../../helpers/fake_clock.dart';
import '../../../helpers/fake_player.dart';
import '../../../helpers/session_harness.dart';
import '../../../helpers/test_database.dart';

/// Scrolls [finder] into view first (scrollable layouts at large text).
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

class RecordingOrientationPort implements OrientationPort {
  final calls = <OrientationPreference>[];
  @override
  Future<void> apply(OrientationPreference preference) async =>
      calls.add(preference);
}

class _InvalidRepo extends InMemorySessionRepository {
  bool cleared = false;
  @override
  Future<StoredSession> load() async => cleared
      ? const NoStoredSession()
      : const InvalidStoredSession(
          reason: 'config_json is not JSON',
          sessionId: 'x',
        );
  @override
  Future<ClearOutcome> clear(String? sessionId) async {
    cleared = true;
    return ClearOutcome.cleared;
  }
}

class Harness {
  Harness(this.db, {SessionRepository? repo, FakeSessionClock? clock})
    : repo = repo ?? InMemorySessionRepository(),
      clock = clock ?? FakeSessionClock() {
    scheduler = FakeScheduler(this.clock, settle: flushMicrotasks);
  }

  final AppDatabase db;
  final SessionRepository repo;
  final FakeSessionClock clock;
  late final FakeScheduler scheduler;
  final cues = RecordingCueSink();
  final orientation = RecordingOrientationPort();
  final cuePlayer = FakeCuePlayer();
  int _ids = 0;

  List<Override> get overrides => [
    appDatabaseProvider.overrideWithValue(db),
    sessionRepositoryProvider.overrideWithValue(repo),
    sessionClockProvider.overrideWithValue(clock),
    tickSchedulerProvider.overrideWithValue(scheduler),
    cueSinkProvider.overrideWithValue(cues),
    orientationPortProvider.overrideWithValue(orientation),
    sessionIdGeneratorProvider.overrideWithValue(() => 'w-${++_ids}'),
    // Phase 7: no plugin audio in widget tests.
    cuePlayerProvider.overrideWithValue(cuePlayer),
    audioFocusProvider.overrideWithValue(FakeAudioFocus()),
  ];

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        retry: (_, _) => null,
        child: const FocusFlowApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> advance(WidgetTester tester, int ms) async {
    await scheduler.advance(ms);
    await tester.pump();
  }
}

void main() {
  late AppDatabase db;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> useOneMinuteSession() => db.customStatement(
    "UPDATE settings SET preset_id = 'custom', focus_seconds = 60, "
    'break_seconds = 60, cycles = 1',
  );

  group('setup (T01/T02, AC01)', () {
    testWidgets('defaults: Classic 25/5 ×4, totals include the final break', (
      tester,
    ) async {
      setViewport(tester, const Size(390, 844));
      await Harness(db).pump(tester);
      expect(find.text('2 h total'), findsOneWidget);
      expect(
        find.text('4 cycles · 1 h 40 min focus · final break included'),
        findsOneWidget,
      );
      // Phase 5: optional focus music replaces the timer-only note; with
      // no playlist selected the session is still timer-only and the
      // note still says playback, cues and DND come later.
      expect(
        find.bySemanticsLabel('Focus music: None · timer only. Change'),
        findsOneWidget,
      );
      expect(
        find.textContaining('sound cues and Do Not Disturb arrive in later'),
        findsOneWidget,
      );
      expect(find.byType(Switch), findsNothing, reason: 'no fake toggles');
    });

    testWidgets('Deep Focus and repeats update totals and persist', (
      tester,
    ) async {
      setViewport(tester, const Size(390, 844));
      await Harness(db).pump(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^Deep Focus')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Decrease repeats'));
      await tester.pumpAndSettle();
      expect(find.text('3 h total'), findsOneWidget);
      final s = await db.select(db.settings).getSingle();
      expect(
        (s.presetId, s.focusSeconds, s.breakSeconds, s.cycles),
        ('deep', 3000, 600, 3),
      );
    });

    testWidgets('custom: invalid input disables Start with a reason, never '
        'persisted', (tester) async {
      setViewport(tester, const Size(390, 844));
      await Harness(db).pump(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^Custom')));
      await tester.pumpAndSettle();
      final focusField = find.widgetWithText(TextField, 'Focus minutes');
      await tester.enterText(focusField, '181');
      await tester.pumpAndSettle();
      expect(find.text('Use 1–180 minutes'), findsOneWidget);
      expect(find.text('Fix the highlighted values to start.'), findsOneWidget);
      expect(find.text('Total unavailable'), findsOneWidget);
      await tester.enterText(focusField, '');
      await tester.pumpAndSettle();
      expect(find.text('Enter a whole number'), findsOneWidget);
      final s = await db.select(db.settings).getSingle();
      expect(s.focusSeconds, 1500, reason: 'invalid values are not saved');
      await tester.enterText(focusField, '40');
      await tester.pumpAndSettle();
      expect(find.text('Fix the highlighted values to start.'), findsNothing);
      expect(find.text('3 h total'), findsOneWidget); // (40+5)×4
    });

    testWidgets('200% text at 320×568: no overflow, Start reachable', (
      tester,
    ) async {
      setViewport(tester, const Size(320, 568));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await Harness(db).pump(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Start focus'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(RegExp('^Custom')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('meets tap-target and label guidelines in every theme', (
      tester,
    ) async {
      setViewport(tester, const Size(390, 844));
      final handle = tester.ensureSemantics();
      for (final theme in ThemeRegistry.all) {
        await db.customStatement(
          "UPDATE settings SET theme_id = '${theme.id}'",
        );
        await Harness(db).pump(tester);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }
      handle.dispose();
    });
  });

  group('start and active session', () {
    testWidgets('T03 Start (double tap) opens one session outside the shell, '
        'landscape preferred', (tester) async {
      setViewport(tester, const Size(390, 844));
      final h = Harness(db);
      await h.pump(tester);
      expect(h.orientation.calls.last, OrientationPreference.portrait);
      await tester.tap(find.text('Start focus'));
      await tester.tap(find.text('Start focus'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(SessionScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('25:00'), findsOneWidget);
      expect(find.text('Cycle 1 of 4'), findsOneWidget);
      expect(find.text('Next: Break · 5 min'), findsOneWidget);
      // Phase 7 music slot is wired through the router (no playlist here).
      expect(find.text('Timer only · no playlist'), findsOneWidget);
      expect((h.repo as InMemorySessionRepository).stored!.sessionId, 'w-1');
      expect(h.scheduler.pendingCount, 1);
      expect(h.orientation.calls.last, OrientationPreference.landscape);
    });

    testWidgets('countdown, pause/resume and the 5-second warning label', (
      tester,
    ) async {
      setViewport(tester, const Size(844, 390));
      final h = Harness(db);
      await h.pump(tester);
      await tester.tap(find.text('Start focus'));
      await tester.pumpAndSettle();
      await h.advance(tester, 61 * 1000);
      expect(find.text('23:59'), findsOneWidget);
      await tapVisible(tester, find.text('Pause'));
      await tester.pumpAndSettle();
      expect(find.text('Resume'), findsOneWidget);
      expect(find.text('Paused'), findsOneWidget);
      await h.advance(tester, 10 * 60 * 1000);
      expect(
        find.text('23:59'),
        findsOneWidget,
        reason: 'no time while paused',
      );
      await tapVisible(tester, find.text('Resume'));
      await tester.pumpAndSettle();
      await h.advance(tester, 24 * 60 * 1000 - 1000 - 5000);
      expect(find.text('00:05'), findsOneWidget);
      expect(find.text('Break in 5s'), findsOneWidget);
      await h.advance(tester, 2000);
      expect(find.text('Break in 3s'), findsOneWidget);
      await h.advance(tester, 3000);
      expect(find.text('05:00'), findsOneWidget);
      expect(find.text('Break in 3s'), findsNothing);
      expect(h.cues.seconds, [5, 4, 3, 2, 1]);
    });

    testWidgets('T06 Stop: Keep going leaves the session; End returns to '
        'setup in portrait', (tester) async {
      setViewport(tester, const Size(844, 390));
      final h = Harness(db);
      await h.pump(tester);
      await tester.tap(find.text('Start focus'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Stop'));
      await tester.pumpAndSettle();
      expect(find.text('End this session?'), findsOneWidget);
      // The timer keeps running while the dialog is open.
      await h.advance(tester, 3000);
      await tapVisible(tester, find.text('Keep going'));
      await tester.pumpAndSettle();
      expect(find.text('24:57'), findsOneWidget);
      await tapVisible(tester, find.text('Stop'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('End session'));
      await tester.pumpAndSettle();
      expect(find.text('Start focus'), findsOneWidget);
      expect((h.repo as InMemorySessionRepository).stored, isNull);
      expect(h.scheduler.pendingCount, 0);
      expect(h.orientation.calls.last, OrientationPreference.portrait);
    });

    testWidgets('system back opens the same Stop confirmation', (tester) async {
      setViewport(tester, const Size(844, 390));
      final h = Harness(db);
      await h.pump(tester);
      await tester.tap(find.text('Start focus'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('End this session?'), findsOneWidget);
      expect(find.byType(SessionScreen), findsOneWidget);
    });

    testWidgets('T06 completion while the Stop dialog is open: dialog closes, '
        'completion shown once, Return to setup', (tester) async {
      setViewport(tester, const Size(844, 390));
      await useOneMinuteSession();
      final h = Harness(db);
      await h.pump(tester);
      await tester.tap(find.text('Start focus'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Stop'));
      await tester.pumpAndSettle();
      await h.advance(tester, 2 * 60 * 1000);
      await tester.pumpAndSettle();
      expect(find.text('End this session?'), findsNothing);
      expect(find.text('Session complete'), findsOneWidget);
      expect(find.text('1 of 1'), findsOneWidget);
      expect(find.text('2 min'), findsNWidgets(2)); // planned + exact actual
      expect(find.text('Actual time includes pauses.'), findsOneWidget);
      expect(h.orientation.calls.last, OrientationPreference.portrait);
      await tapVisible(tester, find.text('Return to setup'));
      await tester.pumpAndSettle();
      expect(find.text('Start focus'), findsOneWidget);
      expect((h.repo as InMemorySessionRepository).stored, isNull);
    });

    testWidgets('final break shows "Complete in Ns"', (tester) async {
      setViewport(tester, const Size(844, 390));
      await useOneMinuteSession();
      final h = Harness(db);
      await h.pump(tester);
      await tester.tap(find.text('Start focus'));
      await tester.pumpAndSettle();
      await h.advance(tester, 60 * 1000 + 56 * 1000);
      expect(find.text('Final break'), findsOneWidget);
      expect(find.text('Complete in 4s'), findsOneWidget);
      expect(find.text('Next: session complete'), findsOneWidget);
    });

    testWidgets('theme switch during a session keeps the timer and route', (
      tester,
    ) async {
      setViewport(tester, const Size(844, 390));
      final h = Harness(db);
      await h.pump(tester);
      await tester.tap(find.text('Start focus'));
      await tester.pumpAndSettle();
      await h.advance(tester, 5000);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(SessionScreen)),
      );
      await container.read(themeControllerProvider.notifier).select('dark');
      await tester.pumpAndSettle();
      expect(find.byType(SessionScreen), findsOneWidget);
      expect(find.text('24:55'), findsOneWidget);
      expect(h.scheduler.pendingCount, 1);
      expect((h.repo as InMemorySessionRepository).stored!.sessionId, 'w-1');
    });

    for (final size in const [
      Size(640, 360),
      Size(844, 390),
      Size(390, 844),
      Size(1280, 800),
    ]) {
      testWidgets('T20/T21 active screen at $size, 200% text, 5 themes: no '
          'overflow, controls reachable', (tester) async {
        setViewport(tester, size);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final theme in ThemeRegistry.all) {
          await db.customStatement(
            "UPDATE settings SET theme_id = '${theme.id}'",
          );
          await db.delete(db.activeSession).go();
          final h = Harness(db);
          await h.pump(tester);
          await tester.ensureVisible(find.text('Start focus'));
          await tester.tap(find.text('Start focus'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: theme.id);
          expect(find.text('Pause'), findsOneWidget);
          expect(find.text('Stop'), findsOneWidget);
          await tapVisible(tester, find.text('Stop'));
          await tester.pumpAndSettle();
          await tapVisible(tester, find.text('End session'));
          await tester.pumpAndSettle();
        }
      });
    }

    testWidgets('large screen gets no orientation preference', (tester) async {
      setViewport(tester, const Size(1280, 800));
      final h = Harness(db);
      await h.pump(tester);
      await tester.tap(find.text('Start focus'));
      await tester.pumpAndSettle();
      expect(h.orientation.calls.toSet(), {OrientationPreference.any});
    });

    testWidgets('active screen meets tap-target and label guidelines', (
      tester,
    ) async {
      setViewport(tester, const Size(844, 390));
      final handle = tester.ensureSemantics();
      final h = Harness(db);
      await h.pump(tester);
      await tester.tap(find.text('Start focus'));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      // The phase is a live region, announced on change only.
      expect(find.bySemanticsLabel('Focus, Cycle 1 of 4'), findsOneWidget);
      expect(find.bySemanticsLabel('25 minutes left in Focus'), findsOneWidget);
      handle.dispose();
    });
  });

  group('recovery (T13/T30)', () {
    Harness withStored(
      int elapsedMs, {
      String boot = 'boot-1',
      bool paused = false,
    }) {
      final repo = InMemorySessionRepository();
      final clock = FakeSessionClock();
      var s = TimerEngine.start(
        sessionId: 'old',
        config: testConfig(),
        now: clock.now(),
        bootToken: 'boot-1',
      );
      if (paused) {
        clock.elapse(60 * 1000);
        s = TimerEngine.pause(s, clock.now());
      }
      repo.stored = s;
      clock.elapse(elapsedMs);
      clock.bootToken = boot;
      return Harness(db, repo: repo, clock: clock);
    }

    testWidgets('cold start with a running session asks Resume / End; '
        'nothing plays until Resume', (tester) async {
      setViewport(tester, const Size(390, 844));
      final h = withStored(10 * 60 * 1000);
      await h.pump(tester);
      expect(find.text('Pick up where you left off?'), findsOneWidget);
      expect(find.text('15:00'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await h.advance(tester, 15 * 60 * 1000 - 3000);
      expect(h.cues.events, isEmpty);
      await tapVisible(tester, find.text('Resume'));
      await tester.pumpAndSettle();
      expect(find.text('Pause'), findsOneWidget);
      expect(h.orientation.calls.last, OrientationPreference.landscape);
    });

    testWidgets('device restarted: estimate disclosed', (tester) async {
      setViewport(tester, const Size(390, 844));
      final h = withStored(5 * 60 * 1000, boot: 'boot-2');
      await h.pump(tester);
      expect(
        find.textContaining('estimated from the device clock'),
        findsOneWidget,
      );
    });

    testWidgets('paused recovery keeps the remainder and stays paused', (
      tester,
    ) async {
      setViewport(tester, const Size(390, 844));
      final h = withStored(3 * 60 * 60 * 1000, paused: true);
      await h.pump(tester);
      expect(find.text('24:00'), findsOneWidget);
      await tapVisible(tester, find.text('Return to session'));
      await tester.pumpAndSettle();
      expect(find.text('Resume'), findsOneWidget);
      expect(find.text('24:00'), findsOneWidget);
    });

    testWidgets('T30 finished while closed → completion, approximate actual', (
      tester,
    ) async {
      setViewport(tester, const Size(390, 844));
      final h = withStored(3 * 60 * 60 * 1000);
      await h.pump(tester);
      expect(find.text('Session complete'), findsOneWidget);
      expect(find.text('≈ 1 h'), findsOneWidget);
      expect(h.cues.events, isEmpty);
    });

    testWidgets('invalid snapshot: no guessed time, End only, then setup', (
      tester,
    ) async {
      setViewport(tester, const Size(320, 568));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final h = Harness(db, repo: _InvalidRepo());
      await h.pump(tester);
      expect(find.text('Saved session can’t be used'), findsOneWidget);
      expect(find.text('Resume'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('End session'));
      await tapVisible(tester, find.text('End session'));
      await tester.pumpAndSettle();
      expect(find.text('Start focus'), findsOneWidget);
    });
  });

  test('orientation controller: last request wins, release restores', () async {
    final port = RecordingOrientationPort();
    final c = OrientationController(port, const AppLogger());
    final a = Object();
    final b = Object();
    c.request(a, OrientationPreference.portrait);
    c.request(b, OrientationPreference.landscape);
    await c.settled;
    expect(port.calls.last, OrientationPreference.landscape);
    c.release(b);
    await c.settled;
    expect(port.calls.last, OrientationPreference.portrait);
    c.release(a);
    c.release(a); // duplicate release is harmless
    await c.settled;
    expect(port.calls.last, OrientationPreference.any);
    // Superseded requests are coalesced, not replayed.
    final before = port.calls.length;
    c.request(a, OrientationPreference.landscape);
    c.request(a, OrientationPreference.portrait);
    await c.settled;
    expect(port.calls.sublist(before), [OrientationPreference.portrait]);
  });

  test('clock sample is coherent', () {
    const s = ClockSample(monotonicMs: 1, wallMs: 2);
    expect(s.toString(), contains('mono=1'));
  });
}
