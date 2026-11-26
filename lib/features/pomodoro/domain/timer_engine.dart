/// Pure deadline-based Pomodoro engine (Architecture.md §3,
/// docs/POMODORO_ENGINE.md). No I/O, no timers, no Flutter: every function
/// maps (snapshot, clock sample) to a new snapshot plus intended events.
library;

import '../../../core/clock/clock.dart';
import 'session_config.dart';
import 'session_snapshot.dart';

/// Deduplication identity of one cue (Architecture.md §3).
class CueToken {
  const CueToken(this.sessionId, this.phaseOrdinal, this.secondsRemaining);

  final String sessionId;
  final int phaseOrdinal;

  /// 5..1, never 0.
  final int secondsRemaining;

  @override
  bool operator ==(Object other) =>
      other is CueToken &&
      other.sessionId == sessionId &&
      other.phaseOrdinal == phaseOrdinal &&
      other.secondsRemaining == secondsRemaining;

  @override
  int get hashCode => Object.hash(sessionId, phaseOrdinal, secondsRemaining);

  @override
  String toString() => 'CueToken($phaseOrdinal, ${secondsRemaining}s)';
}

/// A durable, eligible cue handed to the effect sink after its marker was
/// committed. [revision] lets a consumer drop it if the session moved on
/// (pause, stop, transition) before it could act; it is not part of the
/// deduplication identity.
class CueEvent {
  const CueEvent({
    required this.token,
    required this.revision,
    required this.phaseKind,
    required this.isFinalPhase,
    required this.audible,
  });

  final CueToken token;
  final int revision;
  final PhaseKind phaseKind;
  final bool isFinalPhase;

  /// `false` when the user disabled cues: the visual warning stays, the
  /// future audio layer must still pause music in the warning window.
  final bool audible;
}

/// How a reconciliation may treat the warning window.
enum ReconcileMode {
  /// Continuous foreground observation (scheduler tick): a newly entered
  /// warning second is emitted, unless phases were crossed in this step.
  live,

  /// After a gap that was not observed (lifecycle resume, recovery): phases
  /// are advanced, the current warning second is marked handled but never
  /// emitted, so nothing historical or "because the screen opened" plays.
  catchUp,

  /// Inside a command (pause/stop): advances phases only; the marker is left
  /// untouched.
  silent,
}

class ReconcileResult {
  const ReconcileResult({
    required this.snapshot,
    required this.transitions,
    required this.cue,
    required this.markerChanged,
  });

  final SessionSnapshot snapshot;

  /// Phase boundaries crossed in this step (bounded by the phase count).
  final int transitions;

  /// Eligible cue; its marker is already applied to [snapshot].
  final CueToken? cue;
  final bool markerChanged;

  /// Whether [snapshot] differs durably from the input.
  bool get changed => transitions > 0 || markerChanged;
}

abstract final class TimerEngine {
  /// Warning window: `0 < remaining <= 5 s` (a state inside the phase).
  static const warningSeconds = 5;

  /// `ceil(remainingMs / 1000)`, never negative; 0 only at/after a deadline.
  static int displaySeconds(int remainingMs) =>
      remainingMs <= 0 ? 0 : (remainingMs + 999) ~/ 1000;

  static bool isWarningSecond(int seconds) =>
      seconds >= 1 && seconds <= warningSeconds;

  /// Remaining time of the current phase at [monotonicNowMs].
  static int remainingMs(SessionSnapshot s, int monotonicNowMs) =>
      switch (s.status) {
        SessionStatus.running => _clampNonNegative(
          _monoDeadline(s) - monotonicNowMs,
        ),
        SessionStatus.paused => s.pausedRemainingMs ?? 0,
        _ => 0,
      };

  /// Milliseconds until the displayed second changes (or the deadline), so a
  /// scheduler wakes once per visible second instead of per frame.
  static int msUntilNextDisplayChange(SessionSnapshot s, int monotonicNowMs) {
    final rem = remainingMs(s, monotonicNowMs);
    if (s.status != SessionStatus.running || rem <= 0) return 0;
    final shown = displaySeconds(rem);
    return rem - (shown - 1) * 1000;
  }

  /// Start → running Focus 1 immediately (no initial countdown).
  static SessionSnapshot start({
    required String sessionId,
    required SessionConfig config,
    required ClockSample now,
    required String? bootToken,
  }) {
    final problems = config.validate();
    if (problems.isNotEmpty) throw ArgumentError(problems.join('; '));
    final d = config.phaseDurationMs(0);
    return SessionSnapshot(
      sessionId: sessionId,
      status: SessionStatus.running,
      config: config,
      phaseOrdinal: 0,
      deadlineMonotonicMs: now.monotonicMs + d,
      deadlineUtcMs: now.wallMs + d,
      bootToken: bootToken,
      revision: 0,
      startedAtUtcMs: now.wallMs,
      updatedAtUtcMs: now.wallMs,
    );
  }

  /// Advances across every elapsed boundary, chaining each next deadline
  /// from the previous *deadline* (never from callback time), then evaluates
  /// cue eligibility for the current second. Boundaries are reached exactly
  /// at zero; the loop runs at most `phaseCount` times.
  static ReconcileResult reconcile(
    SessionSnapshot s,
    ClockSample now, {
    required ReconcileMode mode,
  }) {
    if (s.status != SessionStatus.running) {
      return ReconcileResult(
        snapshot: s,
        transitions: 0,
        cue: null,
        markerChanged: false,
      );
    }
    final n = s.config.phaseCount;
    var ordinal = s.phaseOrdinal;
    var mono = _monoDeadline(s);
    var utc = s.deadlineUtcMs!;
    var status = SessionStatus.running;
    var transitions = 0;
    while (now.monotonicMs >= mono && transitions < n) {
      ordinal++;
      transitions++;
      if (ordinal >= n) {
        // Completed: keep the final deadline as the completion instant.
        status = SessionStatus.completed;
        ordinal = n;
        break;
      }
      final d = s.config.phaseDurationMs(ordinal);
      mono += d;
      utc += d;
    }

    var next = transitions == 0
        ? s
        : s.copyWith(
            status: status,
            phaseOrdinal: ordinal,
            deadlineMonotonicMs: () => mono,
            deadlineUtcMs: () => utc,
            lastCueSecond: () => null,
            revision: s.revision + 1,
            updatedAtUtcMs: now.wallMs,
          );

    CueToken? cue;
    var markerChanged = false;
    if (status == SessionStatus.running && mode != ReconcileMode.silent) {
      final shown = displaySeconds(mono - now.monotonicMs);
      final handled = next.lastCueSecond;
      if (isWarningSecond(shown) && (handled == null || shown < handled)) {
        if (mode == ReconcileMode.live && transitions == 0) {
          cue = CueToken(s.sessionId, ordinal, shown);
        }
        markerChanged = true;
        next = next.copyWith(
          lastCueSecond: () => shown,
          updatedAtUtcMs: now.wallMs,
        );
      }
    }
    return ReconcileResult(
      snapshot: next,
      transitions: transitions,
      cue: cue,
      markerChanged: markerChanged,
    );
  }

  /// Freezes the exact remainder of the current phase. The caller must have
  /// reconciled at [now] first (a phase that already ended cannot be
  /// paused retroactively).
  static SessionSnapshot pause(SessionSnapshot s, ClockSample now) {
    _require(s.status == SessionStatus.running, 'pause needs running');
    final rem = _monoDeadline(s) - now.monotonicMs;
    _require(rem > 0, 'pause after deadline; reconcile first');
    return s.copyWith(
      status: SessionStatus.paused,
      deadlineMonotonicMs: () => null,
      deadlineUtcMs: () => null,
      pausedRemainingMs: () => rem,
      revision: s.revision + 1,
      updatedAtUtcMs: now.wallMs,
    );
  }

  /// New deadline = now + frozen remainder, same phase. The current
  /// warning second counts as handled: a resume never replays it, only later
  /// seconds can cue.
  static SessionSnapshot resume(
    SessionSnapshot s,
    ClockSample now, {
    required String? bootToken,
  }) {
    _require(s.status == SessionStatus.paused, 'resume needs paused');
    final rem = s.pausedRemainingMs!;
    final shown = displaySeconds(rem);
    final handled = s.lastCueSecond;
    return s.copyWith(
      status: SessionStatus.running,
      deadlineMonotonicMs: () => now.monotonicMs + rem,
      deadlineUtcMs: () => now.wallMs + rem,
      pausedRemainingMs: () => null,
      bootToken: () => bootToken,
      lastCueSecond: () =>
          isWarningSecond(shown) && (handled == null || shown < handled)
          ? shown
          : handled,
      revision: s.revision + 1,
      updatedAtUtcMs: now.wallMs,
    );
  }

  /// Running/paused → cancelled. The caller must have reconciled first, so
  /// a completed session cannot be cancelled retroactively.
  static SessionSnapshot cancel(SessionSnapshot s, ClockSample now) {
    _require(s.isLive, 'cancel needs running or paused');
    return s.copyWith(
      status: SessionStatus.cancelled,
      deadlineMonotonicMs: () => null,
      deadlineUtcMs: () => null,
      pausedRemainingMs: () => null,
      revision: s.revision + 1,
      updatedAtUtcMs: now.wallMs,
    );
  }

  /// Re-bases a recovered running snapshot onto this process's monotonic
  /// clock using the stored wall-clock deadline (cold-start fallback when the
  /// stored monotonic deadline cannot be trusted). The result is an estimate
  /// and must be disclosed as such.
  static SessionSnapshot rebaseFromWallClock(
    SessionSnapshot s,
    ClockSample now,
  ) {
    _require(s.status == SessionStatus.running, 'rebase needs running');
    return s.copyWith(
      deadlineMonotonicMs: () =>
          now.monotonicMs + (s.deadlineUtcMs! - now.wallMs),
    );
  }

  static int _monoDeadline(SessionSnapshot s) {
    final d = s.deadlineMonotonicMs;
    if (d == null) {
      throw StateError('running snapshot has no monotonic deadline');
    }
    return d;
  }

  static int _clampNonNegative(int v) => v < 0 ? 0 : v;

  static void _require(bool ok, String message) {
    if (!ok) throw StateError(message);
  }
}
