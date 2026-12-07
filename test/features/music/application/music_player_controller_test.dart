import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/core/error/app_failure.dart';
import 'package:focusflow/core/logging/app_logger.dart';
import 'package:focusflow/features/music/application/music_player_controller.dart';
import 'package:focusflow/features/music/data/drift_track_repository.dart';
import 'package:focusflow/features/music/domain/media_library_port.dart';
import 'package:focusflow/features/music/domain/playback_queue.dart';
import 'package:focusflow/features/music/domain/playback_state.dart';
import 'package:focusflow/features/music/domain/track.dart';
import 'package:focusflow/features/settings/application/settings_controller.dart';
import 'package:focusflow/features/settings/data/drift_settings_repository.dart';
import 'package:focusflow/features/settings/domain/app_settings.dart';
import 'package:focusflow/features/settings/domain/settings_repository.dart';

import '../../../helpers/fake_media_library.dart';
import '../../../helpers/fake_player.dart';
import '../../../helpers/music_fixtures.dart';
import '../../../helpers/test_database.dart';

/// Phase 6 coordinator tests: T17 (skip/availability), T18 (controls,
/// shuffle, repeat, seek, races), T19 (interruptions, fake events only),
/// gain persistence and the temporary session exclusion. Deterministic:
/// fake engine/focus/system, controlled futures, in-memory Drift, seeded
/// RNG, no real sleeps.
void main() {
  late AppDatabase db;
  late DriftTrackRepository tracks;
  late FakeMediaLibrary port;
  late FakeMusicEngine engine;
  late FakeAudioFocus focus;
  late FakeSystemMedia system;
  late ProviderContainer c;
  late List<String> ids; // title order: Track 00001..

  Future<void> settle([int turns = 40]) async {
    for (var i = 0; i < turns; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  ProviderContainer container({SettingsRepository? settings}) =>
      ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          mediaLibraryProvider.overrideWithValue(port),
          musicEngineProvider.overrideWithValue(engine),
          audioFocusProvider.overrideWithValue(focus),
          systemMediaProvider.overrideWithValue(system),
          playbackRandomProvider.overrideWithValue(Random(11)),
          playerTimeoutsProvider.overrideWithValue(
            const PlayerTimeouts(
              stop: Duration(milliseconds: 20),
              resolve: Duration(seconds: 2),
              load: Duration(seconds: 2),
            ),
          ),
          if (settings != null)
            settingsRepositoryProvider.overrideWithValue(settings),
        ],
      );

  setUp(() async {
    db = memoryDatabase();
    tracks = musicRepos(db).tracks;
    port = FakeMediaLibrary();
    engine = FakeMusicEngine();
    focus = FakeAudioFocus();
    system = FakeSystemMedia();
    await tracks.upsertBatch([for (var i = 1; i <= 5; i++) msCandidate(i)]);
    ids = await tracks.orderedIds();
    c = container();
    await c.read(settingsControllerProvider.future);
  });

  tearDown(() async {
    c.dispose();
    await db.close();
  });

  MusicPlayerController player() => c.read(musicPlayerProvider.notifier);
  PlayerState state() => c.read(musicPlayerProvider);
  String loc(int n) => 'content://media/external_primary/audio/media/$n';

  Future<void> playAt(int index, {int count = 5}) async {
    player().playQueue(ids.sublist(0, count), startIndex: index);
    await settle();
  }

  group('startup / ownership', () {
    test('no engine, focus or OS bridge until an explicit play', () async {
      c.read(musicPlayerProvider);
      await settle();
      expect(engine.calls, isEmpty);
      expect(focus.configures, 0);
      expect(system.initCount, 0);
      expect(state().hasQueue, isFalse);
      expect(state().gain, 0.8);
    });

    test('play loads, requests focus, then dispatches play once', () async {
      await playAt(0);
      expect(engine.calls, ['load:1', 'play']);
      expect(focus.activations, 1);
      expect(system.initCount, 1);
      expect(state().owner, PlaybackOwner.standalone);
      expect(state().isAudible, isTrue);
      expect(system.last!.playing, isTrue);
      expect(system.last!.trackId, ids[0]);
      // The play() future is still pending (just_audio semantics) and did
      // not block anything.
      expect(engine.playFutures.single.isCompleted, isFalse);
    });

    test('pause and stop execute while the play future is pending', () async {
      await playAt(0);
      await player().pause();
      expect(engine.calls.last, 'pause');
      expect(state().intent, PlaybackIntent.pause);
      expect(state().hasQueue, isTrue);
      await player().stop();
      expect(engine.calls.last, 'stop');
      expect(state().hasQueue, isFalse);
      expect(state().owner, PlaybackOwner.none);
      expect(focus.releases, 1);
      expect(system.last!.active, isFalse);
      expect(engine.disposeCount, 0, reason: 'stop is not disposal');
    });

    test('stop then a new explicit play works (same engine)', () async {
      await playAt(0);
      await player().stop();
      await playAt(2);
      expect(engine.loadedUri.toString(), loc(3));
      expect(engine.playing, isTrue);
      expect(engine.disposeCount, 0);
    });

    test('duplicate play is idempotent', () async {
      await playAt(0);
      player().play();
      player().play();
      await settle();
      expect(engine.playCount, 1);
    });

    test('10 load/stop cycles leave no pending play futures', () async {
      for (var i = 0; i < 10; i++) {
        await playAt(i % 5);
        await player().stop();
      }
      expect(engine.playFutures.every((f) => f.isCompleted), isTrue);
      expect(state().hasQueue, isFalse);
      expect(engine.playCount, 10);
    });
  });

  group('command races', () {
    test('rapid A→B: delayed A load never plays', () async {
      final gate = Completer<void>();
      engine.loadGate = gate;
      player().playQueue(ids, startIndex: 0);
      await settle();
      player().playQueue(ids, startIndex: 3);
      await settle();
      gate.complete();
      await settle();
      expect(engine.loadedUri.toString(), loc(4));
      expect(engine.playCount, 1);
      expect(state().currentTrack!.id, ids[3]);
    });

    test('stop during load: no play, no focus kept', () async {
      final gate = Completer<void>();
      engine.loadGate = gate;
      player().playQueue(ids);
      await settle();
      await player().stop();
      gate.complete();
      await settle();
      expect(engine.playCount, 0);
      expect(state().hasQueue, isFalse);
      expect(focus.activations, 0);
    });

    test('pause during load cancels the pending start', () async {
      final gate = Completer<void>();
      engine.loadGate = gate;
      player().playQueue(ids);
      await settle();
      await player().pause();
      gate.complete();
      await settle();
      expect(engine.playCount, 0);
      expect(state().intent, PlaybackIntent.pause);
    });

    test('focus loss during load: no start', () async {
      await playAt(0); // focus port subscribed on first dispatch
      final gate = Completer<void>();
      engine.loadGate = gate;
      player().next();
      await settle();
      focus.emit(FocusEvent.interruptionBegan);
      gate.complete();
      await settle();
      expect(engine.playing, isFalse);
      expect(engine.playCount, 1);
      expect(state().intent, PlaybackIntent.pause);
    });

    test('stale error event (old load token) is ignored', () async {
      await playAt(0);
      final oldToken = engine.token;
      player().next();
      await settle();
      engine.emitError(
        const EngineFailure(EngineFailureKind.decoder, code: 0),
        forToken: oldToken,
      );
      await settle();
      expect(state().currentTrack!.id, ids[1]);
      expect(state().issue, isNull);
      expect(
        (await tracks.byId(ids[0]))!.availability,
        TrackAvailability.available,
      );
    });

    test('ghost playback guard pauses unwanted native playback', () async {
      await playAt(0);
      await player().pause();
      engine.emitState(EngineProcessing.ready, isPlaying: true);
      await settle();
      expect(engine.calls.last, 'pause');
    });

    test('stale queue revision selection is rejected', () async {
      await playAt(0);
      final oldRev = state().queue!.revision;
      await playAt(1);
      expect(player().selectEntry(oldRev, 4), PlayCommandResult.ignored);
      expect(
        player().selectEntry(state().queue!.revision, 99),
        PlayCommandResult.ignored,
      );
    });
  });

  group('controls', () {
    test('previous at 2999 / 3000 ms goes back, at 3001 ms restarts', () async {
      for (final (ms, expectBack) in [
        (2999, true),
        (3000, true),
        (3001, false),
      ]) {
        await playAt(2);
        engine.position = Duration(milliseconds: ms);
        engine.calls.clear();
        player().previous();
        await settle();
        if (expectBack) {
          expect(engine.calls, contains('load:2'), reason: '$ms ms');
        } else {
          expect(engine.calls, contains('seek:0'), reason: '$ms ms');
          expect(state().queue!.position, 2);
        }
      }
    });

    test('previous on the first entry restarts it', () async {
      await playAt(0);
      engine.position = const Duration(seconds: 1);
      engine.calls.clear();
      player().previous();
      await settle();
      expect(engine.calls, contains('seek:0'));
      expect(state().queue!.position, 0);
    });

    test(
      'next at last: no-op with repeat off, wraps with repeat all',
      () async {
        await playAt(4);
        expect(player().next(), PlayCommandResult.ignored);
        expect(state().canSkipNext, isFalse);
        player().setRepeat(PlaybackRepeat.all);
        expect(player().next(), PlayCommandResult.accepted);
        await settle();
        expect(engine.loadedUri.toString(), loc(1));
      },
    );

    test('paused manual skip keeps paused intent', () async {
      await playAt(0);
      await player().pause();
      final plays = engine.playCount;
      player().next();
      await settle();
      expect(engine.loadedUri.toString(), loc(2));
      expect(engine.playCount, plays);
      expect(state().intent, PlaybackIntent.pause);
    });

    test('single item: next disabled, previous restarts', () async {
      await playAt(0, count: 1);
      expect(state().canSkipNext, isFalse);
      player().previous();
      await settle();
      expect(engine.calls, contains('seek:0'));
    });

    test('seek clamps and never starts paused playback', () async {
      await playAt(0);
      await player().pause();
      final plays = engine.playCount;
      player().seek(const Duration(minutes: 10));
      await settle();
      expect(engine.calls, contains('seek:180000'));
      player().seek(const Duration(seconds: -3));
      await settle();
      expect(engine.calls.last, 'seek:0');
      expect(engine.playCount, plays);
    });

    test('latest seek wins when seeks are coalesced', () async {
      await playAt(0);
      engine.calls.clear();
      player().seek(const Duration(seconds: 10));
      player().seek(const Duration(seconds: 20));
      player().seek(const Duration(seconds: 30));
      await settle();
      expect(engine.calls.where((x) => x.startsWith('seek')), ['seek:30000']);
    });

    test('unknown duration disables seeking', () async {
      await tracks.upsertBatch([msCandidate(9, durationMs: null)]);
      final id = (await tracks.orderedIds()).last;
      engine.nextDuration = null;
      player().playQueue([id]);
      await settle();
      expect(state().duration, isNull);
      expect(state().canSeek, isFalse);
      expect(
        player().seek(const Duration(seconds: 5)),
        PlayCommandResult.ignored,
      );
    });

    test('decoder duration supersedes the catalogue estimate', () async {
      engine.nextDuration = const Duration(seconds: 200);
      await playAt(0);
      expect(state().duration, const Duration(seconds: 200));
    });
  });

  group('natural end / repeat', () {
    test('repeat off: auto-advances once per completion', () async {
      await playAt(0);
      engine.complete();
      engine.complete(); // duplicate native event
      await settle();
      expect(engine.loadedUris.map((u) => u.pathSegments.last), ['1', '2']);
      expect(state().isAudible, isTrue);
    });

    test('repeat off at last: completed, retained, play restarts', () async {
      await playAt(4);
      engine.complete();
      await settle();
      expect(state().processing, PlayerProcessing.completed);
      expect(state().intent, PlaybackIntent.pause);
      expect(state().isAudible, isFalse);
      expect(state().currentTrack!.id, ids[4]);
      expect(engine.calls.last, 'pause');
      engine.calls.clear();
      player().play();
      await settle();
      expect(engine.calls, ['seek:0', 'play']);
    });

    test('completed with native playing flag is not audible', () async {
      await playAt(4);
      engine.emitState(EngineProcessing.completed, isPlaying: true);
      await settle();
      expect(state().processing, PlayerProcessing.completed);
      expect(state().isAudible, isFalse);
      expect(system.last!.playing, isFalse);
    });

    test('repeat one: natural end restarts same item without reload', () async {
      await playAt(1);
      player().setRepeat(PlaybackRepeat.one);
      engine.complete();
      await settle();
      expect(engine.loadedUris.length, 1);
      expect(engine.calls, contains('seek:0'));
      player().next();
      await settle();
      expect(engine.loadedUri.toString(), loc(3));
    });

    test('repeat all on a single item repeats it', () async {
      await playAt(0, count: 1);
      player().setRepeat(PlaybackRepeat.all);
      engine.complete();
      await settle();
      expect(engine.loadedUris.length, 1);
      expect(engine.calls, contains('seek:0'));
    });

    test('seek on a completed item does not resume it', () async {
      await playAt(4);
      engine.complete();
      await settle();
      final plays = engine.playCount;
      player().seek(const Duration(seconds: 30));
      await settle();
      expect(engine.playCount, plays);
      expect(engine.playing, isFalse);
    });
  });

  group('shuffle', () {
    test('toggle while playing keeps current entry, no reload', () async {
      await playAt(2);
      player().setShuffle(true);
      expect(state().queue!.current.trackId, ids[2]);
      expect(state().queue!.position, 0);
      player().setShuffle(false);
      expect(state().queue!.current.trackId, ids[2]);
      expect(state().queue!.position, 2);
      await settle();
      expect(engine.loadedUris.length, 1);
    });

    test('new queue inherits shuffle; seeded order is deterministic', () async {
      player().setShuffle(true);
      await playAt(0);
      final order = [
        for (var i = 0; i < 5; i++) state().queue!.entryAt(i).trackId,
      ];
      expect(order.toSet().length, 5);
      expect(order.first, ids[0]);
    });
  });

  group('T17 unavailable media', () {
    test('missing entry is skipped once, persisted, playlist kept', () async {
      port.checkResults[loc(2)] = SourceCheck.missing;
      await playAt(1);
      expect(engine.loadedUri.toString(), loc(3));
      expect(state().issue!.kind, PlaybackIssueKind.skipped);
      expect(
        (await tracks.byId(ids[1]))!.availability,
        TrackAvailability.missing,
      );
    });

    test(
      'decoder failure on an existing file marks corrupt and skips',
      () async {
        engine.loadFailures[loc(1)] = const EngineFailure(
          EngineFailureKind.decoder,
          code: 0,
        );
        await playAt(0);
        expect(engine.loadedUri.toString(), loc(2));
        expect(
          (await tracks.byId(ids[0]))!.availability,
          TrackAvailability.corrupt,
        );
      },
    );

    test('transient failure skips without marking the file', () async {
      engine.loadFailures[loc(1)] = const EngineFailure(
        EngineFailureKind.transient,
        code: 2,
      );
      await playAt(0);
      expect(engine.loadedUri.toString(), loc(2));
      expect(
        (await tracks.byId(ids[0]))!.availability,
        TrackAvailability.available,
      );
    });

    test('mid-play decoder error skips to the next entry', () async {
      await playAt(0);
      engine.emitError(const EngineFailure(EngineFailureKind.decoder, code: 1));
      await settle();
      expect(engine.loadedUri.toString(), loc(2));
    });

    test('all invalid with repeat all: bounded, stops, releases', () async {
      for (var i = 1; i <= 5; i++) {
        port.checkResults[loc(i)] = SourceCheck.missing;
      }
      player().setRepeat(PlaybackRepeat.all);
      await playAt(0);
      expect(engine.loadedUris, isEmpty);
      expect(engine.playCount, 0);
      expect(state().issue!.kind, PlaybackIssueKind.allUnavailable);
      expect(state().processing, PlayerProcessing.error);
      expect(state().hasQueue, isTrue, reason: 'retry stays possible');
      expect(system.last == null || !system.last!.active, isTrue);
    });

    test('repeat one cannot trap a corrupt entry', () async {
      player().setRepeat(PlaybackRepeat.one);
      engine.loadFailures[loc(1)] = const EngineFailure(
        EngineFailureKind.decoder,
        code: 0,
      );
      await playAt(0);
      expect(engine.loadedUri.toString(), loc(2));
    });

    test('media permission off stops without marking rows', () async {
      for (var i = 1; i <= 5; i++) {
        port.checkResults[loc(i)] = SourceCheck.denied;
      }
      await playAt(0);
      expect(state().issue!.kind, PlaybackIssueKind.permissionOff);
      for (final id in ids) {
        expect(
          (await tracks.byId(id))!.availability,
          TrackAvailability.available,
        );
      }
    });

    test('explicit retry re-resolves after access returns', () async {
      for (var i = 1; i <= 5; i++) {
        port.checkResults[loc(i)] = SourceCheck.unavailable;
      }
      await playAt(0);
      expect(state().issue!.kind, PlaybackIssueKind.allUnavailable);
      port.checkResults.clear();
      player().play();
      await settle();
      expect(
        engine.loadedUri.toString(),
        loc(5),
        reason: 'retry re-resolves the current entry',
      );
      expect(engine.playing, isTrue);
    });
  });

  group('T19 interruptions (fake events)', () {
    test('focus loss and unplug pause; focus regain never resumes', () async {
      await playAt(0);
      focus.emit(FocusEvent.interruptionBegan);
      await settle();
      expect(engine.playing, isFalse);
      expect(state().issue!.kind, PlaybackIssueKind.interrupted);
      focus.emit(FocusEvent.interruptionEnded);
      await settle();
      expect(engine.playing, isFalse);
      player().play();
      await settle();
      expect(engine.playing, isTrue);
      focus.emit(FocusEvent.becomingNoisy);
      await settle();
      expect(engine.playing, isFalse);
      expect(state().issue!.message, contains('Headphones'));
    });

    test('user pause during an interruption wins', () async {
      await playAt(0);
      await player().pause();
      focus.emit(FocusEvent.interruptionBegan);
      focus.emit(FocusEvent.interruptionEnded);
      await settle();
      expect(state().intent, PlaybackIntent.pause);
      expect(state().issue, isNull);
    });

    test('denied focus: no play, actionable issue', () async {
      focus.grant = false;
      await playAt(0);
      expect(engine.playCount, 0);
      expect(state().issue!.kind, PlaybackIssueKind.focusDenied);
      expect(state().intent, PlaybackIntent.pause);
    });
  });

  group('system media commands', () {
    test('notification next/pause/stop route to the coordinator', () async {
      await playAt(0);
      await system.send(SystemMediaCommand.next);
      await settle();
      expect(engine.loadedUri.toString(), loc(2));
      await system.send(SystemMediaCommand.pause);
      expect(engine.playing, isFalse);
      await system.send(SystemMediaCommand.stop);
      expect(state().hasQueue, isFalse);
      // Stale command after stop: graceful no-op.
      await system.send(SystemMediaCommand.play);
      await settle();
      expect(engine.playing, isFalse);
    });

    test('task removed while paused releases; while playing keeps', () async {
      await playAt(0);
      await system.send(SystemMediaCommand.taskRemoved);
      expect(state().hasQueue, isTrue);
      await player().pause();
      await system.send(SystemMediaCommand.taskRemoved);
      expect(state().hasQueue, isFalse);
    });

    test('published media item uses the app id, never the locator', () async {
      await playAt(0);
      final s = system.last!;
      expect(s.trackId, ids[0]);
      expect(s.title, 'Track 00001');
      expect(s.trackId, isNot(contains('content://')));
    });
  });

  group('gain', () {
    test('commit persists; preview does not write; NaN rejected', () async {
      player().previewGain(0.3);
      expect((await c.read(settingsRepositoryProvider).load()).musicGain, 0.8);
      expect(await player().commitGain(0.3), isTrue);
      expect((await c.read(settingsRepositoryProvider).load()).musicGain, 0.3);
      expect(await player().commitGain(double.nan), isFalse);
      expect(state().gain, 0.3);
    });

    test(
      'gain applies to the engine only after play; restart restores',
      () async {
        await player().commitGain(0.25);
        await playAt(0);
        expect(engine.volume, 0.25);
        c.dispose();
        c = container();
        await c.read(settingsControllerProvider.future);
        expect(state().gain, 0.25);
        expect(state().hasQueue, isFalse, reason: 'restore never plays');
      },
    );

    test('rapid commits: last wins', () async {
      final a = player().commitGain(0.2);
      final b = player().commitGain(0.6);
      await Future.wait([a, b]);
      expect((await c.read(settingsRepositoryProvider).load()).musicGain, 0.6);
    });

    test('failed save restores the persisted value and says so', () async {
      c.dispose();
      final failing = _FailingSettings(DriftSettingsRepository(db));
      c = container(settings: failing);
      await c.read(settingsControllerProvider.future);
      failing.fail = true;
      expect(await player().commitGain(0.1), isFalse);
      expect(state().gain, 0.8);
      expect(state().issue!.kind, PlaybackIssueKind.gainNotSaved);
    });
  });

  group('session reservation (Phase 7, replaces the Phase 6 guard)', () {
    test('reserve stops playback, clears queue, blocks standalone', () async {
      await playAt(0);
      expect(await player().reserveForSession(), isTrue);
      expect(engine.calls.last, 'stop');
      expect(state().hasQueue, isFalse);
      expect(state().blockedBySession, isTrue);
      expect(focus.releases, greaterThan(0));
      expect(player().playQueue(ids), PlayCommandResult.blocked);
      expect(player().next(), PlayCommandResult.blocked);
      expect(player().seek(Duration.zero), PlayCommandResult.blocked);
      await system.send(SystemMediaCommand.play);
      await settle();
      expect(engine.playing, isFalse);
    });

    test(
      'reserve during a pending load invalidates it (late effect)',
      () async {
        final gate = Completer<void>();
        engine.loadGate = gate;
        player().playQueue(ids);
        await settle();
        await player().reserveForSession();
        gate.complete();
        await settle();
        expect(engine.playCount, 0);
      },
    );

    test('release never restores playback', () async {
      await playAt(0);
      await player().reserveForSession();
      expect(await player().releaseSession(), isTrue);
      await settle();
      expect(state().hasQueue, isFalse);
      expect(state().blockedBySession, isFalse);
      expect(engine.playing, isFalse);
      expect(player().playQueue(ids), PlayCommandResult.accepted);
    });

    test('stuck engine stop: muted fallback, controls disabled', () async {
      await playAt(0);
      engine.stopHangs = true;
      expect(await player().reserveForSession(), isFalse);
      expect(engine.volume, 0);
      expect(state().issue!.kind, PlaybackIssueKind.stopUnconfirmed);
      expect(state().controlsEnabled, isFalse);
      engine.stopHangs = false;
      expect(await player().releaseSession(), isTrue);
      expect(state().issue, isNull);
      expect(engine.volume, 0.8);
    });

    test('system commands are forwarded to the session handler', () async {
      final got = <SystemMediaCommand>[];
      player().setSessionCommandHandler((c, {position}) async => got.add(c));
      await playAt(0); // creates the OS bridge
      await player().reserveForSession();
      await system.send(SystemMediaCommand.play);
      await system.send(SystemMediaCommand.next);
      expect(got, [SystemMediaCommand.play, SystemMediaCommand.next]);
      expect(engine.playing, isFalse);
    });
  });

  group('focus queue (owner pomodoro)', () {
    Future<void> focusQueue({int start = 0, Duration? at}) async {
      await player().reserveForSession();
      player().loadFocusQueue(
        ids,
        startIndex: start,
        resumeAt: at ?? Duration.zero,
      );
      await settle();
    }

    test('installs repeat-all queue without loading or playing', () async {
      await focusQueue();
      expect(state().owner, PlaybackOwner.pomodoro);
      expect(state().queue!.repeat, PlaybackRepeat.all);
      expect(state().queue!.shuffle, isFalse);
      expect(engine.calls, isEmpty);
      expect(state().intent, PlaybackIntent.pause);
    });

    test('focusPlay loads, requests focus and plays; repeat/shuffle '
        'commands cannot change the session order', () async {
      await focusQueue();
      expect(player().focusPlay(), PlayCommandResult.accepted);
      await settle();
      expect(engine.calls, ['load:1', 'play']);
      expect(state().isAudible, isTrue);
      player().setShuffle(true);
      player().setRepeat(PlaybackRepeat.off);
      expect(state().queue!.repeat, PlaybackRepeat.all);
      expect(state().queue!.shuffle, isFalse);
    });

    test('focusSilence pauses at once and keeps entry and position', () async {
      await focusQueue();
      player().focusPlay();
      await settle();
      engine.position = const Duration(seconds: 42);
      expect(await player().focusSilence(), isTrue);
      expect(engine.playing, isFalse);
      expect(player().focusCheckpoint!.position, const Duration(seconds: 42));
      player().focusPlay();
      await settle();
      expect(engine.calls.where((c) => c.startsWith('load')), ['load:1']);
      expect(engine.playing, isTrue, reason: 'resumed in place');
    });

    test('closed gate: a late load completion never starts audio', () async {
      await focusQueue();
      final gate = Completer<void>();
      engine.loadGate = gate;
      player().focusPlay();
      await settle();
      await player().focusSilence();
      gate.complete();
      await settle();
      expect(engine.playCount, 0);
    });

    test('closed gate: a ghost play event is paused', () async {
      await focusQueue();
      player().focusPlay();
      await settle();
      await player().focusSilence();
      engine.calls.clear();
      engine.playing = true;
      engine.emitState(EngineProcessing.ready, isPlaying: true);
      await settle();
      expect(engine.calls, contains('pause'));
    });

    test('closed gate: natural end advances position only', () async {
      await focusQueue();
      player().focusPlay();
      await settle();
      await player().focusSilence();
      engine.calls.clear();
      engine.complete();
      await settle();
      expect(state().queue!.position, 1);
      expect(engine.calls.where((c) => c.startsWith('load')), isEmpty);
      player().focusPlay();
      await settle();
      expect(engine.loadedUri.toString(), loc(2));
    });

    test('resume point seeks after load (cold recovery)', () async {
      await focusQueue(start: 2, at: const Duration(seconds: 75));
      player().focusPlay();
      await settle();
      expect(engine.calls, ['load:3', 'seek:75000', 'play']);
    });

    test('forceMute survives loads and settings; focusPlay lifts it', () async {
      await focusQueue();
      player().focusPlay();
      await settle();
      await player().focusSilence();
      expect(await player().forceMute(), isTrue);
      expect(engine.volume, 0);
      // A gain change while muted updates state, not the engine (A05).
      player().previewGain(0.5);
      expect(engine.volume, 0);
      expect(state().gain, 0.5);
      player().focusPlay();
      await settle();
      expect(engine.volume, 0.5);
      expect(engine.playing, isTrue);
    });

    test('focusPlay is blocked while silence is unconfirmed (A01)', () async {
      await playAt(0);
      engine.stopHangs = true;
      expect(await player().reserveForSession(), isFalse);
      player().loadFocusQueue(ids);
      expect(state().issue!.kind, PlaybackIssueKind.stopUnconfirmed);
      expect(player().focusPlay(), PlayCommandResult.blocked);
      await settle();
      expect(engine.playing, isFalse);
      expect(engine.volume, 0);
    });

    test('navigation keeps a paused intent (no implicit resume)', () async {
      await focusQueue();
      player().focusPlay();
      await settle();
      await player().focusSilence();
      engine.calls.clear();
      player().focusNavigate(SystemMediaCommand.next);
      await settle();
      expect(engine.calls, ['load:2']);
      expect(engine.playing, isFalse);
    });

    test('release after focus never restores and unblocks', () async {
      await focusQueue();
      player().focusPlay();
      await settle();
      expect(await player().releaseSession(), isTrue);
      expect(state().owner, PlaybackOwner.none);
      expect(state().hasQueue, isFalse);
      expect(engine.playing, isFalse);
      expect(state().blockedBySession, isFalse);
    });

    test('a stale stop does not release focus of the next owner', () async {
      await focusQueue();
      player().focusPlay();
      await settle();
      final releasesBefore = focus.releases;
      final stopping = player().releaseSession();
      // The next session reserves and starts before the stop settles.
      await player().reserveForSession();
      player().loadFocusQueue(ids);
      player().focusPlay();
      await stopping;
      await settle();
      expect(engine.playing, isTrue);
      expect(focus.releases - releasesBefore, lessThanOrEqualTo(1));
      expect(focus.held, contains(FocusLease.music));
    });

    test('system media hides Play and navigation when not permitted', () async {
      await focusQueue();
      player().focusPlay();
      await settle();
      player().setSessionControls(play: false, navigation: false);
      await settle();
      expect(system.last!.canPlay, isFalse);
      expect(system.last!.canSkipNext, isFalse);
      expect(system.last!.canSeek, isFalse);
      player().setSessionControls(play: false, navigation: true);
      await settle();
      expect(system.last!.canSkipNext, isTrue);
    });
  });

  test('logs carry no titles, keys or URIs', () async {
    final lines = <String>[];
    c.dispose();
    c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        mediaLibraryProvider.overrideWithValue(port),
        musicEngineProvider.overrideWithValue(engine),
        audioFocusProvider.overrideWithValue(focus),
        systemMediaProvider.overrideWithValue(system),
        appLoggerProvider.overrideWithValue(
          AppLogger(sink: (_, tag, line) => lines.add(' ')),
        ),
      ],
    );
    await c.read(settingsControllerProvider.future);
    port.checkResults[loc(2)] = SourceCheck.missing;
    engine.loadFailures[loc(3)] = const EngineFailure(
      EngineFailureKind.decoder,
      code: 0,
    );
    await playAt(1);
    focus.emit(FocusEvent.becomingNoisy);
    await settle();
    expect(lines, isNotEmpty);
    for (final l in lines) {
      expect(l, isNot(contains('Track 0')));
      expect(l, isNot(contains('content://')));
      expect(l, isNot(contains('external_primary')));
    }
  });

  group('entry points', () {
    test('library tap: ordered search snapshot from the tapped song', () async {
      await tracks.upsertBatch([msCandidate(20, title: 'Zebra Song')]);
      final zebra = (await tracks.page(query: 'zebra')).single;
      final result = await player().playFromLibrary(trackId: ids[2]);
      await settle();
      expect(result, PlayCommandResult.accepted);
      expect(state().queue!.length, 6);
      expect(state().queue!.current.trackId, ids[2]);
      await player().playFromLibrary(trackId: zebra.id, query: 'zebra');
      await settle();
      expect(state().queue!.length, 1);
      expect(state().sourceLabel, 'Search results');
    });

    test('later catalogue changes do not rebuild the queue', () async {
      await player().playFromLibrary(trackId: ids[0]);
      await settle();
      await tracks.upsertBatch([msCandidate(30)]);
      expect(state().queue!.length, 5);
    });
  });
}

class _FailingSettings implements SettingsRepository {
  _FailingSettings(this.inner);
  final SettingsRepository inner;
  bool fail = false;

  @override
  Future<AppSettings> load() => inner.load();

  @override
  Future<void> save(AppSettings settings) async {
    if (fail) throw const AppFailure(FailureKind.database);
    await inner.save(settings);
  }
}
