import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/clock/clock.dart';
import 'package:focusflow/features/pomodoro/domain/pomodoro_config.dart';
import 'package:focusflow/features/pomodoro/domain/session_config.dart';
import 'package:focusflow/features/pomodoro/domain/session_recovery.dart';
import 'package:focusflow/features/pomodoro/domain/session_snapshot.dart';
import 'package:focusflow/features/pomodoro/domain/timer_engine.dart';

const min = 60 * 1000;
const wall0 = 1767225600000;
const config = SessionConfig(
  preset: SessionPreset.classic,
  focusSeconds: 1500,
  breakSeconds: 300,
  cycles: 2,
);

SessionSnapshot started({int mono = 10000, String? boot = 'boot-1'}) =>
    TimerEngine.start(
      sessionId: 's1',
      config: config,
      now: ClockSample(monotonicMs: mono, wallMs: wall0),
      bootToken: boot,
    );

void main() {
  group('T13 cold recovery classification', () {
    test('same boot: monotonic projection, exact', () {
      final s = started();
      final a = SessionRecovery.assess(
        s,
        now: const ClockSample(
          monotonicMs: 10000 + 7 * min,
          wallMs: wall0 + 99 * min,
        ),
        currentBootToken: 'boot-1',
      );
      expect(a.kind, RecoveryKind.resumable);
      expect(a.basis, RecoveryTimeBasis.monotonic);
      expect(
        TimerEngine.remainingMs(a.snapshot!, 10000 + 7 * min),
        18 * min,
        reason: 'wall clock jump ignored',
      );
    });

    test('boot mismatch: wall-clock estimate, disclosed', () {
      final s = started();
      final a = SessionRecovery.assess(
        s,
        now: const ClockSample(monotonicMs: 300, wallMs: wall0 + 26 * min),
        currentBootToken: 'boot-2',
      );
      expect(a.basis, RecoveryTimeBasis.wallClockEstimate);
      expect(a.kind, RecoveryKind.resumable);
      expect(a.snapshot!.phaseOrdinal, 1);
      expect(TimerEngine.remainingMs(a.snapshot!, 300), 4 * min);
    });

    test(
      'unknown boot never assumed equal, even if uptime looks plausible',
      () {
        final s = started(boot: null);
        final a = SessionRecovery.assess(
          s,
          now: const ClockSample(monotonicMs: 10000 + min, wallMs: wall0 + min),
          currentBootToken: null,
        );
        expect(a.basis, RecoveryTimeBasis.wallClockEstimate);
      },
    );

    test('same token but phase would start in the future → not trusted', () {
      final s = started(mono: 50 * min);
      final a = SessionRecovery.assess(
        s,
        now: const ClockSample(monotonicMs: 1000, wallMs: wall0 + min),
        currentBootToken: 'boot-1',
      );
      expect(a.basis, RecoveryTimeBasis.wallClockEstimate);
    });

    test('wall clock moved back past the last write → invalid, nothing '
        'invented', () {
      final s = started();
      final a = SessionRecovery.assess(
        s,
        now: const ClockSample(monotonicMs: 5, wallMs: wall0 - 2 * min),
        currentBootToken: 'boot-2',
      );
      expect(a.kind, RecoveryKind.invalid);
      expect(a.snapshot, isNull);
      expect(a.diagnostic, contains('clock'));
    });

    test('paused keeps the exact frozen remainder regardless of clocks', () {
      final p = TimerEngine.pause(
        started(),
        const ClockSample(monotonicMs: 10000 + 12 * min + 700, wallMs: wall0),
      );
      final a = SessionRecovery.assess(
        p,
        now: const ClockSample(monotonicMs: 1, wallMs: wall0 + 999 * min),
        currentBootToken: 'other',
      );
      expect(a.kind, RecoveryKind.resumable);
      expect(a.basis, RecoveryTimeBasis.frozen);
      expect(a.snapshot!.pausedRemainingMs, 13 * min - 700);
    });

    test('T30 final break finished while suspended → completed, no cue', () {
      final s = started();
      final a = SessionRecovery.assess(
        s,
        now: const ClockSample(
          monotonicMs: 10000 + 3 * 60 * min,
          wallMs: wall0,
        ),
        currentBootToken: 'boot-1',
      );
      expect(a.kind, RecoveryKind.completed);
      expect(a.snapshot!.status, SessionStatus.completed);
      expect(a.snapshot!.lastCueSecond, isNull);
    });

    test('recovery inside a warning window marks the second, never cues', () {
      final s = started();
      final r = SessionRecovery.assess(
        s,
        now: const ClockSample(
          monotonicMs: 10000 + 25 * min - 2500,
          wallMs: wall0,
        ),
        currentBootToken: 'boot-1',
      );
      expect(r.snapshot!.lastCueSecond, 3);
      // A subsequent live tick in the same second emits nothing.
      final live = TimerEngine.reconcile(
        r.snapshot!,
        const ClockSample(monotonicMs: 10000 + 25 * min - 2200, wallMs: wall0),
        mode: ReconcileMode.live,
      );
      expect(live.cue, isNull);
    });

    test('completed / cancelled / broken snapshots', () {
      const now = ClockSample(monotonicMs: 1, wallMs: wall0);
      final done = started().copyWith(
        status: SessionStatus.completed,
        phaseOrdinal: 4,
      );
      expect(
        SessionRecovery.assess(done, now: now, currentBootToken: null).kind,
        RecoveryKind.completed,
      );
      final cancelled = TimerEngine.cancel(started(), now);
      expect(
        SessionRecovery.assess(
          cancelled,
          now: now,
          currentBootToken: null,
        ).kind,
        RecoveryKind.cancelled,
      );
      final broken = started().copyWith(phaseOrdinal: 9);
      final a = SessionRecovery.assess(
        broken,
        now: now,
        currentBootToken: null,
      );
      expect(a.kind, RecoveryKind.invalid);
      expect(a.sessionId, 's1');
    });
  });

  group('CompletionSummary', () {
    SessionSnapshot completeAt(int extraPauseMs) {
      final s = started();
      final end = 10000 + 60 * min + extraPauseMs;
      return s.copyWith(
        status: SessionStatus.completed,
        phaseOrdinal: 4,
        deadlineMonotonicMs: () => end,
        deadlineUtcMs: () => wall0 + 60 * min + extraPauseMs,
      );
    }

    test('started in this process: exact actual incl. pauses', () {
      final sum = CompletionSummary.of(
        completeAt(90000),
        startMonotonicMs: 10000,
      );
      expect(sum.completedFocusBlocks, 2);
      expect(sum.cycles, 2);
      expect(sum.plannedMs, 60 * min);
      expect(sum.plannedFocusMs, 50 * min);
      expect(sum.actualMs, 60 * min + 90000);
      expect(sum.actualQuality, ElapsedQuality.exact);
    });

    test('recovered: approximate from wall clock', () {
      final sum = CompletionSummary.of(completeAt(0));
      expect(sum.actualQuality, ElapsedQuality.approximate);
      expect(sum.actualMs, 60 * min);
    });

    test('implausible (shorter than planned) → unavailable', () {
      final s = completeAt(0).copyWith(deadlineUtcMs: () => wall0 + 10 * min);
      final sum = CompletionSummary.of(s);
      expect(sum.actualQuality, ElapsedQuality.unavailable);
      expect(sum.actualMs, isNull);
    });
  });
}
