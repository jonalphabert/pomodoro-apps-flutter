import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/features/pomodoro/application/session_coordinator.dart';
import 'package:focusflow/features/pomodoro/application/session_state.dart';
import 'package:focusflow/features/pomodoro/domain/session_recovery.dart';
import 'package:focusflow/features/pomodoro/domain/session_snapshot.dart';

import '../../../helpers/fake_clock.dart';
import '../../../helpers/session_harness.dart';
import '../../../helpers/test_database.dart';

const min = minuteMs;

void main() {
  late AppDatabase db;
  late SessionHarness h;

  setUp(() async {
    db = memoryDatabase();
    h = SessionHarness(db: db);
    await h.restore();
  });
  tearDown(() async {
    h.kill();
    await db.close();
  });

  test('restore with nothing stored → idle, no scheduler', () {
    expect(h.state.kind, SessionViewKind.idle);
    expect(h.scheduler.pendingCount, 0);
    expect(h.clock.resyncCount, 1);
  });

  group('T03 start', () {
    test(
      'durable before visible: active only after the insert committed',
      () async {
        h.repo.gate = Completer<void>();
        final f = h.coordinator.start(testConfig());
        await flushAsync();
        expect(h.state.kind, SessionViewKind.idle);
        expect(h.state.starting, isTrue);
        expect(await h.row(), isNull);
        h.repo.gate!.complete();
        expect(await f, StartOutcome.started);
        expect(h.state.kind, SessionViewKind.active);
        expect((await h.row())!.status, 'running');
      },
    );

    test(
      'double tap / concurrent start → one session, one scheduler',
      () async {
        h.repo.gate = Completer<void>();
        final a = h.coordinator.start(testConfig());
        final b = h.coordinator.start(testConfig(focusMin: 50));
        h.repo.gate!.complete();
        expect(await Future.wait([a, b]), [
          StartOutcome.started,
          StartOutcome.alreadyActive,
        ]);
        await flushAsync();
        expect(h.repo.inserts, 1);
        expect(h.state.snapshot!.config.focusSeconds, 1500);
        expect(h.scheduler.pendingCount, 1);
        expect(await db.select(db.activeSession).get(), hasLength(1));
      },
    );

    test('invalid config is rejected without side effects', () async {
      expect(
        await h.coordinator.start(testConfig(focusMin: 0)),
        StartOutcome.rejected,
      );
      expect(h.repo.inserts, 0);
      expect(h.state.kind, SessionViewKind.idle);
    });

    test(
      'T28 failed insert: nothing starts, error shown, retry works',
      () async {
        h.repo.failInserts = 1;
        expect(await h.start(), StartOutcome.failed);
        expect(h.state.kind, SessionViewKind.idle);
        expect(h.state.issue?.kind, SessionIssueKind.startFailed);
        expect(h.scheduler.pendingCount, 0);
        expect(await h.row(), isNull);
        expect(await h.start(), StartOutcome.started);
        expect(h.state.issue, isNull);
      },
    );
  });

  group('T04 full session with fake time', () {
    test(
      '2 × 25/5: F1 B1 F2 B2 → completed at 60 min; 20 cues; exact summary',
      () async {
        await h.start();
        final ordinals = <int>[];
        void track() {
          final o = h.state.snapshot?.phaseOrdinal;
          if (o != null && (ordinals.isEmpty || ordinals.last != o)) {
            ordinals.add(o);
          }
        }

        for (var i = 0; i < 61; i++) {
          await h.scheduler.advance(min);
          track();
          expect(h.state.remainingMs, greaterThanOrEqualTo(0));
        }
        expect(ordinals, [0, 1, 2, 3, 4]);
        expect(h.state.kind, SessionViewKind.completed);
        expect(h.cues.seconds, [
          for (var p = 0; p < 4; p++) ...[5, 4, 3, 2, 1],
        ]);
        expect(h.cues.events.map((e) => e.token).toSet(), hasLength(20));
        final s = h.state.summary!;
        expect(s.completedFocusBlocks, 2);
        expect(s.plannedMs, 60 * min);
        expect(s.actualMs, 60 * min);
        expect(s.actualQuality, ElapsedQuality.exact);
        expect((await h.row())!.status, 'completed');
        expect(
          h.scheduler.pendingCount,
          0,
          reason: 'no wakeups after completion',
        );
      },
    );

    test('ticks once per displayed second, not per frame', () async {
      await h.start();
      final before = h.scheduler.scheduledCount;
      await h.scheduler.advance(10 * 1000);
      expect(h.scheduler.scheduledCount - before, 10);
      expect(h.repo.updates, 0, reason: 'no per-second writes');
    });

    test(
      'late timer callbacks keep original deadlines and unique cues',
      () async {
        await h.start();
        await h.scheduler.advance(31 * min, lateByMs: 350);
        expect(h.state.snapshot!.phaseOrdinal, 2);
        expect(h.state.snapshot!.deadlineMonotonicMs, 1000000 + 55 * min);
        final tokens = h.cues.events.map((e) => e.token).toList();
        expect(tokens.toSet().length, tokens.length);
      },
    );

    test('acknowledge clears the record and returns to setup', () async {
      await h.start(testConfig(focusMin: 1, breakMin: 1, cycles: 1));
      await h.scheduler.advance(2 * min);
      expect(h.state.kind, SessionViewKind.completed);
      await h.coordinator.acknowledgeCompletion();
      expect(h.state.kind, SessionViewKind.idle);
      expect(await h.row(), isNull);
      await h.coordinator.acknowledgeCompletion(); // duplicate: no-op
      expect(h.state.kind, SessionViewKind.idle);
    });
  });

  group('T05 pause/resume', () {
    test(
      'pause at 12.3 s, 10 min later: exact remainder, no cues, no wakeups',
      () async {
        await h.start();
        await h.scheduler.advance(25 * min - 12300);
        expect(await h.coordinator.pause(), isTrue);
        expect(h.state.isPaused, isTrue);
        expect(h.state.snapshot!.pausedRemainingMs, 12300);
        expect((await h.row())!.pausedRemainingMs, 12300);
        expect(h.scheduler.pendingCount, 0);
        await h.scheduler.advance(10 * min);
        expect(h.cues.events, isEmpty);
        expect(h.state.remainingMs, 12300);
        expect(await h.coordinator.resume(), isTrue);
        await h.scheduler.advance(12300);
        expect(h.state.snapshot!.phaseOrdinal, 1);
        expect(h.cues.seconds, [5, 4, 3, 2, 1]);
      },
    );

    test('repeated pause/resume is safe and idempotent', () async {
      await h.start();
      expect(await h.coordinator.pause(), isTrue);
      expect(await h.coordinator.pause(), isFalse);
      expect(await h.coordinator.resume(), isTrue);
      expect(await h.coordinator.resume(), isFalse);
      final results = await Future.wait([
        h.coordinator.pause(),
        h.coordinator.resume(),
        h.coordinator.pause(),
      ]);
      expect(results, [true, true, true]);
      expect(h.state.isPaused, isTrue);
      expect(h.scheduler.pendingCount, 0);
    });

    test(
      'T09 pause at 3 s / resume: no repeated cue, next ones only',
      () async {
        await h.start();
        await h.scheduler.advance(25 * min - 2500);
        expect(h.cues.seconds, [5, 4, 3]);
        await h.coordinator.pause();
        await h.scheduler.advance(min);
        await h.coordinator.resume();
        await h.scheduler.advance(10);
        expect(h.cues.seconds, [5, 4, 3]);
        await h.scheduler.advance(3000);
        expect(h.cues.seconds, [5, 4, 3, 2, 1]);
      },
    );

    test('pause write failure keeps the session running and says so', () async {
      await h.start();
      h.repo.failUpdates = 1;
      expect(await h.coordinator.pause(), isFalse);
      expect(h.state.isRunning, isTrue);
      expect(h.state.issue?.kind, SessionIssueKind.commandFailed);
      expect(h.scheduler.pendingCount, 1);
      expect(await h.coordinator.pause(), isTrue);
    });

    test(
      'pause exactly at a boundary reconciles first (pauses the break)',
      () async {
        await h.start();
        h.clock.elapse(25 * min); // deadline reached, tick not delivered yet
        expect(await h.coordinator.pause(), isTrue);
        expect(h.state.snapshot!.phaseOrdinal, 1);
        expect(h.state.snapshot!.pausedRemainingMs, 5 * min);
      },
    );
  });

  group('T06 stop', () {
    test('stop cancels, clears the record, no leaked wakeups', () async {
      await h.start();
      await h.scheduler.advance(3 * min);
      expect(await h.coordinator.stop(), StopOutcome.cancelled);
      expect(h.state.kind, SessionViewKind.idle);
      expect(await h.row(), isNull);
      expect(h.scheduler.pendingCount, 0);
      expect(await h.coordinator.stop(), StopOutcome.ignored);
    });

    test('stop after the final deadline completes instead (no retroactive '
        'cancel)', () async {
      await h.start(testConfig(focusMin: 1, breakMin: 1, cycles: 1));
      h.clock.elapse(2 * min);
      expect(await h.coordinator.stop(), StopOutcome.completedInstead);
      expect(h.state.kind, SessionViewKind.completed);
      expect((await h.row())!.status, 'completed');
      expect(await h.coordinator.pause(), isFalse);
    });

    test(
      'stop while paused works; rapid start/stop ×10 leaks nothing',
      () async {
        for (var i = 0; i < 10; i++) {
          await h.start();
          if (i.isEven) await h.coordinator.pause();
          expect(await h.coordinator.stop(), StopOutcome.cancelled);
        }
        expect(h.scheduler.pendingCount, 0);
        expect(await db.select(db.activeSession).get(), isEmpty);
      },
    );

    test('stop write failure keeps the session and reports it', () async {
      await h.start();
      h.repo.failUpdates = 1;
      expect(await h.coordinator.stop(), StopOutcome.failed);
      expect(h.state.kind, SessionViewKind.active);
      expect(h.state.issue?.kind, SessionIssueKind.commandFailed);
    });

    test('cancelled record that could not be cleared is cleared by the next '
        'Start', () async {
      await h.start();
      h.repo.failClears = 1;
      expect(await h.coordinator.stop(), StopOutcome.cancelled);
      expect((await h.row())!.status, 'cancelled');
      expect(await h.start(), StartOutcome.started);
      expect((await h.row())!.status, 'running');
    });
  });

  group('T10 stale callbacks and identity', () {
    test(
      'a cancelled timer that fires anyway is ignored (stop → new session)',
      () async {
        await h.start();
        await h.scheduler.advance(1000);
        await h.coordinator.stop();
        await h.start(testConfig(focusMin: 50));
        final rev = h.state.snapshot!.revision;
        for (final cb in h.scheduler.cancelledCallbacks) {
          cb();
        }
        await flushAsync();
        expect(h.state.snapshot!.revision, rev);
        expect(h.state.snapshot!.config.focusSeconds, 3000);
        expect(h.scheduler.pendingCount, 1);
      },
    );

    test('ticks are coalesced while a write is slow', () async {
      await h.start();
      await h.scheduler.advance(25 * min - 6000);
      h.repo.gate = Completer<void>();
      await h.scheduler.advance(1000); // shown 5 → write blocks
      final pendingBefore = h.scheduler.pendingCount;
      expect(pendingBefore, 0, reason: 'no new tick while one is in flight');
      h.repo.gate!.complete();
      h.repo.gate = null;
      await flushAsync();
      expect(h.cues.seconds, [5]);
      expect(h.scheduler.pendingCount, 1);
    });

    test(
      'a cue whose write outlived its second is dropped (at most once)',
      () async {
        await h.start();
        await h.scheduler.advance(25 * min - 5500);
        h.repo.gate = Completer<void>();
        await h.scheduler.advance(500); // shown 5, write held
        h.clock.elapse(1200); // the write takes 1.2 s
        h.repo.gate!.complete();
        h.repo.gate = null;
        await flushAsync();
        expect(h.cues.seconds, isEmpty);
        expect(h.logs.any((l) => l.contains('late cue dropped')), isTrue);
        await h.scheduler.advance(1000);
        expect(h.cues.seconds, [3]);
      },
    );
  });

  group('T28 checkpoint failure', () {
    test('timer keeps going, cue suppressed, Retry saves', () async {
      await h.start();
      await h.scheduler.advance(25 * min - 5500);
      h.repo.failUpdates = 1;
      await h.scheduler.advance(500); // shown 5 → marker write fails
      expect(h.state.unsaved, isTrue);
      expect(h.state.issue?.kind, SessionIssueKind.saveFailed);
      expect(h.cues.events, isEmpty, reason: 'undurable cue suppressed');
      await h.scheduler.advance(2000);
      expect(h.cues.events, isEmpty, reason: 'no cues while unsaved');
      expect(h.state.displaySeconds, 3);
      final updatesBefore = h.repo.updates;
      await h.scheduler.advance(1000);
      expect(h.repo.updates, updatesBefore, reason: 'no automatic retry loop');
      expect(await h.coordinator.retrySave(), isTrue);
      expect(h.state.unsaved, isFalse);
      expect((await h.row())!.lastCueSecond, 2);
      await h.scheduler.advance(1000);
      expect(h.cues.seconds, [1]);
    });
  });

  group('T12/T13 clocks and lifecycle', () {
    test('wall clock ±1 h while alive changes nothing', () async {
      await h.start();
      await h.scheduler.advance(10 * min);
      h.clock.wallMs += 60 * min;
      await h.scheduler.advance(1000);
      h.clock.wallMs -= 120 * min;
      await h.scheduler.advance(1000);
      expect(h.state.remainingMs, 15 * min - 2000);
    });

    test(
      'background without callbacks: resume catches up, no missed cues',
      () async {
        await h.start();
        h.clock.elapse(25 * min + 5 * min + 3 * min); // into Focus 2, silent
        await h.coordinator.onAppResumed();
        await h.coordinator.onAppResumed(); // duplicate lifecycle callback
        await flushAsync();
        expect(h.clock.resyncCount, greaterThanOrEqualTo(3));
        expect(h.state.snapshot!.phaseOrdinal, 2);
        expect(h.state.remainingMs, 22 * min);
        expect(h.cues.events, isEmpty);
        expect((await h.row())!.phaseOrdinal, 2);
      },
    );

    test('resume inside a warning window: current second not cued', () async {
      await h.start();
      h.clock.elapse(25 * min - 2500);
      await h.coordinator.onAppResumed();
      await h.scheduler.advance(100);
      expect(h.cues.seconds, isEmpty);
      await h.scheduler.advance(1000);
      expect(h.cues.seconds, [2]);
    });

    test('paused session stays paused across app resume', () async {
      await h.start();
      await h.coordinator.pause();
      h.clock.elapse(60 * min);
      await h.coordinator.onAppResumed();
      expect(h.state.isPaused, isTrue);
      expect(h.scheduler.pendingCount, 0);
    });
  });

  group('T13/T30 cold recovery', () {
    Future<SessionHarness> restart({
      String? boot = 'boot-1',
      int monoJump = 0,
    }) async {
      h.kill();
      final clock = FakeSessionClock(
        monotonicMs: h.clock.monotonicMs + monoJump,
        wallMs: h.clock.wallMs,
        bootToken: boot,
      );
      h = SessionHarness(db: db, clock: clock);
      await h.restore();
      return h;
    }

    test('running, same boot: recovery prompt with exact projection, no '
        'effects until Resume', () async {
      await h.start();
      await h.scheduler.advance(7 * min);
      await restart();
      h.clock.elapse(3 * min); // prompt open
      await h.scheduler.advance(2000);
      expect(h.state.kind, SessionViewKind.recovery);
      expect(h.state.recovery!.basis, RecoveryTimeBasis.monotonic);
      expect(h.state.remainingMs, 15 * min - 2000);
      expect(h.cues.events, isEmpty);
      expect(h.repo.updates, 0, reason: 'projection is in memory only');
      expect(await h.coordinator.resumeRecovered(), isTrue);
      expect(h.state.kind, SessionViewKind.active);
      expect((await h.row())!.revision, greaterThan(0));
    });

    test('boot mismatch: wall-clock estimate disclosed', () async {
      await h.start();
      await h.scheduler.advance(min);
      await restart(boot: 'boot-2', monoJump: -900000);
      expect(h.state.recovery!.basis, RecoveryTimeBasis.wallClockEstimate);
      expect(h.state.remainingMs, 24 * min);
    });

    test(
      'paused recovery keeps the exact remainder and stays paused',
      () async {
        await h.start();
        await h.scheduler.advance(25 * min - 12300);
        await h.coordinator.pause();
        await restart(boot: 'other');
        h.clock.elapse(5 * 60 * min);
        expect(h.state.recovery!.basis, RecoveryTimeBasis.frozen);
        expect(h.state.remainingMs, 12300);
        expect(await h.coordinator.resumeRecovered(), isTrue);
        expect(h.state.kind, SessionViewKind.active);
        expect(h.state.isPaused, isTrue);
      },
    );

    test(
      'recovery in a warning window never cues the recovered second',
      () async {
        await h.start();
        await h.scheduler.advance(10 * min);
        await restart();
        h.clock.elapse(15 * min - 2500);
        await h.scheduler.advance(1000); // prompt open, projection ticks
        expect(h.cues.events, isEmpty);
        await h.coordinator.resumeRecovered();
        await h.scheduler.advance(10);
        expect(h.cues.events, isEmpty);
        await h.scheduler.advance(600);
        expect(h.cues.seconds, [1]);
      },
    );

    test('T30 final break finished while the app was dead → completed once, '
        'no old cue', () async {
      await h.start(testConfig(focusMin: 1, breakMin: 1, cycles: 1));
      await restart(monoJump: 10 * min);
      expect(h.state.kind, SessionViewKind.completed);
      expect(h.state.summary!.actualQuality, ElapsedQuality.approximate);
      expect(h.cues.events, isEmpty);
      expect((await h.row())!.status, 'completed');
    });

    test(
      'deadline passes while the recovery prompt is open → completion',
      () async {
        await h.start(testConfig(focusMin: 1, breakMin: 1, cycles: 1));
        await h.scheduler.advance(30 * 1000);
        await restart();
        expect(h.state.kind, SessionViewKind.recovery);
        await h.scheduler.advance(2 * min);
        expect(h.state.kind, SessionViewKind.completed);
        expect(
          h.states.where((s) => s.kind == SessionViewKind.completed),
          hasLength(1),
        );
        expect(await h.coordinator.resumeRecovered(), isFalse);
      },
    );

    test('End from recovery cancels and clears', () async {
      await h.start();
      await restart();
      await h.coordinator.endRecovered();
      expect(h.state.kind, SessionViewKind.idle);
      expect(await h.row(), isNull);
    });

    test(
      'completed but unacknowledged session is shown again after restart',
      () async {
        await h.start(testConfig(focusMin: 1, breakMin: 1, cycles: 1));
        await h.scheduler.advance(3 * min);
        await restart();
        expect(h.state.kind, SessionViewKind.completed);
        expect(h.repo.updates, 0, reason: 'already durable');
      },
    );
  });

  group('T28 invalid / blocked records', () {
    Future<void> reopen() async {
      h.kill();
      h = SessionHarness(db: db);
      await h.restore();
    }

    test(
      'corrupt snapshot → invalid recovery, End removes only that row',
      () async {
        final settingsBefore = await db.select(db.settings).getSingle();
        await insertRawSession(db, configJson: '{oops');
        await reopen();
        expect(h.state.kind, SessionViewKind.recovery);
        expect(h.state.recovery!.kind, RecoveryKind.invalid);
        expect(h.state.snapshot, isNull);
        expect(await h.coordinator.resumeRecovered(), isFalse);
        await h.coordinator.endRecovered();
        expect(h.state.kind, SessionViewKind.idle);
        expect(await h.row(), isNull);
        expect(await db.select(db.settings).getSingle(), settingsBefore);
      },
    );

    test('load failure → retryable, nothing deleted', () async {
      h.kill();
      h = SessionHarness(db: db);
      h.repo.failLoad = true;
      await h.restore();
      expect(h.state.issue?.kind, SessionIssueKind.loadFailed);
      h.repo.failLoad = false;
      await h.coordinator.retryRestore();
      expect(h.state.kind, SessionViewKind.idle);
    });

    test(
      'pre-existing pending cleanup marker blocks Start and is preserved',
      () async {
        await insertRawSession(
          db,
          sessionId: 'poc',
          configJson: testConfig().encode(),
        );
        await db
            .into(db.sessionEffects)
            .insert(
              SessionEffectsCompanion.insert(
                sessionId: const Value('poc'),
                dndCleanupPending: const Value(1),
                updatedAtMs: 1,
              ),
            );
        await reopen();
        expect(h.state.kind, SessionViewKind.idle);
        expect(h.state.cleanupBlocked, isTrue);
        expect(await h.start(), StartOutcome.rejected);
        expect(await db.select(db.sessionEffects).get(), hasLength(1));
        expect((await h.row())!.sessionId, 'poc');
      },
    );
  });

  group('T29 cue disabled', () {
    test('events carry audible=false; warning state still shown', () async {
      await h.start(testConfig(cueEnabled: false));
      await h.scheduler.advance(25 * min - 3000);
      expect(h.state.isWarning, isTrue);
      expect(h.cues.events, isNotEmpty);
      expect(h.cues.events.every((e) => !e.audible), isTrue);
    });
  });

  test('provider disposal cancels the scheduler', () async {
    await h.start();
    expect(h.scheduler.pendingCount, 1);
    h.container.dispose();
    expect(h.scheduler.pendingCount, 0);
    h = SessionHarness(db: db); // for tearDown
  });

  test('snapshot status helpers', () {
    expect(SessionStatus.values.map((s) => s.name), [
      'running',
      'paused',
      'completed',
      'cancelled',
    ]);
  });
}
