import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/features/music/data/drift_playlist_repository.dart';
import 'package:focusflow/features/music/data/drift_track_repository.dart';
import 'package:focusflow/features/music/domain/focus_music.dart';
import 'package:focusflow/features/music/domain/playlist.dart';
import 'package:focusflow/features/music/domain/track.dart';
import 'package:focusflow/features/settings/data/drift_settings_repository.dart';

import '../../../helpers/music_fixtures.dart';
import '../../../helpers/test_database.dart';

Matcher failsWith(PlaylistFailureKind kind) =>
    throwsA(isA<PlaylistFailure>().having((f) => f.kind, 'kind', kind));

void main() {
  late AppDatabase db;
  late DriftPlaylistRepository repo;
  late DriftTrackRepository tracks;
  late TestClock clock;
  late List<String> ids;

  setUp(() async {
    db = memoryDatabase();
    final r = musicRepos(db);
    repo = r.playlists;
    tracks = r.tracks;
    clock = r.clock;
    await tracks.upsertBatch([for (var i = 1; i <= 6; i++) msCandidate(i)]);
    ids = [for (final t in await tracks.page()) t.id];
  });
  tearDown(() => db.close());

  Future<List<String>> order(String playlistId) async =>
      (await repo.detail(playlistId))!.trackIds;

  Future<List<int>> positions(String playlistId) async =>
      (await db
              .customSelect(
                'SELECT position FROM playlist_tracks WHERE playlist_id = ? '
                'ORDER BY position',
                variables: [Variable.withString(playlistId)],
              )
              .get())
          .map((r) => r.read<int>('position'))
          .toList();

  group('T16 names', () {
    test('create trims and stores the folded key', () async {
      final p = await repo.create('  Deep Work  ');
      expect(p.name, 'Deep Work');
      final key = await db
          .customSelect('SELECT name_key FROM playlists')
          .map((r) => r.read<String>('name_key'))
          .getSingle();
      expect(key, PlaylistName.key('deep work'));
    });

    test('empty, blank and too-long names are rejected', () async {
      expect(() => repo.create(''), failsWith(PlaylistFailureKind.invalidName));
      expect(
        () => repo.create('  \n '),
        failsWith(PlaylistFailureKind.invalidName),
      );
      expect(
        () => repo.create('x' * 81),
        failsWith(PlaylistFailureKind.invalidName),
      );
      expect((await repo.create('x' * 80)).name.length, 80);
    });

    test(
      'case-folded and Unicode-equivalent duplicates are rejected',
      () async {
        await repo.create('Café Mix');
        expect(
          () => repo.create('CAFÉ MIX'),
          failsWith(PlaylistFailureKind.duplicateName),
        );
      },
    );

    test(
      'concurrent creates with equivalent names: exactly one wins',
      () async {
        final results = await Future.wait([
          repo
              .create('Evening')
              .then((_) => true, onError: (Object _) => false),
          repo
              .create('EVENING')
              .then((_) => true, onError: (Object _) => false),
          repo
              .create(' evening ')
              .then((_) => true, onError: (Object _) => false),
        ]);
        expect(results.where((r) => r), hasLength(1));
        expect(await repo.list(), hasLength(1));
      },
    );

    test('UNIQUE(name_key) is the final guard against a racing writer', () async {
      await db.customStatement(
        "INSERT INTO playlists VALUES ('00000000-0000-4000-8000-000000000001', "
        "'Raw', '${PlaylistName.key('focus')}', 0, 0)",
      );
      expect(
        () => repo.create('Focus'),
        failsWith(PlaylistFailureKind.duplicateName),
      );
    });

    test(
      'rename: same name allowed, duplicate rejected, missing reported',
      () async {
        final a = await repo.create('A');
        await repo.create('B');
        await repo.rename(a.id, 'a'); // only case changes: own key
        expect((await repo.detail(a.id))!.playlist.name, 'a');
        expect(
          () => repo.rename(a.id, ' b '),
          failsWith(PlaylistFailureKind.duplicateName),
        );
        expect(
          () => repo.rename('00000000-0000-4000-8000-00000000dead', 'C'),
          failsWith(PlaylistFailureKind.notFound),
        );
      },
    );
  });

  group('T16 membership', () {
    test(
      'empty playlist allowed; batch add skips duplicates idempotently',
      () async {
        final p = await repo.create('Mix');
        expect((await repo.detail(p.id))!.tracks, isEmpty);
        expect(await repo.addTracks(p.id, [ids[0], ids[1], ids[0]]), 2);
        expect(await repo.addTracks(p.id, [ids[1], ids[2]]), 1);
        expect(await repo.addTracks(p.id, [ids[2]]), 0);
        expect(await order(p.id), [ids[0], ids[1], ids[2]]);
        expect(await positions(p.id), [0, 1, 2]);
      },
    );

    test('same track in several playlists', () async {
      final a = await repo.create('A');
      final b = await repo.create('B');
      await repo.addTracks(a.id, [ids[0]]);
      await repo.addTracks(b.id, [ids[0]]);
      expect((await repo.list()).map((s) => s.trackCount), [1, 1]);
    });

    test('unknown track rolls back the whole add', () async {
      final p = await repo.create('Mix');
      expect(
        () => repo.addTracks(p.id, [
          ids[0],
          '00000000-0000-4000-8000-00000000beef',
        ]),
        failsWith(PlaylistFailureKind.unknownTrack),
      );
      expect(await order(p.id), isEmpty);
    });

    test('parallel adds never duplicate or break positions', () async {
      final p = await repo.create('Mix');
      await Future.wait([
        repo.addTracks(p.id, ids.sublist(0, 4)),
        repo.addTracks(p.id, ids.sublist(2, 6)),
        repo.addTracks(p.id, ids),
      ]);
      expect((await order(p.id)).toSet(), ids.toSet());
      expect(await positions(p.id), [0, 1, 2, 3, 4, 5]);
    });

    test('updated_at_ms changes on membership edits', () async {
      final p = await repo.create('Mix');
      clock.ms += 5000;
      await repo.addTracks(p.id, [ids[0]]);
      expect((await repo.detail(p.id))!.playlist.updatedAtMs, clock.ms);
    });
  });

  group('T16 ordering', () {
    late String pid;
    setUp(() async {
      pid = (await repo.create('Order')).id;
      await repo.addTracks(pid, ids.sublist(0, 5));
    });

    test('move last to first and first to last', () async {
      final o = ids.sublist(0, 5);
      await repo.reorder(pid, [o[4], o[0], o[1], o[2], o[3]]);
      expect(await order(pid), [o[4], o[0], o[1], o[2], o[3]]);
      await repo.reorder(pid, [o[0], o[1], o[2], o[3], o[4]]);
      expect(await order(pid), o);
      expect(await positions(pid), [0, 1, 2, 3, 4]);
    });

    test('remove middle compacts positions', () async {
      await repo.removeTrack(pid, ids[2]);
      expect(await order(pid), [ids[0], ids[1], ids[3], ids[4]]);
      expect(await positions(pid), [0, 1, 2, 3]);
      await repo.removeTrack(pid, ids[2]); // idempotent
      expect(await positions(pid), [0, 1, 2, 3]);
      expect(
        await tracks.byId(ids[2]),
        isNotNull,
        reason: 'track stays in library',
      );
    });

    test('stale or invalid order is rejected without changes', () async {
      final before = await order(pid);
      for (final bad in [
        before.sublist(0, 4), // missing a member
        [...before, ids[5]], // extra track
        [before[0], before[0], before[1], before[2], before[3]], // duplicate
      ]) {
        expect(
          () => repo.reorder(pid, bad),
          failsWith(PlaylistFailureKind.staleOrder),
        );
      }
      expect(await order(pid), before);
    });

    test(
      'order computed from an old snapshot fails after a concurrent change',
      () async {
        final snapshot = await order(pid);
        await repo.removeTrack(pid, snapshot[1]);
        expect(
          () => repo.reorder(pid, snapshot.reversed.toList()),
          failsWith(PlaylistFailureKind.staleOrder),
        );
        expect(await positions(pid), [0, 1, 2, 3]);
      },
    );

    test(
      'works with non-contiguous stored positions (no transient collisions)',
      () async {
        await db.customStatement(
          'UPDATE playlist_tracks SET position = position * 10 + 1003',
        );
        final o = await order(pid);
        await repo.reorder(pid, o.reversed.toList());
        expect(await order(pid), o.reversed.toList());
        expect(await positions(pid), [0, 1, 2, 3, 4]);
      },
    );

    test('a failure mid-rewrite rolls back the whole reorder', () async {
      final before = await order(pid);
      await db.customStatement(
        'CREATE TRIGGER fail_pos BEFORE UPDATE OF position ON playlist_tracks '
        "WHEN NEW.position = 2 BEGIN SELECT RAISE(ABORT, 'injected'); END",
      );
      await expectLater(
        repo.reorder(pid, before.reversed.toList()),
        failsWith(PlaylistFailureKind.storage),
      );
      await db.customStatement('DROP TRIGGER fail_pos');
      expect(await order(pid), before);
      expect(await positions(pid), [0, 1, 2, 3, 4]);
    });

    test('parallel reorders serialise; result is one valid order', () async {
      final o = await order(pid);
      final results = await Future.wait([
        repo
            .reorder(pid, o.reversed.toList())
            .then((_) => true, onError: (Object _) => false),
        repo
            .reorder(pid, [o[1], o[0], o[2], o[3], o[4]])
            .then((_) => true, onError: (Object _) => false),
      ]);
      expect(results.where((r) => r), isNotEmpty);
      expect(await positions(pid), [0, 1, 2, 3, 4]);
      expect((await order(pid)).toSet(), o.toSet());
    });
  });

  group('T16 deletion', () {
    test(
      'deletes playlist and memberships only; selected focus id becomes NULL',
      () async {
        final settings = DriftSettingsRepository(db);
        final keep = await repo.create('Keep');
        final del = await repo.create('Delete me');
        await repo.addTracks(keep.id, [ids[0], ids[1]]);
        await repo.addTracks(del.id, [ids[0], ids[2]]);
        final s = await settings.load();
        await settings.save(s.copyWith(focusPlaylistId: () => del.id));

        await repo.delete(del.id);
        expect(await repo.detail(del.id), isNull);
        expect((await settings.load()).focusPlaylistId, isNull);
        expect(await order(keep.id), [ids[0], ids[1]]);
        expect(await tracks.count(), 6, reason: 'tracks are never deleted');
        final orphan = await db
            .customSelect(
              'SELECT COUNT(*) AS c FROM playlist_tracks WHERE playlist_id = ?',
              variables: [Variable.withString(del.id)],
            )
            .getSingle();
        expect(orphan.read<int>('c'), 0);
        expect(
          () => repo.delete(del.id),
          failsWith(PlaylistFailureKind.notFound),
        );
      },
    );

    test(
      'deleting the non-selected playlist keeps the focus selection',
      () async {
        final settings = DriftSettingsRepository(db);
        final a = await repo.create('A');
        final b = await repo.create('B');
        await settings.save(
          (await settings.load()).copyWith(focusPlaylistId: () => a.id),
        );
        await repo.delete(b.id);
        expect((await settings.load()).focusPlaylistId, a.id);
      },
    );

    test('a track in a playlist cannot be deleted (RESTRICT)', () async {
      final p = await repo.create('A');
      await repo.addTracks(p.id, [ids[0]]);
      await expectLater(
        db.customStatement('DELETE FROM tracks WHERE id = ?', [ids[0]]),
        throwsA(anything),
      );
    });
  });

  group('summaries and focus snapshot', () {
    test(
      'one aggregate per playlist with known durations and unavailable count',
      () async {
        await tracks.upsertBatch([msCandidate(99, durationMs: null)]);
        final unknownId = (await tracks.page(query: 'Track 00099')).single.id;
        final p = await repo.create('Agg');
        await repo.addTracks(p.id, [ids[0], ids[1], ids[2], unknownId]);
        await tracks.setAvailability({ids[2]: TrackAvailability.missing});
        final s = (await repo.list()).single;
        expect(s.trackCount, 4);
        expect(s.availableCount, 3);
        expect(s.unavailableCount, 1);
        expect(s.knownDurationMs, 2 * 180000);
        expect(s.unknownDurationCount, 1);
        final empty = await repo.create('Empty');
        final es = (await repo.list()).firstWhere((x) => x.id == empty.id);
        expect(es.trackCount, 0);
        expect(es.knownDurationMs, 0);
      },
    );

    test('snapshot: ordered ids when playable; timer-only otherwise', () async {
      final p = await repo.create('Focus');
      expect(
        (await repo.snapshotFor(p.id)).playlistId,
        isNull,
        reason: 'empty',
      );
      await repo.addTracks(p.id, [ids[3], ids[1]]);
      final snap = await repo.snapshotFor(p.id);
      expect(snap.playlistId, p.id);
      expect(snap.trackIds, [ids[3], ids[1]]);
      await tracks.setAvailability({
        ids[3]: TrackAvailability.missing,
        ids[1]: TrackAvailability.denied,
      });
      expect(
        (await repo.snapshotFor(p.id)).playlistId,
        isNull,
        reason: 'no playable',
      );
      expect((await repo.snapshotFor(null)).trackIds, isEmpty);
      expect(
        (await repo.snapshotFor('00000000-0000-4000-8000-00000000dead'))
            .playlistId,
        isNull,
      );
      expect(FocusMusicStatus.of(null).kind, FocusMusicKind.none);
    });
  });
}
