// Feasibility POC — synchronous monotonic "now" for the UI isolate.
// Anchors on Android elapsedRealtime (includes deep sleep) and interpolates
// with a Dart Stopwatch between anchors. Stopwatch alone is NOT trusted across
// device sleep (hypothesis under test: it excludes suspend time), so the
// anchor is refreshed on every lifecycle resume and the gap is logged.
import 'package:flutter/foundation.dart';

import '../platform/native_bridge.dart';
import '../poc_log.dart';

class MonoClock {
  MonoClock._();
  static final instance = MonoClock._();

  int _anchorMs = 0;
  final Stopwatch _sw = Stopwatch();
  bool _ready = false;

  bool get ready => _ready;

  Future<void> resync(String reason) async {
    final projected = _ready ? _anchorMs + _sw.elapsedMilliseconds : null;
    final int real;
    try {
      real = await NativeClock.elapsedRealtimeMs();
    } catch (e) {
      // Non-Android/test fallback: Stopwatch only (documented limitation).
      if (!_ready) {
        _anchorMs = 0;
        _sw.start();
        _ready = true;
      }
      plog('clock', 'native clock unavailable ($reason): $e');
      return;
    }
    _anchorMs = real;
    _sw
      ..reset()
      ..start();
    _ready = true;
    if (projected != null) {
      plog(
        'clock',
        'resync[$reason] elapsedRealtime=$real stopwatchProjected=$projected gapMs=${real - projected}',
      );
    }
  }

  Duration now() => Duration(milliseconds: _anchorMs + _sw.elapsedMilliseconds);

  @visibleForTesting
  void debugReset() {
    _ready = false;
    _sw.reset();
  }
}
