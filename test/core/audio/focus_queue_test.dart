import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/audio/focus_queue.dart';

/// Phase 7 focus queue order (T18 stable shuffle) and the strict playback
/// snapshot codec (T28 / A08 malformed or mismatched checkpoints).
void main() {
  group('focusPlaybackOrder', () {
    final ids = [for (var i = 0; i < 20; i++) 't$i'];

    test('canonical order without shuffle, duplicates dropped', () {
      expect(focusPlaybackOrder(['a', 'b', 'a', 'c'], shuffle: false), [
        'a',
        'b',
        'c',
      ]);
      expect(focusPlaybackOrder(const [], shuffle: true), isEmpty);
      expect(focusPlaybackOrder(['x'], shuffle: true, seed: 5), ['x']);
    });

    test('shuffle is a stable permutation per seed', () {
      final a = focusPlaybackOrder(ids, shuffle: true, seed: 42);
      final b = focusPlaybackOrder(ids, shuffle: true, seed: 42);
      final c = focusPlaybackOrder(ids, shuffle: true, seed: 43);
      expect(a, b);
      expect(a, isNot(ids));
      expect(a, isNot(c));
      expect(a.toSet(), ids.toSet());
      expect(a.length, ids.length);
    });

    test('pinned output guards against generator changes (recovery)', () {
      // If this changes, recovered sessions would resume a different
      // track: the generator is part of the persisted contract.
      expect(
        focusPlaybackOrder(['a', 'b', 'c', 'd', 'e'], shuffle: true, seed: 7),
        ['a', 'c', 'b', 'e', 'd'],
      );
    });

    test('seed 0 and null still shuffle deterministically', () {
      expect(
        focusPlaybackOrder(ids, shuffle: true, seed: 0),
        focusPlaybackOrder(ids, shuffle: true),
      );
      expect(focusPlaybackOrder(ids, shuffle: true), isNot(ids));
    });

    test('result is unmodifiable', () {
      final r = focusPlaybackOrder(['a', 'b'], shuffle: false);
      expect(() => r.add('c'), throwsUnsupportedError);
    });
  });

  group('FocusPlaybackSnapshot', () {
    const order = ['t1', 't2', 't3'];
    const snap = FocusPlaybackSnapshot(
      sessionId: 's1',
      entry: 1,
      trackId: 't2',
      positionMs: 61234,
      userHold: true,
      systemHold: false,
      seq: 4,
      atMs: 1700000000000,
    );

    test('round trips', () {
      final back = FocusPlaybackSnapshot.decode(
        snap.encode(),
        sessionId: 's1',
        order: order,
      );
      expect(back.entry, 1);
      expect(back.trackId, 't2');
      expect(back.positionMs, 61234);
      expect(back.userHold, isTrue);
      expect(back.systemHold, isFalse);
      expect(back.seq, 4);
      expect(snap.encode(), isNot(contains('content://')));
    });

    test('rejects other sessions, changed queues and malformed data', () {
      final json = snap.encode();
      void bad(String j, {String session = 's1', List<String> o = order}) =>
          expect(
            () => FocusPlaybackSnapshot.decode(j, sessionId: session, order: o),
            throwsFormatException,
            reason: j,
          );
      bad(json, session: 's2');
      bad(json, o: const ['t1', 'tX', 't3']);
      bad(json, o: const ['t1']);
      bad('nope');
      bad('[]');
      bad(json.replaceFirst('"v":1', '"v":2'));
      bad(json.replaceFirst('"entry":1', '"entry":-1'));
      bad(json.replaceFirst('"positionMs":61234', '"positionMs":-1'));
      bad(json.replaceFirst('"positionMs":61234', '"positionMs":"1"'));
      bad(json.replaceFirst('"positionMs":61234', '"positionMs":99999999999'));
      bad(json.replaceFirst('"userHold":true', '"userHold":1'));
      bad(json.replaceFirst('"seq":4', '"seq":-4'));
      bad(json.replaceFirst(',"systemHold":false', ''));
    });
  });
}
