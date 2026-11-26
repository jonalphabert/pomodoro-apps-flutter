/// Cold-start recovery classification and completion summary. Pure Dart.
library;

import '../../../core/clock/clock.dart';
import 'session_snapshot.dart';
import 'timer_engine.dart';

/// How the remaining time of a recovered session was established.
enum RecoveryTimeBasis {
  /// Same boot (verified boot token) and a plausible monotonic deadline:
  /// elapsed time is exact.
  monotonic,

  /// Device restarted, boot unknown or monotonic deadline implausible:
  /// remaining time estimated from the device clock (wall clock). Disclosed.
  wallClockEstimate,

  /// Paused: the frozen remainder needs no clock.
  frozen,
}

enum RecoveryKind {
  /// Running or paused: ask the user to Resume or End (no effects before).
  resumable,

  /// Finished (possibly while the app was closed): show completion once.
  completed,

  /// Cancelled before the record was cleared: clean up, return to setup.
  cancelled,

  /// Unreadable, unsupported or implausible: only a safe End is offered.
  invalid,
}

class RecoveryAssessment {
  const RecoveryAssessment._({
    required this.kind,
    this.snapshot,
    this.basis,
    this.sessionId,
  }) : diagnostic = null;

  const RecoveryAssessment.invalid({
    required String this.diagnostic,
    this.sessionId,
  }) : kind = RecoveryKind.invalid,
       snapshot = null,
       basis = null;

  final RecoveryKind kind;

  /// Rebased onto this process's clock (running) and reconciled in
  /// catch-up mode; not yet persisted.
  final SessionSnapshot? snapshot;
  final RecoveryTimeBasis? basis;

  /// Technical reason, for logs and an optional "details" line. Never
  /// contains paths or media metadata.
  final String? diagnostic;
  final String? sessionId;
}

abstract final class SessionRecovery {
  /// Wall clock moved backwards by more than this since the last write:
  /// treated as an implausible clock change (no remaining time is invented).
  static const backwardsToleranceMs = 60 * 1000;

  /// Monotonic plausibility tolerance (bridge latency, rounding).
  static const monotonicToleranceMs = 2000;

  static RecoveryAssessment assess(
    SessionSnapshot stored, {
    required ClockSample now,
    required String? currentBootToken,
  }) {
    final problems = stored.validate();
    if (problems.isNotEmpty) {
      return RecoveryAssessment.invalid(
        diagnostic: problems.join('; '),
        sessionId: stored.sessionId,
      );
    }
    switch (stored.status) {
      case SessionStatus.completed:
        return RecoveryAssessment._(
          kind: RecoveryKind.completed,
          snapshot: stored,
          sessionId: stored.sessionId,
        );
      case SessionStatus.cancelled:
        return RecoveryAssessment._(
          kind: RecoveryKind.cancelled,
          snapshot: stored,
          sessionId: stored.sessionId,
        );
      case SessionStatus.paused:
        return RecoveryAssessment._(
          kind: RecoveryKind.resumable,
          snapshot: stored,
          basis: RecoveryTimeBasis.frozen,
          sessionId: stored.sessionId,
        );
      case SessionStatus.running:
        break;
    }

    final SessionSnapshot rebased;
    final RecoveryTimeBasis basis;
    if (_monotonicTrusted(stored, now, currentBootToken)) {
      rebased = stored;
      basis = RecoveryTimeBasis.monotonic;
    } else {
      if (now.wallMs < stored.updatedAtUtcMs - backwardsToleranceMs) {
        return RecoveryAssessment.invalid(
          diagnostic: 'device clock is earlier than the last saved state',
          sessionId: stored.sessionId,
        );
      }
      rebased = TimerEngine.rebaseFromWallClock(stored, now);
      basis = RecoveryTimeBasis.wallClockEstimate;
    }
    final projected = TimerEngine.reconcile(
      rebased,
      now,
      mode: ReconcileMode.catchUp,
    ).snapshot;
    return RecoveryAssessment._(
      kind: projected.status == SessionStatus.completed
          ? RecoveryKind.completed
          : RecoveryKind.resumable,
      snapshot: projected,
      basis: basis,
      sessionId: stored.sessionId,
    );
  }

  /// Same boot is never inferred from uptime alone: it needs an equal,
  /// non-null boot token, and the current phase must not appear to start in
  /// the future or last longer than planned.
  static bool _monotonicTrusted(
    SessionSnapshot s,
    ClockSample now,
    String? currentBootToken,
  ) {
    final deadline = s.deadlineMonotonicMs;
    if (deadline == null || s.bootToken == null) return false;
    if (s.bootToken != currentBootToken) return false;
    final phaseStart = deadline - s.config.phaseDurationMs(s.phaseOrdinal);
    return phaseStart <= now.monotonicMs + monotonicToleranceMs;
  }
}

enum ElapsedQuality { exact, approximate, unavailable }

/// Completion screen data (PRD §4). "Actual" is wall elapsed from Start to
/// completion and includes pauses; planned excludes them.
class CompletionSummary {
  const CompletionSummary({
    required this.completedFocusBlocks,
    required this.cycles,
    required this.plannedMs,
    required this.plannedFocusMs,
    required this.actualMs,
    required this.actualQuality,
  });

  final int completedFocusBlocks;
  final int cycles;
  final int plannedMs;
  final int plannedFocusMs;

  /// `null` when [actualQuality] is unavailable.
  final int? actualMs;
  final ElapsedQuality actualQuality;

  /// [startMonotonicMs] is known only when the session was started in this
  /// process; then actual time is measured monotonically (exact). Otherwise
  /// the stored wall-clock instants give an approximation, or nothing when
  /// they are implausible (shorter than planned means the clock changed).
  static CompletionSummary of(
    SessionSnapshot completed, {
    int? startMonotonicMs,
  }) {
    final c = completed.config;
    int? actual;
    var quality = ElapsedQuality.unavailable;
    final monoEnd = completed.deadlineMonotonicMs;
    if (startMonotonicMs != null && monoEnd != null) {
      actual = monoEnd - startMonotonicMs;
      quality = ElapsedQuality.exact;
    } else if (completed.deadlineUtcMs != null) {
      actual = completed.deadlineUtcMs! - completed.startedAtUtcMs;
      quality = ElapsedQuality.approximate;
    }
    if (actual != null && actual < c.totalMs - 1000) {
      actual = null;
      quality = ElapsedQuality.unavailable;
    }
    return CompletionSummary(
      completedFocusBlocks: completed.completedFocusBlocks,
      cycles: c.cycles,
      plannedMs: c.totalMs,
      plannedFocusMs: c.totalFocusMs,
      actualMs: actual,
      actualQuality: quality,
    );
  }
}
