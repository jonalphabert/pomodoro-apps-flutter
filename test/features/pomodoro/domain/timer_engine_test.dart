import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/clock/clock.dart';
import 'package:focusflow/features/pomodoro/domain/pomodoro_config.dart';
import 'package:focusflow/features/pomodoro/domain/session_config.dart';
import 'package:focusflow/features/pomodoro/domain/session_snapshot.dart';
import 'package:focusflow/features/pomodoro/domain/timer_engine.dart';

const min = 60 * 1000;

SessionConfig cfg({int focusMin = 25, int breakMin = 5, int cycles = 2}) =>
    SessionConfig(
      preset: SessionPreset.custom,
      focusSeconds: focusMin * 60,
      breakSeconds: breakMin * 60,
      cycles: cycles,
    );

/// Tiny simulation of the coordinator's live loop: wake when the displayed
/// second changes (as the production scheduler does), reconcile live.
class Sim {
  Sim(SessionConfig config, {this.mono = 5000, this.wall = 1767225600000})
    : snap = TimerEngine.start(
        sessionId: 's1',
        config: config,
        now: ClockSample(monotonicMs: mono, wallMs: wall),
        bootToken: 'b',
      );

  int mono;
  int wall;
  SessionSnapshot snap;
  final cues = <CueToken>[];
  final seen = <(int, int)>[]; // (ordinal, display seconds) observed
  int minRemainingSeen = 1 << 30;

  ClockSample get now => ClockSample(monotonicMs: mono, wallMs: wall);

  void step(ReconcileMode mode) {
    final r = TimerEngine.reconcile(snap, now, mode: mode);
    snap = r.snapshot;
    if (r.cue != null) cues.add(r.cue!);
    final rem = TimerEngine.remainingMs(snap, mono);
    expect(rem, greaterThanOrEqualTo(0));
    if (rem < minRemainingSeen) minRemainingSeen = rem;
    seen.add((snap.phaseOrdinal, TimerEngine.displaySeconds(rem)));
  }

  /// Runs live ticks until [untilMono] (or completion).
  void runLive(int untilMono, {int lateMs = 0}) {
    while (snap.status == SessionStatus.running && mono < untilMono) {
      final wait = TimerEngine.msUntilNextDisplayChange(snap, mono);
      final next = mono + (wait <= 0 ? 1 : wait) + lateMs;
      if (next > untilMono) {
        advance(untilMono - mono);
        step(ReconcileMode.live);
        break;
      }
      advance(next - mono);
      step(ReconcileMode.live);
    }
  }

  void advance(int ms) {
    mono += ms;
    wall += ms;
  }
}

void main() {
  group('start and display', () {
    test('Start enters Focus 1 immediately with a monotonic deadline', () {
      final s = Sim(cfg());
      expect(s.snap.status, SessionStatus.running);
      expect(s.snap.phaseOrdinal, 0);
      expect(s.snap.deadlineMonotonicMs, 5000 + 25 * min);
      expect(s.snap.deadlineUtcMs, s.wall + 25 * min);
      expect(s.snap.revision, 0);
      expect(TimerEngine.remainingMs(s.snap, s.mono), 25 * min);
      expect(TimerEngine.displaySeconds(25 * min), 1500);
    });

    test('display is ceil(remaining/1s), never negative; exact zero is 0', () {
      expect(TimerEngine.displaySeconds(0), 0);
      expect(TimerEngine.displaySeconds(-5), 0);
      expect(TimerEngine.displaySeconds(1), 1);
      expect(TimerEngine.displaySeconds(999), 1);
      expect(TimerEngine.displaySeconds(1000), 1);
      expect(TimerEngine.displaySeconds(1001), 2);
      expect(TimerEngine.displaySeconds(4999), 5);
      expect(TimerEngine.displaySeconds(5001), 6);
    });

    test('next wake is when the shown second changes', () {
      final s = Sim(cfg());
      expect(TimerEngine.msUntilNextDisplayChange(s.snap, s.mono), 1000);
      s.advance(300);
      expect(TimerEngine.msUntilNextDisplayChange(s.snap, s.mono), 700);
    });

    test('rejects an invalid config', () {
      expect(
        () => TimerEngine.start(
          sessionId: 's',
          config: const SessionConfig(
            preset: SessionPreset.custom,
            focusSeconds: 30,
            breakSeconds: 300,
            cycles: 1,
          ),
          now: const ClockSample(monotonicMs: 0, wallMs: 0),
          bootToken: null,
        ),
        throwsArgumentError,
      );
    });
  });

  group('T04 automatic phases (AC02)', () {
    test('2 x 25/5: F1 B1 F2 B2 then completed at exactly 60 min, no '
        'negative values', () {
      final s = Sim(cfg());
      final start = s.mono;
      final ordinalsAtChange = <int>[];
      var last = -1;
      while (s.snap.status == SessionStatus.running) {
        s.runLive(s.mono + 1000);
        if (s.snap.phaseOrdinal != last) {
          last = s.snap.phaseOrdinal;
          ordinalsAtChange.add(last);
        }
      }
      expect(ordinalsAtChange, [0, 1, 2, 3, 4]);
      expect(s.snap.status, SessionStatus.completed);
      expect(s.snap.phaseOrdinal, 4);
      // Completion instant is the chained final deadline.
      expect(s.snap.deadlineMonotonicMs! - start, 60 * min);
      expect(s.minRemainingSeen, 0);
      expect(s.snap.completedFocusBlocks, 2);
    });

    test('boundary at exactly zero transitions with no extra 00:00 second', () {
      final s = Sim(cfg());
      s.advance(25 * min - 1);
      s.step(ReconcileMode.live);
      expect(s.snap.phaseOrdinal, 0);
      expect(
        TimerEngine.displaySeconds(TimerEngine.remainingMs(s.snap, s.mono)),
        1,
      );
      s.advance(1);
      s.step(ReconcileMode.live);
      expect(s.snap.phaseOrdinal, 1);
      expect(TimerEngine.remainingMs(s.snap, s.mono), 5 * min);
      expect(s.snap.lastCueSecond, isNull, reason: 'marker reset per phase');
      expect(s.snap.revision, 1);
    });

    test('late callback: next deadline chains from the original deadline', () {
      final s = Sim(cfg());
      final firstDeadline = s.snap.deadlineMonotonicMs!;
      s.advance(25 * min + 1700); // timer fired 1.7 s late
      s.step(ReconcileMode.live);
      expect(s.snap.phaseOrdinal, 1);
      expect(s.snap.deadlineMonotonicMs, firstDeadline + 5 * min);
      expect(TimerEngine.remainingMs(s.snap, s.mono), 5 * min - 1700);
    });

    test('catch-up across many phases is bounded (20 cycles = 40 phases)', () {
      final s = Sim(cfg(focusMin: 1, breakMin: 1, cycles: 20));
      s.advance(10 * 60 * min); // far beyond the 40-minute plan
      final r = TimerEngine.reconcile(s.snap, s.now, mode: ReconcileMode.live);
      expect(r.transitions, 40);
      expect(r.snapshot.status, SessionStatus.completed);
      expect(r.snapshot.phaseOrdinal, 40);
      expect(r.snapshot.deadlineMonotonicMs, 5000 + 40 * min);
      expect(r.cue, isNull);
      expect(r.snapshot.revision, 1, reason: 'one durable step');
    });

    test(
      'jump into the middle of a later phase lands on original deadlines',
      () {
        final s = Sim(cfg());
        s.advance(25 * min + 5 * min + 10 * min); // into Focus 2
        s.step(ReconcileMode.live);
        expect(s.snap.phaseOrdinal, 2);
        expect(TimerEngine.remainingMs(s.snap, s.mono), 15 * min);
      },
    );

    test('reconcile is a no-op for paused and terminal snapshots', () {
      final s = Sim(cfg());
      final paused = TimerEngine.pause(s.snap, s.now);
      s.advance(10 * min);
      final r = TimerEngine.reconcile(paused, s.now, mode: ReconcileMode.live);
      expect(r.changed, isFalse);
      expect(identical(r.snapshot, paused), isTrue);
    });
  });

  group('T05 pause / resume', () {
    test('pause at 12.3 s keeps exactly 12300 ms; 10 min later resume keeps '
        'it', () {
      final s = Sim(cfg());
      s.advance(25 * min - 12300);
      s.step(ReconcileMode.live);
      final paused = TimerEngine.pause(s.snap, s.now);
      expect(paused.status, SessionStatus.paused);
      expect(paused.pausedRemainingMs, 12300);
      expect(paused.deadlineMonotonicMs, isNull);
      expect(paused.deadlineUtcMs, isNull);
      expect(paused.revision, s.snap.revision + 1);
      s.advance(10 * min);
      expect(TimerEngine.remainingMs(paused, s.mono), 12300);
      final resumed = TimerEngine.resume(paused, s.now, bootToken: 'b');
      expect(resumed.status, SessionStatus.running);
      expect(resumed.phaseOrdinal, 0);
      expect(resumed.deadlineMonotonicMs, s.mono + 12300);
      expect(resumed.pausedRemainingMs, isNull);
    });

    test('pause after the deadline is refused (reconcile first)', () {
      final s = Sim(cfg());
      s.advance(25 * min);
      expect(() => TimerEngine.pause(s.snap, s.now), throwsStateError);
      final r = TimerEngine.reconcile(
        s.snap,
        s.now,
        mode: ReconcileMode.silent,
      );
      expect(r.snapshot.phaseOrdinal, 1);
      expect(TimerEngine.pause(r.snapshot, s.now).pausedRemainingMs, 5 * min);
    });

    test('illegal commands throw without producing a snapshot', () {
      final s = Sim(cfg());
      final paused = TimerEngine.pause(s.snap, s.now);
      expect(() => TimerEngine.pause(paused, s.now), throwsStateError);
      expect(
        () => TimerEngine.resume(s.snap, s.now, bootToken: 'b'),
        throwsStateError,
      );
      final cancelled = TimerEngine.cancel(paused, s.now);
      expect(cancelled.status, SessionStatus.cancelled);
      expect(() => TimerEngine.cancel(cancelled, s.now), throwsStateError);
      expect(() => TimerEngine.pause(cancelled, s.now), throwsStateError);
    });
  });

  group('T07/T08 cue events (AC03, event level only)', () {
    test('every focus and break, including the final break, cues 5,4,3,2,1 '
        'once; never at 0', () {
      final s = Sim(cfg());
      s.runLive(s.mono + 61 * min);
      expect(s.snap.status, SessionStatus.completed);
      final byPhase = <int, List<int>>{};
      for (final c in s.cues) {
        byPhase.putIfAbsent(c.phaseOrdinal, () => []).add(c.secondsRemaining);
      }
      expect(byPhase, {
        0: [5, 4, 3, 2, 1],
        1: [5, 4, 3, 2, 1],
        2: [5, 4, 3, 2, 1],
        3: [5, 4, 3, 2, 1], // final break → completion
      });
      expect(s.cues.toSet().length, s.cues.length, reason: 'unique tokens');
    });

    test('cue 5 starts at 24:55 of the session (PRD §5 example)', () {
      final s = Sim(cfg());
      final start = s.mono;
      s.runLive(start + 25 * min - 5001); // shown 6
      expect(s.cues, isEmpty);
      s.runLive(start + 25 * min - 5000); // remaining exactly 5.000 s
      expect(s.cues.single, const CueToken('s1', 0, 5));
    });

    test('duplicate ticks within a second do not repeat a cue', () {
      final s = Sim(cfg());
      s.advance(25 * min - 4500);
      s.step(ReconcileMode.live);
      s.step(ReconcileMode.live);
      s.advance(10);
      s.step(ReconcileMode.live);
      expect(s.cues, [const CueToken('s1', 0, 5)]);
      expect(s.snap.lastCueSecond, 5);
    });

    test('cue marker changes do not bump the revision', () {
      final s = Sim(cfg());
      s.advance(25 * min - 4500);
      final r = TimerEngine.reconcile(s.snap, s.now, mode: ReconcileMode.live);
      expect(r.markerChanged, isTrue);
      expect(r.transitions, 0);
      expect(r.snapshot.revision, 0);
    });
  });

  group('T09 pause/resume inside the warning window', () {
    test('pause at 3 s, resume: no replay of 3, later seconds still cue', () {
      final s = Sim(cfg());
      s.runLive(s.mono + 25 * min - 2500); // shown 3, cues 5,4,3 emitted
      expect(s.cues.map((c) => c.secondsRemaining), [5, 4, 3]);
      final paused = TimerEngine.pause(s.snap, s.now);
      expect(paused.lastCueSecond, 3);
      s.advance(5 * min);
      s.snap = TimerEngine.resume(paused, s.now, bootToken: 'b');
      s.step(ReconcileMode.live); // duplicate tick at resume
      expect(s.cues.map((c) => c.secondsRemaining), [5, 4, 3]);
      s.runLive(s.mono + 3000);
      expect(
        s.cues.where((c) => c.phaseOrdinal == 0).map((c) => c.secondsRemaining),
        [5, 4, 3, 2, 1],
      );
    });

    test('resume at a second whose cue never played does not cue it', () {
      final s = Sim(cfg());
      s.runLive(s.mono + 25 * min - 3100); // shown 4, cues 5,4
      s.advance(150); // shown 3 begins, no tick delivered yet
      final r = TimerEngine.reconcile(
        s.snap,
        s.now,
        mode: ReconcileMode.silent,
      );
      final paused = TimerEngine.pause(r.snapshot, s.now);
      expect(paused.lastCueSecond, 4, reason: 'silent mode leaves marker');
      final resumed = TimerEngine.resume(paused, s.now, bootToken: 'b');
      expect(resumed.lastCueSecond, 3, reason: 'current second consumed');
      s.snap = resumed;
      s.step(ReconcileMode.live);
      expect(s.cues.map((c) => c.secondsRemaining), [5, 4]);
    });
  });

  group('T10 scheduler jumps', () {
    test('6 → 2 emits only 2', () {
      final s = Sim(cfg());
      s.advance(25 * min - 5500);
      s.step(ReconcileMode.live);
      expect(s.seen.last.$2, 6);
      s.advance(4000); // shown 2
      s.step(ReconcileMode.live);
      expect(s.cues, [const CueToken('s1', 0, 2)]);
      s.runLive(s.mono + 2000);
      expect(s.cues.map((c) => c.secondsRemaining), [2, 1]);
    });

    test('a step that crosses a boundary never cues the new phase', () {
      final s = Sim(cfg());
      // Jump over F1 and B1 to 3 s before the end of F2.
      s.advance(25 * min + 5 * min + 25 * min - 2500);
      s.step(ReconcileMode.live);
      expect(s.snap.phaseOrdinal, 2);
      expect(s.cues, isEmpty);
      expect(s.snap.lastCueSecond, 3, reason: 'current second consumed');
      s.runLive(s.mono + 1000);
      expect(s.cues, [const CueToken('s1', 2, 2)]);
    });

    test('catch-up mode marks but never emits', () {
      final s = Sim(cfg());
      s.advance(25 * min - 3500);
      final r = TimerEngine.reconcile(
        s.snap,
        s.now,
        mode: ReconcileMode.catchUp,
      );
      expect(r.cue, isNull);
      expect(r.snapshot.lastCueSecond, 4);
      expect(r.changed, isTrue);
    });

    test('late timers still produce each cue at most once', () {
      final s = Sim(cfg());
      s.advance(25 * min - 6000);
      s.runLive(s.mono + 7000, lateMs: 400);
      final shown = s.cues.map((c) => c.secondsRemaining).toList();
      expect(shown.toSet().length, shown.length);
      expect(shown.every((v) => v >= 1 && v <= 5), isTrue);
    });
  });

  group('T12 wall clock changes while alive', () {
    test('changing only the wall clock does not move the timer', () {
      final s = Sim(cfg());
      s.advance(10 * min);
      s.wall += 60 * min; // user sets the clock forward 1 h
      s.step(ReconcileMode.live);
      expect(s.snap.phaseOrdinal, 0);
      expect(TimerEngine.remainingMs(s.snap, s.mono), 15 * min);
      s.wall -= 120 * min; // and back 2 h
      s.step(ReconcileMode.live);
      expect(TimerEngine.remainingMs(s.snap, s.mono), 15 * min);
    });
  });

  group('cancel', () {
    test('cancel keeps the phase and clears deadlines', () {
      final s = Sim(cfg());
      s.advance(26 * min);
      s.step(ReconcileMode.live);
      final c = TimerEngine.cancel(s.snap, s.now);
      expect(c.status, SessionStatus.cancelled);
      expect(c.phaseOrdinal, 1);
      expect(c.deadlineMonotonicMs, isNull);
      expect(c.completedFocusBlocks, 1);
      expect(c.validate(), isEmpty);
    });
  });

  group('snapshot invariants', () {
    test('valid states pass, broken ones are reported', () {
      final s = Sim(cfg());
      expect(s.snap.validate(), isEmpty);
      expect(TimerEngine.pause(s.snap, s.now).validate(), isEmpty);
      expect(
        s.snap.copyWith(phaseOrdinal: 4).validate(),
        contains('phaseOrdinal out of range'),
      );
      expect(
        s.snap.copyWith(deadlineUtcMs: () => null).validate(),
        contains('running without deadline'),
      );
      expect(
        s.snap
            .copyWith(
              status: SessionStatus.paused,
              deadlineUtcMs: () => null,
              deadlineMonotonicMs: () => null,
              pausedRemainingMs: () => 26 * min,
            )
            .validate(),
        contains('paused remainder invalid'),
      );
      expect(
        s.snap.copyWith(status: SessionStatus.completed).validate(),
        contains('completed ordinal must equal phaseCount'),
      );
      expect(
        s.snap.copyWith(lastCueSecond: () => 6).validate(),
        contains('lastCueSecond out of range'),
      );
    });

    test('PhaseInfo maps ordinals to kind, cycle and final break', () {
      final c = cfg(cycles: 3);
      final infos = [for (var i = 0; i < 6; i++) PhaseInfo.of(c, i)];
      expect(infos.map((p) => p.kind), [
        PhaseKind.focus,
        PhaseKind.breakPhase,
        PhaseKind.focus,
        PhaseKind.breakPhase,
        PhaseKind.focus,
        PhaseKind.breakPhase,
      ]);
      expect(infos.map((p) => p.cycleNumber), [1, 1, 2, 2, 3, 3]);
      expect(infos.map((p) => p.isFinal), [
        false,
        false,
        false,
        false,
        false,
        true,
      ]);
      expect(() => PhaseInfo.of(c, 6), throwsRangeError);
    });
  });
}
