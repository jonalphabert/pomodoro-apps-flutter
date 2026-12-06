import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/features/music/domain/playback_queue.dart';

/// T18 queue/shuffle/repeat rules (pure domain, Phase 6).
void main() {
  List<String> ids(int n) => [for (var i = 0; i < n; i++) 't$i'];

  PlaybackQueue q(
    int n, {
    int start = 0,
    PlaybackRepeat repeat = PlaybackRepeat.off,
    bool shuffle = false,
    int seed = 7,
  }) => PlaybackQueue.fromTrackIds(
    ids(n),
    revision: 1,
    startIndex: start,
    repeat: repeat,
    shuffle: shuffle,
    random: Random(seed),
  )!;

  List<String> effective(PlaybackQueue queue) => [
    for (var i = 0; i < queue.length; i++) queue.entryAt(i).trackId,
  ];

  group('snapshot', () {
    test('empty list gives no queue', () {
      expect(PlaybackQueue.fromTrackIds(const [], revision: 1), isNull);
    });

    test('starts at the selected track; canonical order kept', () {
      final queue = q(5, start: 3);
      expect(queue.current.trackId, 't3');
      expect(effective(queue), ids(5));
    });

    test('duplicates are dropped and the start follows its track', () {
      final queue = PlaybackQueue.fromTrackIds(
        const ['a', 'b', 'a', 'c'],
        revision: 1,
        startIndex: 3,
      )!;
      expect(effective(queue), ['a', 'b', 'c']);
      expect(queue.current.trackId, 'c');
    });

    test('out-of-range start is clamped; entry ids validated', () {
      final queue = q(3, start: 99);
      expect(queue.current.trackId, 't2');
      expect(queue.positionOf(-1), isNull);
      expect(queue.positionOf(3), isNull);
      expect(queue.positionOf(1), 1);
    });
  });

  group('next / natural end', () {
    test('repeat off: advances, ends at last (manual next is a no-op)', () {
      final last = q(3, start: 2);
      expect(q(3).next(automatic: true), isA<StepTo>());
      expect(last.next(automatic: true), isA<StepEnd>());
      expect(last.next(automatic: false), isA<StepEnd>());
      expect(last.canSkipNext, isFalse);
    });

    test('repeat all: wraps; single entry repeats itself', () {
      final last = q(3, start: 2, repeat: PlaybackRepeat.all);
      expect((last.next(automatic: true) as StepTo).position, 0);
      expect((last.next(automatic: false) as StepTo).position, 0);
      final single = q(1, repeat: PlaybackRepeat.all);
      expect((single.next(automatic: true) as StepTo).position, 0);
    });

    test('repeat one: natural end repeats, manual next still navigates', () {
      final queue = q(3, start: 1, repeat: PlaybackRepeat.one);
      expect((queue.next(automatic: true) as StepTo).position, 1);
      expect((queue.next(automatic: false) as StepTo).position, 2);
      final last = q(3, start: 2, repeat: PlaybackRepeat.one);
      expect(last.next(automatic: false), isA<StepEnd>());
    });
  });

  group('previous', () {
    test('threshold: >3000 ms restarts, <=3000 ms goes back', () {
      expect(
        PlaybackRules.previousRestarts(const Duration(milliseconds: 2999)),
        isFalse,
      );
      expect(
        PlaybackRules.previousRestarts(const Duration(milliseconds: 3000)),
        isFalse,
      );
      expect(
        PlaybackRules.previousRestarts(const Duration(milliseconds: 3001)),
        isTrue,
      );
    });

    test('first entry: none (restart) unless repeat-all wraps', () {
      expect(q(3).previousPosition(), isNull);
      expect(q(3, start: 2).previousPosition(), 1);
      expect(q(3, repeat: PlaybackRepeat.all).previousPosition(), 2);
      expect(q(1, repeat: PlaybackRepeat.all).previousPosition(), isNull);
    });
  });

  group('shuffle', () {
    test('seeded: deterministic, no duplicates, current first', () {
      final a = q(50, start: 10, shuffle: true, seed: 42);
      final b = q(50, start: 10, shuffle: true, seed: 42);
      expect(effective(a), effective(b));
      expect(effective(a).toSet().length, 50);
      expect(a.current.trackId, 't10');
      expect(a.position, 0);
      expect(effective(a), isNot(ids(50)));
    });

    test('toggle on/off keeps the current entry; off restores canonical', () {
      final base = q(20, start: 4);
      final on = base.withShuffle(true, Random(3));
      expect(on.current, base.current);
      final moved = on.withPosition(5);
      final off = moved.withShuffle(false, Random(99));
      expect(off.current, moved.current);
      expect(effective(off), ids(20));
      expect(off.position, moved.current.entryId);
    });

    test('order is stable across position changes and repeat changes', () {
      final on = q(30, shuffle: true, seed: 5);
      final order = effective(on);
      expect(effective(on.withPosition(7)), order);
      expect(effective(on.withRepeat(PlaybackRepeat.all)), order);
      // Turning shuffle on again while on is a no-op (no double shuffle).
      expect(identical(on.withShuffle(true, Random(1)), on), isTrue);
    });

    test('repeat-all traversal reuses the same order', () {
      var queue = q(4, shuffle: true, repeat: PlaybackRepeat.all, seed: 9);
      final first = <String>[];
      for (var i = 0; i < 8; i++) {
        first.add(queue.current.trackId);
        queue = queue.withPosition(
          (queue.next(automatic: true) as StepTo).position,
        );
      }
      expect(first.sublist(0, 4), first.sublist(4, 8));
      expect(first.sublist(0, 4).toSet().length, 4);
    });

    test('10k queue builds and shuffles quickly', () {
      final sw = Stopwatch()..start();
      final big = PlaybackQueue.fromTrackIds(
        ids(10000),
        revision: 1,
        startIndex: 5000,
        shuffle: true,
        random: Random(1),
      )!;
      sw.stop();
      expect(big.length, 10000);
      expect(big.current.trackId, 't5000');
      expect(effective(big).toSet().length, 10000);
      // ignore: avoid_print
      print('BENCH queue10k_build_shuffle_ms=${sw.elapsedMilliseconds}');
    });
  });

  group('seek / normalisation', () {
    const d = Duration(minutes: 3);
    test('clamps into bounds; unknown duration disables seek', () {
      expect(
        PlaybackRules.clampSeek(const Duration(seconds: -5), d),
        Duration.zero,
      );
      expect(PlaybackRules.clampSeek(const Duration(minutes: 9), d), d);
      expect(
        PlaybackRules.clampSeek(const Duration(seconds: 30), null),
        isNull,
      );
      expect(PlaybackRules.clampSeek(Duration.zero, Duration.zero), isNull);
    });

    test('durations and positions are normalised', () {
      expect(
        PlaybackRules.normaliseDuration(const Duration(seconds: -1)),
        isNull,
      );
      expect(
        PlaybackRules.normalisePosition(const Duration(seconds: -1), d),
        Duration.zero,
      );
      expect(PlaybackRules.normalisePosition(const Duration(hours: 1), d), d);
    });

    test('gain must be finite 0..1', () {
      expect(PlaybackRules.validGain(0.5), 0.5);
      expect(PlaybackRules.validGain(double.nan), isNull);
      expect(PlaybackRules.validGain(double.infinity), isNull);
      expect(PlaybackRules.validGain(-0.1), isNull);
      expect(PlaybackRules.validGain(1.1), isNull);
    });
  });
}
