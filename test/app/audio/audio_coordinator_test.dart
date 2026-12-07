import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/audio/audio_coordinator.dart';
import 'package:focusflow/app/audio/focus_audio_state.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/core/audio/focus_queue.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/features/music/application/music_player_controller.dart';
import 'package:focusflow/features/music/domain/media_library_port.dart';
import 'package:focusflow/features/music/domain/playback_state.dart';
import 'package:focusflow/features/pomodoro/application/session_coordinator.dart';
import 'package:focusflow/features/pomodoro/application/session_state.dart';
import 'package:focusflow/features/pomodoro/domain/pomodoro_config.dart';
import 'package:focusflow/features/pomodoro/domain/session_config.dart';
import 'package:focusflow/features/pomodoro/domain/session_repository.dart';
import 'package:focusflow/features/pomodoro/domain/session_snapshot.dart';
import 'package:focusflow/features/pomodoro/domain/timer_engine.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/fake_media_library.dart';
import '../../helpers/fake_player.dart';
import '../../helpers/music_fixtures.dart';
import '../../helpers/session_harness.dart';
import '../../helpers/test_database.dart';

/// Phase 7 audio arbitration end to end at application level: the real
/// SessionCoordinator (fake clock/scheduler, in-memory Drift), the real
/// MusicPlayerController (fake engine/focus/system media) and the real
/// AudioCoordinator with a fake cue player. Covers T03/T18, T04–T11,
/// T13/T30, T17, T19, T24, T25, T28, T29 and A01–A08 at this level; real
/// audio, latency and overlap need a phone (docs/AUDIO_INTEGRATION.md §13).
class _FailingSnapshots implements PlaybackSnapshotRepository {
  int writes = 0;
  @override
  Future<String?> readPlaybackSnapshot(String sessionId) async => null;
  @override
  Future<bool> writePlaybackSnapshot(
    String sessionId,
    String json, {
    required int seq,
    required int nowMs,
  }) async {
    writes++;
    throw StateError('disk full');
  }

  @override
  Future<void> clearPlaybackSnapshot(String sessionId, {required int nowMs}) =>
      Future.value();
}

class _Rig {
  _Rig(this.db, {FakeSessionClock? clock, List<Override> extra = const []}) {
    engine = FakeMusicEngine();
    focus = FakeAudioFocus();
    system = FakeSystemMedia();
    port = FakeMediaLibrary();
    h = SessionHarness(
      db: db,
      clock: clock,
      settle: () => flushAsync(120),
      recordCues: false,
      extra: [
        mediaLibraryProvider.overrideWithValue(port),
        musicEngineProvider.overrideWithValue(engine),
        audioFocusProvider.overrideWithValue(focus),
        systemMediaProvider.overrideWithValue(system),
        cuePlayerProvider.overrideWithValue(cue),
        playbackRandomProvider.overrideWithValue(Random(5)),
        playerTimeoutsProvider.overrideWithValue(
          const PlayerTimeouts(
            stop: Duration(milliseconds: 40),
            resolve: Duration(seconds: 2),
            load: Duration(seconds: 2),
          ),
        ),
        ...extra,
      ],
    );
    cue.now = () => h.clock.monotonicMs;
    cue.musicAudibleProbe = () => engine.audible;
    _sub = h.container.listen<FocusAudioState>(
      audioCoordinatorProvider,
      (_, next) => audioStates.add(next),
    );
  }

  final AppDatabase db;
  late final SessionHarness h;
  late final FakeMusicEngine engine;
  late final FakeAudioFocus focus;
  late final FakeSystemMedia system;
  late final FakeMediaLibrary port;
  final cue = FakeCuePlayer();
  final audioStates = <FocusAudioState>[];
  late final ProviderSubscription<FocusAudioState> _sub;

  ProviderContainer get c => h.container;
  AudioCoordinator get audio => c.read(audioCoordinatorProvider.notifier);
  FocusAudioState get status => c.read(audioCoordinatorProvider);
  PlayerState get player => c.read(musicPlayerProvider);
  MusicPlayerController get music => c.read(musicPlayerProvider.notifier);
  SessionState get session => h.state;

  Future<void> settle() => flushAsync(150);

  Future<void> boot() async {
    await h.restore();
    await settle();
  }

  Future<StartOutcome> start(
    List<String> tracks, {
    int focusMin = 1,
    int breakMin = 1,
    int cycles = 2,
    bool cueEnabled = true,
    double cueGain = 1,
    bool shuffle = false,
    int? seed,
  }) async {
    final r = await h.coordinator.start(
      SessionConfig(
        preset: SessionPreset.custom,
        focusSeconds: focusMin * 60,
        breakSeconds: breakMin * 60,
        cycles: cycles,
        playlistId: tracks.isEmpty ? null : 'p1',
        trackIds: tracks,
        shuffle: shuffle,
        shuffleSeed: seed,
        cueEnabled: cueEnabled,
        cueGain: cueGain,
      ),
    );
    await settle();
    return r;
  }

  /// Advances the fake clock (firing ticks) until the current phase has
  /// [ms] left.
  Future<void> toRemaining(int ms) async {
    final left = h.remainingMs;
    if (left > ms) await h.scheduler.advance(left - ms);
    await settle();
  }

  int get ordinal => session.snapshot!.phaseOrdinal;

  void kill() {
    _sub.close();
    h.kill();
  }
}

void main() {
  late AppDatabase db;
  late List<String> ids;

  setUp(() async {
    db = memoryDatabase();
    final tracks = musicRepos(db).tracks;
    await tracks.upsertBatch([for (var i = 1; i <= 5; i++) msCandidate(i)]);
    ids = await tracks.orderedIds();
  });
  tearDown(() => db.close());

  Future<_Rig> rig({
    FakeSessionClock? clock,
    List<Override> extra = const [],
  }) async {
    final r = _Rig(db, clock: clock, extra: extra);
    await r.boot();
    addTearDown(() {
      try {
        r.kill();
      } catch (_) {}
    });
    return r;
  }

  String loc(int n) => 'content://media/external_primary/audio/media/$n';

  group('T03 / T18 ownership handoff', () {
    test('Start takes over from standalone, plays the focus snapshot from '
        'its first entry, no auto-restore at the end', () async {
      final r = await rig();
      r.music.playQueue(ids, startIndex: 3); // standalone, track 4
      await r.settle();
      expect(r.engine.loadedUri.toString(), loc(4));
      expect(await r.start(ids), StartOutcome.started);
      expect(r.player.owner, PlaybackOwner.pomodoro);
      expect(r.player.blockedBySession, isTrue);
      expect(r.engine.calls, contains('stop'));
      // Same playlist: still starts at its own first entry, not track 4.
      expect(r.engine.loadedUri.toString(), loc(1));
      expect(r.engine.playing, isTrue);
      expect(r.status.status, FocusMusicStatus.playing);
      expect(r.music.playQueue(ids), PlayCommandResult.blocked);

      expect(await r.h.coordinator.stop(), StopOutcome.cancelled);
      await r.settle();
      expect(r.player.owner, PlaybackOwner.none);
      expect(r.player.hasQueue, isFalse);
      expect(r.player.blockedBySession, isFalse);
      expect(r.engine.playing, isFalse, reason: 'standalone never restored');
      expect(r.status.status, FocusMusicStatus.hidden);
      expect(r.cue.releases, 1);
    });

    test(
      'rapid Start/Stop/Start: one owner, only the last session plays',
      () async {
        final r = await rig();
        await r.start(ids.sublist(0, 2));
        await r.h.coordinator.stop();
        await r.start(ids.sublist(2));
        await r.settle();
        expect(r.session.kind, SessionViewKind.active);
        expect(r.player.owner, PlaybackOwner.pomodoro);
        expect(r.engine.loadedUri.toString(), loc(3));
        expect(r.engine.playing, isTrue);
        expect(r.engine.disposeCount, 0, reason: 'one engine for the process');
        expect(r.focus.held, contains(FocusLease.music));
      },
    );

    test('focus snapshot is immutable: playlist edits do not change it; '
        'shuffle order is the seeded config order', () async {
      final r = await rig();
      await r.start(ids, shuffle: true, seed: 99);
      final expected = focusPlaybackOrder(ids, shuffle: true, seed: 99);
      expect([
        for (var p = 0; p < 5; p++) r.player.queue!.entryAt(p).trackId,
      ], expected);
      expect(
        r.engine.loadedUri.toString(),
        loc(ids.indexOf(expected.first) + 1),
      );
      // A later library change (track removed) does not rebuild the queue.
      await db.customStatement("UPDATE tracks SET availability = 'missing'");
      expect(r.player.queue!.length, 5);
    });
  });

  group('T07 / T08 silence barrier, cues and phase music', () {
    test('focus 6→0: music paused before each of five cues, no overlap, '
        'no zero cue, music stays paused in break', () async {
      final r = await rig();
      await r.start(ids);
      expect(r.engine.audible, isTrue);
      await r.toRemaining(6000);
      expect(r.cue.playCount, 0);
      expect(r.engine.audible, isTrue);
      await r.toRemaining(0);
      expect(r.cue.playCount, 5);
      expect(r.cue.overlaps, everyElement(isFalse));
      expect(r.ordinal, 1, reason: 'now in break');
      expect(r.engine.audible, isFalse);
      expect(r.status.status, FocusMusicStatus.pausedForBreak);
      await r.toRemaining(30000);
      expect(r.engine.audible, isFalse);
      expect(r.cue.playCount, 5, reason: 'no cue in break > 5 s');
    });

    test('break 5..1 → focus: five cues, then the saved entry resumes in '
        'place after the cue was silenced', () async {
      final r = await rig();
      await r.start(ids);
      await r.toRemaining(20000);
      r.engine.position = const Duration(seconds: 40);
      await r.toRemaining(0); // into break
      expect(r.music.focusCheckpoint!.position, const Duration(seconds: 40));
      r.cue.calls.clear();
      r.engine.calls.clear();
      await r.toRemaining(0); // break → focus 2
      expect(r.ordinal, 2);
      expect(r.cue.playCount, 10);
      expect(r.cue.overlaps, everyElement(isFalse));
      final silenceAt = r.cue.calls.lastIndexOf('silence');
      expect(silenceAt, greaterThan(r.cue.calls.lastIndexOf('play')));
      expect(
        r.engine.calls.where((c) => c.startsWith('load')),
        isEmpty,
        reason: 'resumed the same loaded entry, no reload',
      );
      expect(r.engine.audible, isTrue);
      expect(r.status.status, FocusMusicStatus.playing);
    });

    test('final break: no music; completion stops and releases', () async {
      final r = await rig();
      await r.start(ids, cycles: 1);
      await r.toRemaining(0); // final break
      expect(r.status.status, FocusMusicStatus.finished);
      expect(r.engine.audible, isFalse);
      await r.toRemaining(0);
      expect(r.session.kind, SessionViewKind.completed);
      await r.settle();
      expect(r.player.owner, PlaybackOwner.none);
      expect(r.engine.playing, isFalse);
      expect(r.cue.playCount, 10);
    });

    test('T09 duplicate cue tokens never sound twice; pause at 3 s, resume: '
        'later cues only', () async {
      final r = await rig();
      await r.start(ids);
      await r.toRemaining(3000);
      expect(r.cue.playCount, 3);
      final dup = CueEvent(
        token: CueToken(r.session.snapshot!.sessionId, 0, 3),
        revision: r.session.snapshot!.revision,
        phaseKind: PhaseKind.focus,
        isFinalPhase: false,
        audible: true,
      );
      r.audio.dispatch(dup);
      r.audio.dispatch(dup);
      await r.settle();
      expect(r.cue.playCount, 3);
      await r.h.coordinator.pause();
      await r.settle();
      expect(r.status.status, FocusMusicStatus.pausedWithTimer);
      await r.h.scheduler.advance(600000);
      expect(r.cue.playCount, 3, reason: 'no cue while paused');
      await r.h.coordinator.resume();
      await r.settle();
      expect(r.engine.audible, isFalse, reason: 'still in the warning');
      await r.toRemaining(0);
      expect(r.cue.playCount, 5, reason: '2 and 1 only');
    });

    test('T10 scheduler jump 6→2 emits one cue only', () async {
      final r = await rig();
      await r.start(ids);
      await r.toRemaining(6000);
      // The 5 s tick fires 3.5 s late (at 1.5 s left): only the "2" cue.
      await r.h.scheduler.advance(4500, lateByMs: 3500);
      await r.settle();
      expect(r.cue.playCount, 1);
      expect(r.cue.overlaps.single, isFalse);
    });

    test(
      'T29 cue disabled or gain zero: no sound, music still pauses',
      () async {
        final r = await rig();
        await r.start(ids, cueEnabled: false);
        await r.toRemaining(4000);
        expect(r.cue.playCount, 0);
        expect(r.engine.audible, isFalse);
        expect(r.status.status, FocusMusicStatus.pausedForCue);

        await r.h.coordinator.stop();
        await r.start(ids, cueGain: 0);
        await r.toRemaining(4000);
        expect(r.cue.playCount, 0);
        expect(r.engine.audible, isFalse);
      },
    );

    test(
      'cue gain is the captured session value (independent of music)',
      () async {
        final r = await rig();
        await r.start(ids, cueGain: 0.4);
        await r.toRemaining(4500);
        expect(r.cue.plays.single.gain, 0.4);
        expect(r.engine.volume, 0.8, reason: 'music gain untouched');
      },
    );

    test('T24 timer-only session without media access: cues only', () async {
      final r = await rig();
      r.port.permission = MediaPermission.denied;
      await r.start(const []);
      expect(r.status.status, FocusMusicStatus.timerOnly);
      await r.toRemaining(0);
      expect(r.cue.playCount, 5);
      expect(r.engine.calls, isEmpty, reason: 'no music engine use');
      expect(r.focus.cueActivations, greaterThan(0));
    });
  });

  group('A01 / A02 / A03 degraded audio', () {
    test(
      'A01 pause not acknowledged: mute fallback, cue plays silent-safe',
      () async {
        final r = await rig();
        await r.start(ids);
        await r.toRemaining(5200);
        r.engine.pauseHangs = true;
        await r.h.scheduler.advance(200);
        await Future<void>.delayed(const Duration(milliseconds: 400));
        await r.settle();
        expect(r.engine.volume, 0, reason: 'muted fallback');
        expect(r.cue.playCount, 1);
        expect(r.cue.overlaps.single, isFalse);
        expect(r.session.snapshot!.phaseOrdinal, 0);
      },
    );

    test('A01 neither pause nor mute confirmed: cue suppressed, degraded, '
        'timer unaffected', () async {
      final r = await rig();
      await r.start(ids);
      await r.toRemaining(5200);
      r.engine
        ..pauseHangs = true
        ..volumeHangs = true;
      await r.h.scheduler.advance(200);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await r.settle();
      expect(r.cue.playCount, 0);
      expect(r.status.status, FocusMusicStatus.pausedForCue);
      await r.toRemaining(0);
      expect(r.ordinal, 1, reason: 'timer kept going');
      expect(r.cue.playCount, 0, reason: 'never overlap knowingly');
      expect(r.status.cueIssue, CueIssue.silenceUnconfirmed);
    });

    test('A02 cue preload fails: visual only, no retry storm', () async {
      final r = await rig();
      r.cue.preloadOk = false;
      await r.start(ids);
      await r.toRemaining(0);
      expect(r.cue.playCount, 0);
      expect(r.cue.preloads, 1);
      expect(r.status.cueIssue, CueIssue.assetUnavailable);
      expect(r.ordinal, 1);
    });

    test('A03 stuck cue at the next focus keeps music held', () async {
      final r = await rig();
      await r.start(ids);
      await r.toRemaining(0); // break
      await r.toRemaining(1500);
      r.cue.silenceHangs = true;
      r.engine.calls.clear();
      await r.toRemaining(0); // focus 2
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await r.settle();
      expect(r.ordinal, 2);
      expect(r.engine.audible, isFalse);
      expect(r.engine.calls, isNot(contains('play')));
    });
  });

  group('T11 races and stale effects', () {
    test(
      'warning begins while a slow load is pending: no music afterwards',
      () async {
        final r = await rig();
        final gate = Completer<void>();
        r.engine.loadGate = gate;
        await r.start(ids, focusMin: 1);
        await r.toRemaining(4000);
        gate.complete();
        await r.settle();
        expect(r.engine.playCount, 0);
        expect(r.engine.audible, isFalse);
      },
    );

    test('Stop during a cue dispatch: the late cue is compensated', () async {
      final r = await rig();
      await r.start(ids);
      await r.toRemaining(5100);
      final gate = Completer<void>();
      r.cue.playGate = gate;
      await r.h.scheduler.advance(150);
      await r.h.coordinator.stop();
      gate.complete();
      await r.settle();
      expect(r.cue.playing, isFalse);
      expect(r.engine.playing, isFalse);
      expect(r.player.owner, PlaybackOwner.none);
    });

    test('stale native completion of the old session cannot move the new '
        'one', () async {
      final r = await rig();
      await r.start(ids);
      final oldToken = r.engine.token;
      await r.h.coordinator.stop();
      await r.start(ids.sublist(1));
      await r.settle();
      r.engine.emitError(
        const EngineFailure(EngineFailureKind.transient),
        forToken: oldToken,
      );
      await r.settle();
      expect(r.player.queue!.position, 0);
      expect(r.engine.loadedUri.toString(), loc(2));
      expect(r.engine.playing, isTrue);
    });
  });

  group('A04 / A06 / T25 user intent and media commands', () {
    test('manual pause survives break, timer pause/resume and next focus; '
        'only Resume music in eligible focus clears it', () async {
      final r = await rig();
      await r.start(ids);
      expect(r.audio.pauseMusic(), isTrue);
      await r.settle();
      expect(r.engine.audible, isFalse);
      expect(r.status.status, FocusMusicStatus.pausedByUser);
      expect(r.status.canResumeMusic, isTrue);
      await r.h.coordinator.pause();
      await r.h.coordinator.resume();
      await r.settle();
      expect(r.engine.audible, isFalse, reason: 'timer resume is not music');
      await r.toRemaining(0); // break
      expect(r.audio.resumeMusic(), isFalse, reason: 'blocked in break');
      await r.toRemaining(0); // focus 2
      expect(r.engine.audible, isFalse, reason: 'no auto-resume');
      expect(r.status.status, FocusMusicStatus.pausedByUser);
      expect(r.audio.resumeMusic(), isTrue);
      await r.settle();
      expect(r.engine.audible, isTrue);
    });

    test('OS commands in break/warning/paused: rejected, pause records a '
        'hold, nothing queued', () async {
      final r = await rig();
      await r.start(ids);
      await r.toRemaining(0); // break
      for (final c in [
        SystemMediaCommand.play,
        SystemMediaCommand.next,
        SystemMediaCommand.previous,
      ]) {
        await r.system.send(c);
      }
      await r.system.send(SystemMediaCommand.seek, position: Duration.zero);
      await r.settle();
      expect(r.engine.audible, isFalse);
      expect(r.player.queue!.position, 0);
      await r.system.send(SystemMediaCommand.pause);
      await r.toRemaining(0); // focus 2
      expect(r.engine.audible, isFalse, reason: 'pause in break held it');
      await r.system.send(SystemMediaCommand.play);
      await r.settle();
      expect(r.engine.audible, isFalse, reason: 'OS play never resumes');
      expect(r.system.last!.canPlay, isFalse);
    });

    test('OS next in eligible focus moves the queue, keeps intent', () async {
      final r = await rig();
      await r.start(ids);
      await r.system.send(SystemMediaCommand.next);
      await r.settle();
      expect(r.engine.loadedUri.toString(), loc(2));
      expect(r.engine.audible, isTrue);
    });

    test('A06 OS Stop during focus: music held, timer not cancelled', () async {
      final r = await rig();
      await r.start(ids);
      await r.system.send(SystemMediaCommand.stop);
      await r.settle();
      expect(r.session.kind, SessionViewKind.active);
      expect(r.session.isRunning, isTrue);
      expect(r.engine.audible, isFalse);
      expect(r.player.owner, PlaybackOwner.pomodoro);
      expect(r.status.status, FocusMusicStatus.pausedByUser);
    });
  });

  group('T19 interruptions', () {
    test('interruption: music held (no auto-resume), cues suppressed while '
        'it lasts, cues back after it ends', () async {
      final r = await rig();
      await r.start(ids);
      r.focus.emit(FocusEvent.interruptionBegan);
      await r.settle();
      expect(r.engine.audible, isFalse);
      expect(r.status.status, FocusMusicStatus.pausedBySystem);
      await r.toRemaining(3500);
      expect(r.cue.playCount, 0);
      r.focus.emit(FocusEvent.interruptionEnded);
      await r.settle();
      await r.toRemaining(0);
      expect(r.cue.playCount, 3, reason: 'cues 3, 2, 1 after it ended');
      await r.toRemaining(0); // focus 2
      expect(r.engine.audible, isFalse, reason: 'still held');
      expect(r.audio.resumeMusic(), isTrue);
      await r.settle();
      expect(r.engine.audible, isTrue);
    });

    test('headphones unplugged in a warning: no cue through the speaker for '
        'the rest of that phase', () async {
      final r = await rig();
      await r.start(ids);
      await r.toRemaining(4500);
      expect(r.cue.playCount, 1);
      r.focus.emit(FocusEvent.becomingNoisy);
      await r.settle();
      await r.toRemaining(0);
      expect(r.cue.playCount, 1);
      await r.toRemaining(0); // break warning cues of the next phase are ok
      expect(r.cue.playCount, 6);
    });

    test(
      'denied cue focus: cue suppressed, reported, timer continues',
      () async {
        final r = await rig();
        await r.start(const []);
        r.focus.grantCue = false;
        await r.toRemaining(0);
        expect(r.cue.playCount, 0);
        expect(r.status.cueIssue, CueIssue.blockedBySystem);
        expect(r.ordinal, 1);
      },
    );
  });

  group('T17 unavailable media', () {
    test(
      'all entries missing: bounded skip, timer-only fallback, retry',
      () async {
        final r = await rig();
        for (var i = 1; i <= 5; i++) {
          r.port.checkResults[loc(i)] = SourceCheck.missing;
        }
        await r.start(ids);
        await r.settle();
        expect(r.status.status, FocusMusicStatus.unavailable);
        expect(r.engine.playCount, 0);
        expect(r.status.canResumeMusic, isTrue);
        r.port.checkResults.clear();
        await db.customStatement(
          "UPDATE tracks SET availability = 'available'",
        );
        expect(r.audio.resumeMusic(), isTrue);
        await r.settle();
        expect(r.engine.audible, isTrue);
        expect(r.session.isRunning, isTrue);
      },
    );
  });

  group('T13 / T30 / A08 recovery and checkpoints', () {
    test('cold recovery: silent until consent, then resumes the saved entry '
        'and position', () async {
      final clock = FakeSessionClock();
      final r = await rig(clock: clock);
      await r.start(ids, focusMin: 10);
      await r.system.send(SystemMediaCommand.next); // entry 1
      await r.settle();
      r.engine.position = const Duration(seconds: 33);
      await r.h.coordinator.pause(); // checkpoint at a meaningful action
      await r.settle();
      await r.h.coordinator.resume();
      await r.settle();
      r.kill();

      final r2 = _Rig(db, clock: clock);
      await r2.boot();
      expect(r2.session.kind, SessionViewKind.recovery);
      expect(r2.engine.calls, isEmpty, reason: 'no autonomous playback');
      expect(r2.cue.playCount, 0);
      expect(r2.status.status, FocusMusicStatus.recoveryPending);
      expect(await r2.h.coordinator.resumeRecovered(), isTrue);
      await r2.settle();
      expect(r2.engine.calls, ['load:2', 'seek:33000', 'play']);
      expect(r2.engine.audible, isTrue);
      r2.kill();
    });

    test(
      'recovered user hold stays held; malformed checkpoint holds too',
      () async {
        final clock = FakeSessionClock();
        final r = await rig(clock: clock);
        await r.start(ids, focusMin: 10);
        r.audio.pauseMusic();
        await r.settle();
        final id = r.session.snapshot!.sessionId;
        r.kill();

        final r2 = _Rig(db, clock: clock);
        await r2.boot();
        await r2.h.coordinator.resumeRecovered();
        await r2.settle();
        expect(r2.engine.playCount, 0);
        expect(r2.status.status, FocusMusicStatus.pausedByUser);
        r2.kill();

        await db.customStatement(
          "UPDATE session_effects SET playback_snapshot_json = '{broken' "
          "WHERE session_id = '$id'",
        );
        final r3 = _Rig(db, clock: clock);
        await r3.boot();
        await r3.h.coordinator.resumeRecovered();
        await r3.settle();
        expect(r3.engine.playCount, 0);
        expect(r3.status.status, FocusMusicStatus.pausedByUser);
        expect(r3.audio.resumeMusic(), isTrue);
        await r3.settle();
        expect(r3.engine.loadedUri.toString(), loc(1));
        expect(r3.engine.audible, isTrue);
        r3.kill();
      },
    );

    test(
      'recovery in a break or completed while dead: no music, no cue',
      () async {
        final clock = FakeSessionClock();
        final r = await rig(clock: clock);
        await r.start(ids, cycles: 1);
        r.kill();
        clock.elapse(10 * 60 * 1000);
        final r2 = _Rig(db, clock: clock);
        await r2.boot();
        expect(r2.session.kind, SessionViewKind.completed);
        expect(r2.engine.calls, isEmpty);
        expect(r2.cue.playCount, 0);
        r2.kill();
      },
    );

    test(
      'T28 checkpoint failure: reported, timer and music unaffected',
      () async {
        final failing = _FailingSnapshots();
        final r = await rig(
          extra: [
            playbackSnapshotRepositoryProvider.overrideWithValue(failing),
          ],
        );
        await r.start(ids);
        await r.settle();
        expect(failing.writes, greaterThan(0));
        expect(r.status.checkpointUnsaved, isTrue);
        expect(r.engine.audible, isTrue);
        await r.toRemaining(0);
        expect(r.ordinal, 1);
      },
    );

    test('checkpoints are written at actions, not per position', () async {
      final r = await rig();
      await r.start(ids);
      final id = r.session.snapshot!.sessionId;
      Future<String?> stored() =>
          r.c.read(playbackSnapshotRepositoryProvider).readPlaybackSnapshot(id);
      final first = await stored();
      expect(first, isNotNull);
      r.engine.position = const Duration(seconds: 12);
      await r.h.scheduler.advance(10000);
      expect(await stored(), first, reason: 'no write on ticks/position');
      r.audio.pauseMusic();
      await r.settle();
      expect(await stored(), contains('"userHold":true'));
      expect(await stored(), isNot(contains('content://')));
    });
  });

  group('A07 single instances', () {
    test(
      'repeated sessions reuse one engine, one cue player, one OS bridge',
      () async {
        final r = await rig();
        for (var i = 0; i < 3; i++) {
          await r.start(ids);
          await r.toRemaining(4000);
          await r.h.coordinator.stop();
          await r.settle();
        }
        expect(r.engine.disposeCount, 0);
        expect(r.system.initCount, 1);
        expect(identical(r.c.read(cuePlayerProvider), r.cue), isTrue);
        expect(r.cue.overlaps, everyElement(isFalse));
        expect(r.player.owner, PlaybackOwner.none);
      },
    );
  });
}
