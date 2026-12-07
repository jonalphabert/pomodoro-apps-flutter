/// Focus queue order and the durable focus playback snapshot (Phase 7,
/// docs/AUDIO_INTEGRATION.md §5 and §9). Pure Dart.
library;

import 'dart:convert';

/// Effective focus order derived deterministically from the immutable
/// session config: the canonical snapshot (playlist order, duplicates
/// dropped, first occurrence wins) or, with shuffle, a stable seeded
/// permutation of it. The config is the single source of truth; the order
/// itself is never persisted a second time.
///
/// The permutation uses its own xorshift32 generator (not `dart:math`
/// `Random`) so the same seed gives the same order on every SDK version,
/// which cold recovery relies on.
List<String> focusPlaybackOrder(
  List<String> trackIds, {
  required bool shuffle,
  int? seed,
}) {
  final seen = <String>{};
  final order = [
    for (final id in trackIds)
      if (seen.add(id)) id,
  ];
  if (!shuffle || order.length < 2) return List.unmodifiable(order);
  var x = (seed ?? 0) & 0xFFFFFFFF;
  if (x == 0) x = 0x9E3779B9; // xorshift must not start at zero
  int nextBelow(int n) {
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    return x % n;
  }

  for (var i = order.length - 1; i > 0; i--) {
    final j = nextBelow(i + 1);
    final t = order[i];
    order[i] = order[j];
    order[j] = t;
  }
  return List.unmodifiable(order);
}

/// Focus playback checkpoint stored in
/// `session_effects.playback_snapshot_json` (Database_local.md §2/§5).
///
/// Holds no URI, file bytes or metadata: the queue identity is the session
/// config (order derived by [focusPlaybackOrder]); the snapshot only says
/// which entry, where, and whether music is held. An observed "playing"
/// flag is deliberately absent: it is never permission to autoplay.
class FocusPlaybackSnapshot {
  const FocusPlaybackSnapshot({
    required this.sessionId,
    required this.entry,
    required this.trackId,
    required this.positionMs,
    required this.userHold,
    required this.systemHold,
    required this.seq,
    required this.atMs,
  });

  static const version = 1;

  /// Upper bound for a plausible position (no MP3 in MVP is this long).
  static const maxPositionMs = 24 * 60 * 60 * 1000;

  final String sessionId;

  /// Index in the effective focus order.
  final int entry;

  /// Track at [entry] when written; must still match on decode.
  final String trackId;
  final int positionMs;
  final bool userHold;
  final bool systemHold;

  /// Monotonic per session; a lower value never overwrites a higher one.
  final int seq;

  /// UTC epoch ms of the checkpoint (diagnostics only).
  final int atMs;

  String encode() => jsonEncode({
    'v': version,
    'sessionId': sessionId,
    'entry': entry,
    'trackId': trackId,
    'positionMs': positionMs,
    'userHold': userHold,
    'systemHold': systemHold,
    'seq': seq,
    'atMs': atMs,
  });

  /// Strict decode against the current session and its effective order.
  /// Anything unexpected throws [FormatException]; nothing is guessed.
  static FocusPlaybackSnapshot decode(
    String json, {
    required String sessionId,
    required List<String> order,
  }) {
    final Object? raw;
    try {
      raw = jsonDecode(json);
    } on FormatException {
      throw const FormatException('playback snapshot is not JSON');
    }
    if (raw is! Map<String, Object?>) {
      throw const FormatException('playback snapshot is not an object');
    }
    final map = raw;
    T field<T>(String key) {
      final v = map[key];
      if (!map.containsKey(key) || v is! T) {
        throw FormatException('playback snapshot.$key invalid');
      }
      return v;
    }

    if (field<int>('v') != version) {
      throw const FormatException('playback snapshot version');
    }
    if (field<String>('sessionId') != sessionId) {
      throw const FormatException(
        'playback snapshot belongs to another session',
      );
    }
    final entry = field<int>('entry');
    final trackId = field<String>('trackId');
    if (entry < 0 || entry >= order.length || order[entry] != trackId) {
      throw const FormatException('playback snapshot queue identity');
    }
    final positionMs = field<int>('positionMs');
    if (positionMs < 0 || positionMs > maxPositionMs) {
      throw const FormatException('playback snapshot position');
    }
    final seq = field<int>('seq');
    if (seq < 0) throw const FormatException('playback snapshot seq');
    return FocusPlaybackSnapshot(
      sessionId: sessionId,
      entry: entry,
      trackId: trackId,
      positionMs: positionMs,
      userHold: field<bool>('userHold'),
      systemHold: field<bool>('systemHold'),
      seq: seq,
      atMs: field<int>('atMs'),
    );
  }
}
