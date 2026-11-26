/// Clock and scheduler ports (Architecture.md §3).
///
/// Pure Dart: no Flutter, no platform channels. Production adapters live in
/// `platform_session_clock.dart`; tests use fakes (`test/helpers/`).
library;

import 'dart:async';

/// One coherent reading of both time bases, taken together so callers never
/// mix a monotonic value from one instant with a wall value from another.
class ClockSample {
  const ClockSample({required this.monotonicMs, required this.wallMs});

  /// Monotonic milliseconds since an unspecified origin (per boot on
  /// Android). Live timing uses only this value.
  final int monotonicMs;

  /// UTC epoch milliseconds. Durable fallback and display only; never used
  /// as live monotonic time (it can jump when the user changes the clock).
  final int wallMs;

  @override
  String toString() => 'ClockSample(mono=$monotonicMs, wall=$wallMs)';
}

/// Where [SessionClock.now] gets its monotonic time from.
enum MonotonicSource {
  /// Android `SystemClock.elapsedRealtime()` (counts deep sleep), anchored
  /// through the platform adapter and interpolated in between.
  androidElapsedRealtime,

  /// Dart `Stopwatch` only (tests, unsupported platforms, adapter failure).
  /// Not verified to count device suspend; recovery treats it as untrusted.
  stopwatchFallback,

  /// Injected test clock.
  fake,
}

abstract interface class SessionClock {
  /// Synchronous, cheap; safe to call on every tick (no platform call).
  ClockSample now();

  /// Identifies the current boot so a stored monotonic deadline can be
  /// trusted after a cold start. `null` when unknown: recovery must then use
  /// the wall-clock fallback and disclose it.
  String? get bootToken;

  MonotonicSource get source;

  /// Re-anchors on the platform clock (startup and every lifecycle resume).
  /// Never moves [now] backwards. Must not throw.
  Future<void> resync();
}

/// Handle for one scheduled callback.
abstract interface class ScheduledTick {
  void cancel();
}

/// Requests a single future reconciliation. It carries no timing truth: the
/// callback reads the clock again and may run late or early.
abstract interface class TickScheduler {
  ScheduledTick schedule(Duration delay, void Function() callback);
}

/// Production scheduler on top of `dart:async` [Timer].
class TimerTickScheduler implements TickScheduler {
  const TimerTickScheduler();

  @override
  ScheduledTick schedule(Duration delay, void Function() callback) =>
      _TimerTick(Timer(delay, callback));
}

class _TimerTick implements ScheduledTick {
  _TimerTick(this._timer);
  final Timer _timer;

  @override
  void cancel() => _timer.cancel();
}
