// Feasibility POC — NOT production code.
// Pure Dart deadline-based phase timer (no Flutter imports) used to validate
// Architecture.md §3: monotonic deadlines, derived remaining time, phase
// reconciliation on late callbacks, at-most-once cue tokens, exact pause.

enum PhaseKind { focus, breakPhase }

class PhaseSpec {
  const PhaseSpec(this.kind, this.duration);
  final PhaseKind kind;
  final Duration duration;
}

/// Builds focus/break pairs; the final break is included (PRD §3).
List<PhaseSpec> buildPlan({
  required Duration focus,
  required Duration breakDuration,
  required int cycles,
}) {
  assert(cycles >= 1);
  return [
    for (var i = 0; i < cycles; i++) ...[
      PhaseSpec(PhaseKind.focus, focus),
      PhaseSpec(PhaseKind.breakPhase, breakDuration),
    ],
  ];
}

enum TimerStatus { idle, running, paused, completed }

class CueToken {
  const CueToken(this.phaseIndex, this.secondsRemaining);
  final int phaseIndex;
  final int secondsRemaining;
  @override
  String toString() => 'cue(p$phaseIndex,${secondsRemaining}s)';
  @override
  bool operator ==(Object other) =>
      other is CueToken &&
      other.phaseIndex == phaseIndex &&
      other.secondsRemaining == secondsRemaining;
  @override
  int get hashCode => Object.hash(phaseIndex, secondsRemaining);
}

/// Result of sampling the timer at a monotonic instant.
class TimerSample {
  const TimerSample({
    required this.status,
    required this.phaseIndex,
    required this.remainingSeconds,
    required this.cue,
    required this.phaseChanged,
  });
  final TimerStatus status;
  final int phaseIndex;

  /// Displayed seconds, `ceil(remaining)`; never negative.
  final int remainingSeconds;

  /// Cue to emit now (at most one per sample, never a historical one).
  final CueToken? cue;
  final bool phaseChanged;

  bool get inWarning =>
      status == TimerStatus.running &&
      remainingSeconds >= 1 &&
      remainingSeconds <= DeadlineTimer.warningSeconds;
}

/// All instants are monotonic `Duration`s since an arbitrary origin
/// (e.g. Android `SystemClock.elapsedRealtime()`), never wall-clock time.
class DeadlineTimer {
  DeadlineTimer(this.plan) : assert(plan.isNotEmpty);

  static const warningSeconds = 5;

  final List<PhaseSpec> plan;
  TimerStatus _status = TimerStatus.idle;
  int _phaseIndex = 0;
  Duration? _deadline; // running only
  Duration? _pausedRemaining; // paused only
  int? _lastCueSecond; // reset on new phase only

  TimerStatus get status => _status;
  int get phaseIndex => _phaseIndex;
  int? get lastCueSecond => _lastCueSecond;

  /// Current monotonic deadline while running (for lateness instrumentation).
  Duration? get deadline => _deadline;

  /// Idempotent: a second Start while not idle is ignored (returns false).
  bool start(Duration now) {
    if (_status != TimerStatus.idle) return false;
    _status = TimerStatus.running;
    _phaseIndex = 0;
    _deadline = now + plan[0].duration;
    _lastCueSecond = null;
    return true;
  }

  void pause(Duration now) {
    if (_status != TimerStatus.running) return;
    _reconcile(now);
    if (_status != TimerStatus.running) return;
    final left = _deadline! - now;
    _pausedRemaining = left.isNegative ? Duration.zero : left;
    _deadline = null;
    _status = TimerStatus.paused;
  }

  void resume(Duration now) {
    if (_status != TimerStatus.paused) return;
    _deadline = now + _pausedRemaining!;
    _pausedRemaining = null;
    _status = TimerStatus.running;
  }

  /// Advances across every phase whose deadline has passed, chaining from the
  /// ORIGINAL deadline (no drift), bounded by the plan length. Clears the cue
  /// marker on each new phase so no historical cue is replayed.
  bool _reconcile(Duration now) {
    var changed = false;
    while (_status == TimerStatus.running && now >= _deadline!) {
      if (_phaseIndex >= plan.length - 1) {
        _status = TimerStatus.completed;
        _deadline = null;
        changed = true;
        break;
      }
      _phaseIndex++;
      _deadline = _deadline! + plan[_phaseIndex].duration;
      _lastCueSecond = null;
      changed = true;
    }
    return changed;
  }

  TimerSample sample(Duration now) {
    final changed = _reconcile(now);
    int remaining;
    switch (_status) {
      case TimerStatus.idle:
        remaining = (plan[0].duration.inMilliseconds / 1000).ceil();
      case TimerStatus.completed:
        remaining = 0;
      case TimerStatus.paused:
        remaining = (_pausedRemaining!.inMilliseconds / 1000).ceil();
      case TimerStatus.running:
        final ms = (_deadline! - now).inMilliseconds;
        remaining = ms <= 0 ? 0 : (ms / 1000).ceil();
    }
    CueToken? cue;
    if (_status == TimerStatus.running &&
        remaining >= 1 &&
        remaining <= warningSeconds &&
        (_lastCueSecond == null || remaining < _lastCueSecond!)) {
      // Record before emitting: at-most-once semantics (Database_local §5).
      _lastCueSecond = remaining;
      cue = CueToken(_phaseIndex, remaining);
    }
    return TimerSample(
      status: _status,
      phaseIndex: _phaseIndex,
      remainingSeconds: remaining,
      cue: cue,
      phaseChanged: changed,
    );
  }
}
