// Synthetic micro-benchmarks (in-memory SQLite, Docker/host JVM-less Dart
// VM). They measure repository/query cost only - NOT native MediaStore
// discovery, device storage, or UI frame timing. Numbers are printed as
// `BENCH ...` lines for the phase report; assertions are deliberately loose
// regression guards, not performance claims.
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/features/music/data/drift_playlist_repository.dart';
import 'package:focusflow/features/music/data/drift_track_repository.dart';

import '../../../helpers/music_fixtures.dart';
import '../../../helpers/test_database.dart';

int p95(List<int> samples) {
  final s = [...samples]..sort();
  return s[((s.length - 1) * 0.95).round()];
}

void main() {
  late AppDatabase db;
  late DriftTrackRepository tracks;
  late DriftPlaylistRepository playlists;

  setUp(() async {
    db = memoryDatabase();
    final r = musicRepos(db);
    tracks = r.tracks;
    playlists = r.playlists;
    await tracks.upsertBatch([
      for (var i = 0; i < 10000; i++)
        msCandidate(
          i,
          title:
              'Track ${i.toString().padLeft(5, '0')} ${i.isEven ? 'rain' : 'piano'}',
          artist: 'Artist ${i % 97}',
        ),
    ]);
  });
  tearDown(() => db.close());

  test('search on 10k rows: page + count latency (p95 of 30 runs)', () async {
    const queries = ['rain', 'piano', 'Artist 5', 'Track 09', 'zzz', ''];
    final samples = <int>[];
    for (var run = 0; run < 5; run++) {
      for (final q in queries) {
        final sw = Stopwatch()..start();
        await tracks.page(query: q);
        await tracks.count(query: q);
        sw.stop();
        samples.add(sw.elapsedMicroseconds);
      }
    }
    final ms = p95(samples) / 1000;
    // ignore: avoid_print
    print('BENCH search10k p95=${ms.toStringAsFixed(1)}ms n=${samples.length}');
    expect(ms, lessThan(1000), reason: 'loose regression guard only');
  });

  test('deep paging on 10k rows (offset 9900)', () async {
    final sw = Stopwatch()..start();
    final page = await tracks.page(offset: 9900);
    sw.stop();
    expect(page, hasLength(100));
    // ignore: avoid_print
    print('BENCH page10k offset9900=${sw.elapsedMilliseconds}ms');
  });

  test('playlist: add 1000, move first→last, remove middle', () async {
    final ids = [
      for (var o = 0; o < 1000; o += 100)
        for (final t in await tracks.page(offset: o)) t.id,
    ];
    expect(ids, hasLength(1000));
    final p = await playlists.create('Big');
    var sw = Stopwatch()..start();
    await playlists.addTracks(p.id, ids);
    final add = sw.elapsedMilliseconds;
    final order = (await playlists.detail(p.id))!.trackIds;
    final next = [...order.skip(1), order.first];
    sw = Stopwatch()..start();
    await playlists.reorder(p.id, next);
    final reorder = sw.elapsedMilliseconds;
    sw = Stopwatch()..start();
    await playlists.removeTrack(p.id, next[500]);
    final remove = sw.elapsedMilliseconds;
    final after = (await playlists.detail(p.id))!.trackIds;
    expect(after, hasLength(999));
    // ignore: avoid_print
    print(
      'BENCH playlist1000 add=${add}ms reorder=${reorder}ms remove=${remove}ms',
    );
  });
}
