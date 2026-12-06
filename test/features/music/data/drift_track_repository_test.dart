import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/features/music/data/drift_track_repository.dart';
import 'package:focusflow/features/music/domain/track.dart';

import '../../../helpers/music_fixtures.dart';
import '../../../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late DriftTrackRepository repo;
  late TestClock clock;

  setUp(() {
    db = memoryDatabase();
    final r = musicRepos(db);
    repo = r.tracks;
    clock = r.clock;
  });
  tearDown(() => db.close());

  group('T15 repeat: stable identity', () {
    test('repeated upsert keeps UUIDs and creates no duplicates', () async {
      final batch = [for (var i = 1; i <= 50; i++) msCandidate(i)];
      final first = await repo.upsertBatch(batch);
      expect(first.added, 50);
      final ids = {
        for (final t in await repo.page(limit: 500)) t.sourceKey: t.id,
      };

      clock.ms += 1000;
      final second = await repo.upsertBatch(batch);
      expect(second.added, 0);
      expect(second.unchanged, 50);
      final again = {
        for (final t in await repo.page(limit: 500)) t.sourceKey: t.id,
      };
      expect(again, ids);
      expect(await repo.count(), 50);
      // last_seen is refreshed even when metadata is unchanged.
      expect((await repo.byId(ids.values.first))!.lastSeenAtMs, clock.ms);
    });

    test('duplicate identities inside one batch: last row wins', () async {
      final r = await repo.upsertBatch([
        msCandidate(1, title: 'Old'),
        msCandidate(1, title: 'New'),
      ]);
      expect(r.added, 1);
      expect((await repo.page()).single.title, 'New');
    });

    test('metadata update preserves id and playlist membership', () async {
      final r = musicRepos(db);
      await repo.upsertBatch([msCandidate(1)]);
      final track = (await repo.page()).single;
      final pl = await r.playlists.create('Mix');
      await r.playlists.addTracks(pl.id, [track.id]);

      final res = await repo.upsertBatch([
        msCandidate(1, title: 'Retagged', artist: 'New artist'),
      ]);
      expect(res.updated, 1);
      final detail = await r.playlists.detail(pl.id);
      expect(detail!.tracks.single.id, track.id);
      expect(detail.tracks.single.title, 'Retagged');
    });

    test('same file name on different sources/volumes is kept apart', () async {
      await repo.upsertBatch([
        msCandidate(7, title: 'Same'),
        msCandidate(7, volume: '1a2b-3c4d', title: 'Same'),
      ]);
      await repo.upsertBatch([
        safCandidate('primary:Music/Same.mp3', title: 'Same'),
      ]);
      expect(await repo.count(), 3);
    });

    test('mixed source kinds in one batch are rejected', () async {
      expect(
        () => repo.upsertBatch([msCandidate(1), safCandidate('x')]),
        throwsArgumentError,
      );
    });
  });

  group('T15 identity: suspicious ID reuse', () {
    test('is flagged: old row marked missing, playlists untouched', () async {
      final r = musicRepos(db);
      await repo.upsertBatch([msCandidate(1, durationMs: 200000)]);
      final track = (await repo.page()).single;
      final pl = await r.playlists.create('Mix');
      await r.playlists.addTracks(pl.id, [track.id]);

      final res = await repo.upsertBatch([
        msCandidate(1, durationMs: 60000, title: 'Totally different'),
      ]);
      expect(res.flagged, 1);
      final after = (await repo.byId(track.id))!;
      expect(after.availability, TrackAvailability.missing);
      expect(after.title, track.title, reason: 'not silently repointed');
      expect(after.locator, track.locator);
      expect((await r.playlists.detail(pl.id))!.tracks.single.id, track.id);
    });
  });

  group('T15 restore and corrupt', () {
    test('missing row seen again becomes available (restored)', () async {
      await repo.upsertBatch([msCandidate(1)]);
      final id = (await repo.page()).single.id;
      await repo.setAvailability({id: TrackAvailability.missing});
      final res = await repo.upsertBatch([msCandidate(1)]);
      expect(res.restored, 1);
      expect((await repo.byId(id))!.availability, TrackAvailability.available);
    });

    test('corrupt stays corrupt while the file is unchanged', () async {
      await repo.upsertBatch([msCandidate(1)]);
      final id = (await repo.page()).single.id;
      await repo.setAvailability({id: TrackAvailability.corrupt});
      await repo.upsertBatch([msCandidate(1)]);
      expect((await repo.byId(id))!.availability, TrackAvailability.corrupt);
      await repo.upsertBatch([msCandidate(1, sizeBytes: 4000001)]);
      expect((await repo.byId(id))!.availability, TrackAvailability.available);
    });
  });

  group('scoped missing reconciliation (T15 volumes / partial)', () {
    test(
      'marks only unseen rows of the volume; SAF and other volumes untouched',
      () async {
        await repo.upsertBatch([
          msCandidate(1),
          msCandidate(2),
          msCandidate(3),
          msCandidate(10, volume: '1a2b-3c4d'),
        ]);
        await repo.upsertBatch([safCandidate('doc1')]);
        final changed = await repo.markMissingExcept(
          kind: SourceKind.mediastore,
          keyPrefix: 'external_primary:',
          seenKeys: {'external_primary:1'},
        );
        expect(changed, 2);
        final byKey = {
          for (final t in await repo.page(limit: 500))
            t.sourceKey: t.availability,
        };
        expect(byKey['external_primary:1'], TrackAvailability.available);
        expect(byKey['external_primary:2'], TrackAvailability.missing);
        expect(byKey['external_primary:3'], TrackAvailability.missing);
        expect(byKey['1a2b-3c4d:10'], TrackAvailability.available);
        expect(
          byKey.values.where((a) => a == TrackAvailability.missing),
          hasLength(2),
        );
        final saf = await repo.bySourceKind(
          SourceKind.saf,
          offset: 0,
          limit: 10,
        );
        expect(saf.single.availability, TrackAvailability.available);
      },
    );

    test('prefix of one volume never matches a longer volume name', () async {
      await repo.upsertBatch([
        msCandidate(1, volume: 'ab'),
        msCandidate(1, volume: 'abc'),
      ]);
      await repo.markMissingExcept(
        kind: SourceKind.mediastore,
        keyPrefix: 'ab:',
        seenKeys: const {},
      );
      final byKey = {
        for (final t in await repo.page()) t.sourceKey: t.availability,
      };
      expect(byKey['ab:1'], TrackAvailability.missing);
      expect(byKey['abc:1'], TrackAvailability.available);
    });

    test('empty prefix is refused', () {
      expect(
        () => repo.markMissingExcept(
          kind: SourceKind.mediastore,
          keyPrefix: '',
          seenKeys: const {},
        ),
        throwsArgumentError,
      );
    });

    test('large unseen sets are chunked below the parameter limit', () async {
      final rows = [for (var i = 0; i < 2500; i++) msCandidate(i)];
      for (var i = 0; i < rows.length; i += 500) {
        await repo.upsertBatch(rows.sublist(i, i + 500));
      }
      final n = await repo.markMissingExcept(
        kind: SourceKind.mediastore,
        keyPrefix: 'external_primary:',
        seenKeys: {for (var i = 0; i < 100; i++) 'external_primary:$i'},
      );
      expect(n, 2400);
      expect((await repo.stats()).unavailable, 2400);
    });

    test('failed reconciliation transaction rolls back completely', () async {
      await repo.upsertBatch([msCandidate(1), msCandidate(2)]);
      await db.customStatement(
        "CREATE TRIGGER fail_missing BEFORE UPDATE OF availability ON tracks "
        "WHEN NEW.availability = 'missing' AND OLD.source_key = 'external_primary:2' "
        "BEGIN SELECT RAISE(ABORT, 'injected'); END",
      );
      await expectLater(
        repo.markMissingExcept(
          kind: SourceKind.mediastore,
          keyPrefix: 'external_primary:',
          seenKeys: const {},
        ),
        throwsA(anything),
      );
      expect((await repo.stats()).unavailable, 0);
    });
  });

  group('search and sort', () {
    setUp(() async {
      await repo.upsertBatch([
        msCandidate(1, title: 'beta', artist: 'Zed'),
        msCandidate(2, title: 'Alpha', artist: null),
        msCandidate(3, title: 'alpha', artist: 'Q'),
        msCandidate(4, title: '100% Focus', artist: 'X'),
        msCandidate(5, title: 'snake_case', artist: 'Y'),
        msCandidate(6, title: r'back\slash', artist: 'W'),
        msCandidate(7, title: 'Café 東京', artist: 'Ünï'),
      ]);
    });

    test('title order is case-insensitive with id tie-break', () async {
      final titles = [for (final t in await repo.page()) t.title];
      expect(titles.first, '100% Focus');
      expect(titles.sublist(1, 3).map((t) => t.toLowerCase()), [
        'alpha',
        'alpha',
      ]);
      final alphas = (await repo.page()).where(
        (t) => t.title.toLowerCase() == 'alpha',
      );
      final ids = [for (final t in alphas) t.id];
      expect(ids, [...ids]..sort());
    });

    test('empty and whitespace query return everything', () async {
      expect(await repo.count(), 7);
      expect(await repo.count(query: '   '), 7);
    });

    test('wildcards are literal', () async {
      expect(
        [for (final t in await repo.page(query: '%')) t.title],
        ['100% Focus'],
      );
      expect(
        [for (final t in await repo.page(query: '_')) t.title],
        ['snake_case'],
      );
      expect(
        [for (final t in await repo.page(query: r'\')) t.title],
        [r'back\slash'],
      );
      expect(await repo.count(query: 'zzz'), 0);
    });

    test('matches title or artist, ASCII case-insensitive', () async {
      expect(await repo.count(query: 'ALPHA'), 2);
      expect(await repo.count(query: 'zed'), 1);
    });

    test(
      'non-ASCII substring matches exactly (documented: case-sensitive)',
      () async {
        expect(await repo.count(query: '東京'), 1);
        expect(await repo.count(query: 'Café'), 1);
        expect(await repo.count(query: 'ünï'), 0);
      },
    );

    test('paging is deterministic and complete', () async {
      final a = await repo.page(limit: 3);
      final b = await repo.page(offset: 3, limit: 3);
      final c = await repo.page(offset: 6, limit: 3);
      final all = [...a, ...b, ...c].map((t) => t.id).toList();
      expect(all.toSet(), hasLength(7));
      expect(all, [for (final t in await repo.page()) t.id]);
    });
  });

  test('query plan uses the title index for the default sort', () async {
    final plan = await db
        .customSelect(
          'EXPLAIN QUERY PLAN SELECT * FROM tracks '
          'ORDER BY title COLLATE NOCASE, id LIMIT 100 OFFSET 0',
        )
        .get();
    final detail = plan.map((r) => r.read<String>('detail')).join(' | ');
    expect(detail, contains('tracks_title_idx'));
    expect(detail, isNot(contains('TEMP B-TREE')));
  });

  test('upsert never deletes rows (no INSERT OR REPLACE)', () async {
    await repo.upsertBatch([msCandidate(1)]);
    await db.customStatement(
      "CREATE TRIGGER no_delete BEFORE DELETE ON tracks "
      "BEGIN SELECT RAISE(ABORT, 'delete forbidden'); END",
    );
    final res = await repo.upsertBatch([msCandidate(1, title: 'x')]);
    expect(res.updated, 1);
  });

  test(
    'stored rows contain no audio bytes; locators are content URIs',
    () async {
      await repo.upsertBatch([msCandidate(1)]);
      final cols = await db.customSelect('PRAGMA table_info(tracks)').get();
      expect(cols.map((c) => c.read<String>('type')), isNot(contains('BLOB')));
      final row = await db
          .customSelect('SELECT locator FROM tracks')
          .map((r) => r.read<String>('locator'))
          .getSingle();
      expect(row, startsWith('content://'));
    },
  );
}
