import 'package:focusflow/core/clock/clock.dart';

/// Deterministic clock: time moves only when a test says so. Monotonic and
/// wall time can be moved independently (wall clock changes, T12).
class FakeSessionClock implements SessionClock {
  FakeSessionClock({
    this.monotonicMs = 1000000,
    this.wallMs = 1767225600000, // 2026-01-01T00:00:00Z
    this.bootToken = 'boot-1',
  });

  int monotonicMs;
  int wallMs;
  int resyncCount = 0;

  @override
  String? bootToken;

  @override
  MonotonicSource get source => MonotonicSource.fake;

  @override
  ClockSample now() => ClockSample(monotonicMs: monotonicMs, wallMs: wallMs);

  /// Real time passing: both bases advance.
  void elapse(int ms) {
    monotonicMs += ms;
    wallMs += ms;
  }

  @override
  Future<void> resync() async => resyncCount++;
}

class _Pending implements ScheduledTick {
  _Pending(this.dueMs, this.callback, this.owner);
  final int dueMs;
  final void Function() callback;
  final FakeScheduler owner;
  bool cancelled = false;

  @override
  void cancel() {
    if (cancelled) return;
    cancelled = true;
    owner._pending.remove(this);
    owner.cancelledCallbacks.add(callback);
  }
}

/// Scheduler driven by [FakeSessionClock]. [advance] moves time to each due
/// callback in order, fires it and lets async work settle before going on,
/// so a test of a 2-hour session runs in milliseconds.
class FakeScheduler implements TickScheduler {
  FakeScheduler(this.clock, {this.settle = flushAsync});

  final FakeSessionClock clock;

  /// How async work is allowed to finish between callbacks. Plain tests use
  /// [flushAsync]; widget tests (fake-async zone) pass [flushMicrotasks].
  final Future<void> Function() settle;
  final List<_Pending> _pending = [];
  int scheduledCount = 0;

  /// Callbacks that were cancelled; tests invoke them to model a platform
  /// timer that fires anyway (stale callback).
  final List<void Function()> cancelledCallbacks = [];

  /// Callbacks currently waiting (a leak shows up here).
  int get pendingCount => _pending.length;

  int? get nextDueMs => _pending.isEmpty
      ? null
      : _pending.map((p) => p.dueMs).reduce((a, b) => a < b ? a : b);

  @override
  ScheduledTick schedule(Duration delay, void Function() callback) {
    scheduledCount++;
    final p = _Pending(
      clock.monotonicMs + delay.inMilliseconds,
      callback,
      this,
    );
    _pending.add(p);
    return p;
  }

  /// Advances time by [ms], firing due callbacks on the way. [lateByMs]
  /// delivers each callback that much late (to test late timers).
  Future<void> advance(int ms, {int lateByMs = 0}) async {
    final end = clock.monotonicMs + ms;
    while (true) {
      await settle();
      final due = nextDueMs;
      if (due == null || due + lateByMs > end) break;
      final fireAt = due + lateByMs;
      if (fireAt > clock.monotonicMs) clock.elapse(fireAt - clock.monotonicMs);
      final p = _pending.firstWhere((p) => p.dueMs == due);
      _pending.remove(p);
      if (!p.cancelled) p.callback();
    }
    if (end > clock.monotonicMs) clock.elapse(end - clock.monotonicMs);
    await settle();
  }

  /// Fires everything due now without moving time.
  Future<void> fireDue() => advance(0);
}

/// Lets queued futures (including in-memory Drift work) complete.
Future<void> flushAsync([int rounds = 30]) async {
  for (var i = 0; i < rounds; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Microtask-only flush, safe inside `testWidgets` (no timers involved).
Future<void> flushMicrotasks([int rounds = 30]) async {
  for (var i = 0; i < rounds; i++) {
    await Future<void>.microtask(() {});
  }
}
