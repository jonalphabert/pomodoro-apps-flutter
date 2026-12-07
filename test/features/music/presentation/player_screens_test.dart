import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/app.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/app/router/app_router.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/core/design/design_system.dart';
import 'package:focusflow/features/music/application/music_player_controller.dart';
import 'package:focusflow/features/music/domain/playback_state.dart';
import 'package:focusflow/features/pomodoro/application/session_coordinator.dart';
import 'package:focusflow/features/settings/application/settings_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_clock.dart';
import '../../../helpers/fake_media_library.dart';
import '../../../helpers/fake_player.dart';
import '../../../helpers/music_fixtures.dart';
import '../../../helpers/session_harness.dart';
import '../../../helpers/test_database.dart';

/// T20 (widget level) for the Phase 6 player: library → mini-player →
/// full player → queue, shared state, back without stopping, Settings
/// volume, five themes at 200 % text, tap targets, and the temporary
/// session exclusion through the real app shell. Fake engine/focus/system;
/// no real audio.
void main() {
  late AppDatabase db;
  late FakeMusicEngine engine;
  late FakeAudioFocus focus;
  late FakeSystemMedia system;
  late FakeSessionClock clock;
  late FakeScheduler scheduler;

  setUp(() async {
    db = memoryDatabase();
    engine = FakeMusicEngine();
    focus = FakeAudioFocus();
    system = FakeSystemMedia();
    clock = FakeSessionClock();
    scheduler = FakeScheduler(clock);
    final repos = musicRepos(db);
    await repos.tracks.upsertBatch([
      msCandidate(1, title: 'Morning Light'),
      msCandidate(2, title: 'Quiet Hours'),
      msCandidate(3, title: 'Rain Study'),
    ]);
  });
  tearDown(() => db.close());

  Future<void> pumpApp(
    WidgetTester tester, {
    String initial = '/music',
    Size size = const Size(400, 860),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sessionClockProvider.overrideWithValue(clock),
          tickSchedulerProvider.overrideWithValue(scheduler),
          mediaLibraryProvider.overrideWithValue(FakeMediaLibrary()),
          musicEngineProvider.overrideWithValue(engine),
          audioFocusProvider.overrideWithValue(focus),
          systemMediaProvider.overrideWithValue(system),
          playbackRandomProvider.overrideWithValue(Random(3)),
          cuePlayerProvider.overrideWithValue(FakeCuePlayer()),
          appRouterProvider.overrideWith((ref) {
            final router = buildRouter(initialLocation: initial);
            ref.onDispose(router.dispose);
            return router;
          }),
        ],
        retry: (_, _) => null,
        child: const FocusFlowApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

  Future<void> tapSong(WidgetTester tester, String title) async {
    await tester.tap(find.bySemanticsLabel(RegExp('^Play $title by')));
    await tester.pumpAndSettle();
  }

  testWidgets('opening Music never plays; tapping a song shows the '
      'mini-player', (tester) async {
    await pumpApp(tester);
    expect(engine.calls, isEmpty);
    expect(find.bySemanticsLabel(RegExp('^Open player')), findsNothing);
    await tapSong(tester, 'Quiet Hours');
    expect(engine.calls, ['load:2', 'play']);
    expect(find.bySemanticsLabel('Open player: Quiet Hours'), findsOneWidget);
    expect(find.byTooltip('Pause Quiet Hours'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Now playing Quiet Hours by Artist, 3:00'),
      findsOneWidget,
    );
  });

  testWidgets('mini-player and full player share state; back keeps music', (
    tester,
  ) async {
    await pumpApp(tester);
    await tapSong(tester, 'Morning Light');
    await tester.tap(find.bySemanticsLabel('Open player: Morning Light'));
    await tester.pumpAndSettle();
    expect(find.text('Now playing'), findsOneWidget);
    expect(find.text('Morning Light'), findsWidgets);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    expect(engine.playing, isFalse);
    expect(find.text('Paused'), findsOneWidget);
    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle();
    expect(engine.loadedUri.toString(), endsWith('/2'));
    expect(engine.playing, isFalse, reason: 'paused skip stays paused');
    await tester.tap(find.byTooltip('Close player'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Play Quiet Hours'), findsOneWidget);
    expect(containerOf(tester).read(musicPlayerProvider).hasQueue, isTrue);
  });

  testWidgets('shuffle/repeat state is in text; queue sheet selects', (
    tester,
  ) async {
    await pumpApp(tester);
    await tapSong(tester, 'Morning Light');
    await tester.tap(find.bySemanticsLabel('Open player: Morning Light'));
    await tester.pumpAndSettle();
    expect(find.text('Shuffle off'), findsOneWidget);
    expect(find.text('Repeat off'), findsOneWidget);
    await tester.tap(find.text('Repeat off'));
    await tester.pumpAndSettle();
    expect(find.text('Repeat all'), findsOneWidget);
    await tester.tap(find.text('Shuffle off'));
    await tester.pumpAndSettle();
    expect(find.text('Shuffle on'), findsOneWidget);
    await tester.tap(find.byTooltip('Open queue'));
    await tester.pumpAndSettle();
    expect(find.text('Queue'), findsOneWidget);
    expect(
      find.textContaining('3 in queue · shuffle on · repeat all'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('^Now playing Morning Light')),
      findsOneWidget,
    );
    await tester.tap(find.bySemanticsLabel(RegExp('^Play Rain Study')));
    await tester.pumpAndSettle();
    expect(engine.loadedUri.toString(), endsWith('/3'));
    expect(engine.playing, isTrue);
  });

  testWidgets('opening /player with nothing queued does not play', (
    tester,
  ) async {
    await pumpApp(tester, initial: '/player');
    expect(find.text('Nothing playing'), findsOneWidget);
    expect(engine.calls, isEmpty);
  });

  testWidgets('Settings music volume previews, then saves once on release', (
    tester,
  ) async {
    await pumpApp(tester, initial: '/settings');
    expect(find.text('Music volume'), findsOneWidget);
    expect(find.text('80%'), findsOneWidget);
    await tester.drag(find.byType(Slider).first, const Offset(-500, 0));
    await tester.pumpAndSettle();
    final c = containerOf(tester);
    expect(c.read(musicPlayerProvider).gain, 0);
    expect(c.read(settingsControllerProvider).value!.musicGain, 0);
    expect(find.text('0%'), findsOneWidget);
  });

  testWidgets('Settings countdown cue: toggle and separate cue volume save '
      'to settings, music gain untouched (Phase 7)', (tester) async {
    await pumpApp(tester, initial: '/settings');
    final c = containerOf(tester);
    expect(find.text('Cue volume'), findsOneWidget);
    await tester.drag(find.byType(Slider).last, const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(c.read(settingsControllerProvider).value!.cueGain, 0);
    expect(c.read(settingsControllerProvider).value!.musicGain, 0.8);
    await tester.tap(find.text('Countdown cue'));
    await tester.pumpAndSettle();
    expect(c.read(settingsControllerProvider).value!.cueEnabled, isFalse);
    expect(
      find.text('Turn on the countdown cue to adjust its volume.'),
      findsOneWidget,
    );
    expect(tester.widget<Slider>(find.byType(Slider).last).onChanged, isNull);
  });

  testWidgets('session start excludes standalone music; end never restores', (
    tester,
  ) async {
    await pumpApp(tester);
    await tapSong(tester, 'Morning Light');
    expect(engine.playing, isTrue);
    final c = containerOf(tester);
    await c.read(sessionCoordinatorProvider.notifier).start(testConfig());
    await tester.pumpAndSettle();
    expect(engine.calls.last, 'stop');
    expect(engine.playing, isFalse);
    final s = c.read(musicPlayerProvider);
    expect(s.blockedBySession, isTrue);
    expect(s.hasQueue, isFalse);
    // A stale notification play during the session is ignored.
    await system.send(SystemMediaCommand.play);
    await tester.pumpAndSettle();
    expect(engine.playing, isFalse);
    await c.read(sessionCoordinatorProvider.notifier).stop();
    await tester.pumpAndSettle();
    expect(c.read(musicPlayerProvider).blockedBySession, isFalse);
    expect(engine.playing, isFalse, reason: 'never auto-restored');
  });

  for (final def in ThemeRegistry.all) {
    testWidgets('full player in ${def.id} at 200% text: no overflow, '
        'tap targets', (tester) async {
      await pumpApp(tester, size: const Size(360, 720), textScale: 2);
      final c = containerOf(tester);
      await c
          .read(settingsControllerProvider.notifier)
          .change((s) => s.copyWith(themeId: def.id));
      await tester.pumpAndSettle();
      final first = (await musicRepos(db).tracks.orderedIds()).first;
      await c
          .read(musicPlayerProvider.notifier)
          .playFromLibrary(trackId: first);
      await tester.pumpAndSettle();
      unawaited(c.read(appRouterProvider).push('/player'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Now playing'), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      // Theme change did not reset playback.
      expect(c.read(musicPlayerProvider).currentTrack!.title, 'Morning Light');
    });
  }

  testWidgets('landscape player layout renders', (tester) async {
    await pumpApp(tester, size: const Size(860, 400));
    await tapSong(tester, 'Morning Light');
    await tester.tap(find.bySemanticsLabel('Open player: Morning Light'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Now playing'), findsOneWidget);
  });
}
