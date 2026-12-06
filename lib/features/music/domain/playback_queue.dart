/// Pure Dart standalone playback queue (Phase 6, docs/MUSIC_PLAYER.md §4).
///
/// An immutable snapshot of internal track UUIDs. The coordinator is the
/// only owner; the native engine never holds a second queue, so there is
/// exactly one shuffle/repeat authority and one auto-advance decision.
library;

import 'dart:math';

enum PlaybackRepeat {
  off,
  all,
  one;

  PlaybackRepeat get next => switch (this) {
    PlaybackRepeat.off => PlaybackRepeat.all,
    PlaybackRepeat.all => PlaybackRepeat.one,
    PlaybackRepeat.one => PlaybackRepeat.off,
  };
}

/// One queue slot. [entryId] is the canonical index inside one queue
/// revision; together with the revision it is unique, so a stale command
/// (old revision) can never select an entry of a newer queue.
class QueueEntry {
  const QueueEntry({required this.entryId, required this.trackId});
  final int entryId;
  final String trackId;

  @override
  bool operator ==(Object other) =>
      other is QueueEntry &&
      other.entryId == entryId &&
      other.trackId == trackId;

  @override
  int get hashCode => Object.hash(entryId, trackId);

  @override
  String toString() => 'QueueEntry($entryId)';
}

/// Where the queue goes after the current entry.
sealed class QueueStep {
  const QueueStep();
}

/// Move to effective position [position] (may equal the current one for
/// repeat-one or a single-item repeat-all).
class StepTo extends QueueStep {
  const StepTo(this.position);
  final int position;
}

/// No further entry: natural end with repeat off, or a manual skip past
/// the last entry (no-op).
class StepEnd extends QueueStep {
  const StepEnd();
}

class PlaybackQueue {
  PlaybackQueue._({
    required this.revision,
    required this.entries,
    required this.order,
    required this.position,
    required this.shuffle,
    required this.repeat,
  }) : assert(entries.isNotEmpty),
       assert(order.length == entries.length),
       assert(position >= 0 && position < order.length);

  /// Builds a snapshot from [trackIds] (display order) starting at
  /// [startIndex]. Duplicate IDs are dropped (first occurrence wins) so
  /// the effective order never contains the same track twice; the start
  /// index follows its track. Returns `null` for an empty list.
  static PlaybackQueue? fromTrackIds(
    List<String> trackIds, {
    required int revision,
    int startIndex = 0,
    bool shuffle = false,
    PlaybackRepeat repeat = PlaybackRepeat.off,
    Random? random,
  }) {
    if (trackIds.isEmpty) return null;
    final clampedStart = startIndex.clamp(0, trackIds.length - 1);
    final startTrack = trackIds[clampedStart];
    final seen = <String>{};
    final entries = <QueueEntry>[];
    for (final id in trackIds) {
      if (seen.add(id)) {
        entries.add(QueueEntry(entryId: entries.length, trackId: id));
      }
    }
    final start = entries.indexWhere((e) => e.trackId == startTrack);
    final identity = List<int>.generate(entries.length, (i) => i);
    final base = PlaybackQueue._(
      revision: revision,
      entries: List.unmodifiable(entries),
      order: List.unmodifiable(identity),
      position: start,
      shuffle: false,
      repeat: repeat,
    );
    return shuffle ? base.withShuffle(true, random ?? Random()) : base;
  }

  /// Queue identity; every new snapshot gets a new revision.
  final int revision;

  /// Canonical (display/playlist) order.
  final List<QueueEntry> entries;

  /// Effective order: canonical indices in play order. Identity when
  /// shuffle is off.
  final List<int> order;

  /// Index into [order] of the current entry.
  final int position;
  final bool shuffle;
  final PlaybackRepeat repeat;

  int get length => entries.length;
  QueueEntry get current => entries[order[position]];
  QueueEntry entryAt(int effectivePosition) =>
      entries[order[effectivePosition]];

  /// Effective position of [entryId], or `null` when it is not part of
  /// this queue (validates externally supplied IDs).
  int? positionOf(int entryId) {
    if (entryId < 0 || entryId >= entries.length) return null;
    final p = order.indexOf(entryId);
    return p < 0 ? null : p;
  }

  bool get isFirst => position == 0;
  bool get isLast => position == order.length - 1;

  /// Manual Next is possible (wraps only with repeat-all).
  bool get canSkipNext => !isLast || repeat == PlaybackRepeat.all;

  PlaybackQueue withPosition(int effectivePosition) {
    RangeError.checkValidIndex(effectivePosition, order, 'effectivePosition');
    return _copy(position: effectivePosition);
  }

  PlaybackQueue withRepeat(PlaybackRepeat mode) => _copy(repeat: mode);

  /// Shuffle on: the current entry moves to the front and the rest follow
  /// in a Fisher–Yates order drawn from [random] (inject a seeded RNG for
  /// deterministic tests). The order is computed once and reused across
  /// repeat-all traversals; it never changes on seek/progress/rebuild.
  /// Shuffle off: canonical order, same current entry.
  PlaybackQueue withShuffle(bool on, Random random) {
    if (on == shuffle) return this;
    final currentId = current.entryId;
    if (!on) {
      return _copy(
        order: List.unmodifiable(List<int>.generate(entries.length, (i) => i)),
        position: currentId,
        shuffle: false,
      );
    }
    final rest = [
      for (var i = 0; i < entries.length; i++)
        if (i != currentId) i,
    ];
    for (var i = rest.length - 1; i > 0; i--) {
      final j = random.nextInt(i + 1);
      final tmp = rest[i];
      rest[i] = rest[j];
      rest[j] = tmp;
    }
    return _copy(
      order: List.unmodifiable([currentId, ...rest]),
      position: 0,
      shuffle: true,
    );
  }

  /// Step after the current entry.
  /// * [automatic] (natural end): repeat-one repeats the current entry;
  ///   repeat-all wraps (a single entry repeats itself); repeat-off ends.
  /// * manual Next: repeat-one does **not** trap; wraps only with
  ///   repeat-all; at the last entry with repeat off it is a no-op.
  QueueStep next({required bool automatic}) {
    if (automatic && repeat == PlaybackRepeat.one) return StepTo(position);
    if (!isLast) return StepTo(position + 1);
    if (repeat == PlaybackRepeat.all) return const StepTo(0);
    return const StepEnd();
  }

  /// Entry before the current one, or `null` when there is none (first
  /// entry without repeat-all): the caller restarts the current entry.
  int? previousPosition() {
    if (!isFirst) return position - 1;
    if (repeat == PlaybackRepeat.all && order.length > 1) {
      return order.length - 1;
    }
    return null;
  }

  PlaybackQueue _copy({
    List<int>? order,
    int? position,
    bool? shuffle,
    PlaybackRepeat? repeat,
  }) => PlaybackQueue._(
    revision: revision,
    entries: entries,
    order: order ?? this.order,
    position: position ?? this.position,
    shuffle: shuffle ?? this.shuffle,
    repeat: repeat ?? this.repeat,
  );

  @override
  String toString() =>
      'PlaybackQueue(rev $revision, ${entries.length} entries, pos $position)';
}

/// Pure playback rules shared by the coordinator and the UI.
abstract final class PlaybackRules {
  /// PRD §6: Previous restarts the current track when more than 3 s have
  /// played; at or below 3 s it goes to the previous entry.
  static const restartThreshold = Duration(milliseconds: 3000);

  static bool previousRestarts(Duration position) =>
      position > restartThreshold;

  /// Clamps a seek target into `[0, duration]`. Returns `null` when the
  /// duration is unknown (seeking is disabled then).
  static Duration? clampSeek(Duration target, Duration? duration) {
    if (duration == null || duration <= Duration.zero) return null;
    if (target < Duration.zero) return Duration.zero;
    if (target > duration) return duration;
    return target;
  }

  /// Normalises a platform duration: negative/zero → unknown.
  static Duration? normaliseDuration(Duration? d) =>
      d == null || d <= Duration.zero ? null : d;

  /// Normalises a position into `[0, duration]` (or `>= 0` when unknown).
  static Duration normalisePosition(Duration p, Duration? duration) {
    if (p < Duration.zero) return Duration.zero;
    if (duration != null && p > duration) return duration;
    return p;
  }

  /// Validates a gain value: finite and within 0..1, else `null`.
  static double? validGain(double value) =>
      value.isFinite && value >= 0 && value <= 1 ? value : null;
}
