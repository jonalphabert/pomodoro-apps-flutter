/// Pure formatting for the countdown display. No clock, no timer: the caller
/// (Phase 4 session controller) supplies the remaining duration.
library;

/// Whole seconds shown for [remaining]: rounded up (Architecture §3
/// `remaining = max(0, ceil((deadline - now) / 1s))`), never negative.
int displaySeconds(Duration remaining) {
  final ms = remaining.inMilliseconds;
  if (ms <= 0) return 0;
  return (ms + 999) ~/ 1000;
}

String _two(int v) => v.toString().padLeft(2, '0');

/// `MM:SS` below one hour, `H:MM:SS` from one hour.
String formatCountdown(Duration remaining) {
  final s = displaySeconds(remaining);
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  return h > 0 ? '$h:${_two(m)}:${_two(sec)}' : '${_two(m)}:${_two(sec)}';
}

/// Template with the same character layout as [formatCountdown], used to size
/// the digits once per layout instead of per value.
String countdownTemplate(Duration remaining) =>
    displaySeconds(remaining) >= 3600 ? '0:00:00' : '00:00';

String _unit(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

/// Queryable screen-reader label, e.g. "12 minutes 4 seconds left in Focus".
/// Not announced automatically; Phase 4 announces only phase changes, the
/// first warning cue and completion.
String describeRemaining(Duration remaining, String phaseLabel) {
  final s = displaySeconds(remaining);
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  final parts = [
    if (h > 0) _unit(h, 'hour'),
    if (m > 0) _unit(m, 'minute'),
    if (sec > 0 || s == 0) _unit(sec, 'second'),
  ];
  return '${parts.join(' ')} left in $phaseLabel';
}
