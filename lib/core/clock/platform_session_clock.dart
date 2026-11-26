import 'package:flutter/services.dart';

import '../logging/app_logger.dart';
import 'clock.dart';

/// Monotonic clock backed by Android `SystemClock.elapsedRealtime()`.
///
/// A platform call per tick would be too costly, so [now] interpolates with a
/// Dart [Stopwatch] from the last anchor. The Stopwatch is not trusted across
/// device suspend (unverified on device; see docs/TECHNICAL_FEASIBILITY.md
/// §5.3), so [resync] re-anchors at startup and on every lifecycle resume.
///
/// Bridge latency: the native value is assumed to be read at the midpoint of
/// the round trip, so the anchor error is at most half the round trip. The
/// call is bounded by [timeout] so startup can never hang on it.
///
/// Fallback (no adapter: tests, iOS, failure, timeout): Stopwatch +
/// `DateTime.now()`, [bootToken] `null`, [source]
/// [MonotonicSource.stopwatchFallback]. Live timing still works; cold
/// recovery uses the disclosed wall-clock estimate.
///
/// Origin rule: once [now] has been handed out on the fallback origin, a
/// later anchor keeps continuity (offset) instead of jumping to the
/// elapsedRealtime origin, and [bootToken] stays `null` for the rest of the
/// process, because stored monotonic deadlines would then not be comparable
/// with elapsedRealtime after a restart.
class PlatformSessionClock implements SessionClock {
  PlatformSessionClock({
    this._channel = const MethodChannel(channelName),
    this._logger = const AppLogger(),
    this.timeout = const Duration(seconds: 1),
  }) {
    _stopwatch.start();
  }

  static const channelName = 'focusflow/clock';

  final MethodChannel _channel;
  final AppLogger _logger;
  final Duration timeout;
  final Stopwatch _stopwatch = Stopwatch();

  int _anchorMonoMs = 0;
  int _anchorStopwatchMs = 0;
  int _lastMonoMs = 0;
  int _offsetMs = 0;
  bool _issued = false;
  bool _originIsElapsedRealtime = false;
  int? _bootCount;
  MonotonicSource _source = MonotonicSource.stopwatchFallback;

  @override
  String? get bootToken => _originIsElapsedRealtime && _bootCount != null
      ? 'android-boot:$_bootCount'
      : null;

  @override
  MonotonicSource get source => _source;

  @override
  ClockSample now() {
    _issued = true;
    return ClockSample(
      monotonicMs: _monotonic(),
      wallMs: DateTime.now().toUtc().millisecondsSinceEpoch,
    );
  }

  int _monotonic() {
    final mono =
        _anchorMonoMs + (_stopwatch.elapsedMilliseconds - _anchorStopwatchMs);
    // Re-anchoring may only move time forward.
    if (mono > _lastMonoMs) _lastMonoMs = mono;
    return _lastMonoMs;
  }

  @override
  Future<void> resync() async {
    final issuedBefore = _issued;
    final before = _stopwatch.elapsedMilliseconds;
    try {
      final map = await _channel
          .invokeMapMethod<String, Object?>('sample')
          .timeout(timeout);
      final after = _stopwatch.elapsedMilliseconds;
      final elapsed = map?['elapsedRealtimeMs'];
      if (elapsed is! int) throw const FormatException('elapsedRealtimeMs');
      final bootCount = map?['bootCount'];
      final projected = _monotonic();
      if (_source != MonotonicSource.androidElapsedRealtime) {
        if (issuedBefore) {
          // Values on the fallback origin are already in use: stay on it.
          _offsetMs = projected - elapsed;
        } else {
          _originIsElapsedRealtime = true;
          _lastMonoMs = elapsed;
        }
      }
      _anchorMonoMs = elapsed + _offsetMs;
      _anchorStopwatchMs = (before + after) ~/ 2;
      _bootCount = bootCount is int ? bootCount : null;
      _source = MonotonicSource.androidElapsedRealtime;
      _logger.debug(
        'clock',
        'resync rtt=${after - before}ms gap=${_anchorMonoMs - projected}ms '
            'boot=${bootToken != null}',
      );
    } on MissingPluginException {
      _useFallback('no platform adapter');
    } catch (e) {
      _useFallback('adapter unavailable');
      _logger.warning('clock', 'monotonic adapter unavailable', e);
    }
  }

  void _useFallback(String reason) {
    // After a good anchor, keep it; interpolation continues from it.
    if (_source == MonotonicSource.androidElapsedRealtime) return;
    _logger.debug('clock', 'stopwatch fallback: $reason');
  }
}
