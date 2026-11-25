// Database foundation tests (Database_local.md §2, §5, §6; Testing.md T28).
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> exec(String sql) => db.customStatement(sql);
  Matcher throwsSqlite() => throwsA(isA<sqlite.SqliteException>());

  group('fresh database', () {
    test('creates exactly the approved tables and indexes', () async {
      expect(await db.names('table'), [
        'active_session',
        'playlist_tracks',
        'playlists',
        'session_effects',
        'settings',
        'tracks',
      ]);
      expect(await db.names('index'), [
        'playlist_tracks_track_idx',
        'tracks_availability_idx',
        'tracks_title_idx',
      ]);
    });

    test('stores schema version 1', () async {
      final v = await db.customSelect('PRAGMA user_version').getSingle();
      expect(v.read<int>('user_version'), 1);
    });

    test('seeds exactly one settings row with documented defaults', () async {
      final rows = await db.select(db.settings).get();
      expect(rows, hasLength(1));
      final s = rows.single;
      expect(s.id, 1);
      expect(s.themeId, 'light');
      expect(s.presetId, 'classic');
      expect(s.focusSeconds, 1500);
      expect(s.breakSeconds, 300);
      expect(s.cycles, 4);
      expect(s.focusPlaylistId, isNull);
      expect(s.musicGain, 0.8);
      expect(s.cueGain, 1.0);
      expect(
        [
          s.cueEnabled,
          s.hapticEnabled,
          s.dndEnabled,
          s.keepAwake,
          s.focusShuffle,
        ],
        [1, 0, 0, 1, 0],
      );
    });

    test('foreign key enforcement is on for the connection', () async {
      final fk = await db.customSelect('PRAGMA foreign_keys').getSingle();
      expect(fk.read<int>('foreign_keys'), 1);
    });

    test(
      'generated DDL keeps the documented CHECK/UNIQUE/FK clauses',
      () async {
        final sql =
            (await db
                    .customSelect(
                      "SELECT sql FROM sqlite_master WHERE name = 'settings'",
                    )
                    .getSingle())
                .read<String>('sql');
        // Drift re-serialises DDL (spacing/quoting); compare without spaces.
        String squash(String s) => s.replaceAll(RegExp(r'\s+'), '');
        expect(
          squash(sql),
          contains(
            squash(
              'CHECK(focus_seconds BETWEEN 60 AND 10800 AND focus_seconds % 60 = 0)',
            ),
          ),
        );
        expect(
          squash(sql),
          contains(squash('REFERENCES playlists(id) ON DELETE SET NULL')),
        );
        final idx =
            (await db
                    .customSelect(
                      "SELECT sql FROM sqlite_master WHERE name = 'tracks_title_idx'",
                    )
                    .getSingle())
                .read<String>('sql');
        expect(idx, contains('COLLATE NOCASE'));
      },
    );
  });

  group('constraints', () {
    Future<void> track(String id, {String key = 'k1'}) => exec(
      "INSERT INTO tracks(id, source_kind, source_key, locator, title, last_seen_at_ms) "
      "VALUES ('$id', 'mediastore', '$key', 'content://x/$id', 'T', 0)",
    );
    Future<void> playlist(String id, String nameKey) => exec(
      "INSERT INTO playlists(id, name, name_key, created_at_ms, updated_at_ms) VALUES ('$id', 'N', '$nameKey', 0, 0)",
    );

    test('settings singleton: id must be 1', () async {
      expect(() => exec('INSERT INTO settings(id) VALUES (2)'), throwsSqlite());
    });

    test('settings CHECKs reject out-of-range values', () async {
      expect(
        () => exec('UPDATE settings SET focus_seconds = 30'),
        throwsSqlite(),
      );
      expect(
        () => exec('UPDATE settings SET focus_seconds = 1530'),
        throwsSqlite(),
      ); // not whole minutes
      expect(() => exec('UPDATE settings SET cycles = 21'), throwsSqlite());
      expect(
        () => exec("UPDATE settings SET preset_id = 'turbo'"),
        throwsSqlite(),
      );
      expect(
        () => exec('UPDATE settings SET music_gain = 1.5'),
        throwsSqlite(),
      );
    });

    test(
      'tracks: UNIQUE(source_kind, source_key) and source_kind CHECK',
      () async {
        await track('a');
        expect(() => track('b'), throwsSqlite());
        expect(
          () => exec(
            "INSERT INTO tracks(id, source_kind, source_key, locator, title, last_seen_at_ms) "
            "VALUES ('c', 'http', 'z', 'u', 'T', 0)",
          ),
          throwsSqlite(),
        );
      },
    );

    test('playlists: name_key UNIQUE and name length CHECK', () async {
      await playlist('p1', 'deep work');
      expect(() => playlist('p2', 'deep work'), throwsSqlite());
      expect(
        () => exec(
          "INSERT INTO playlists(id, name, name_key, created_at_ms, updated_at_ms) "
          "VALUES ('p3', '   ', 'blank', 0, 0)",
        ),
        throwsSqlite(),
      );
    });

    test('playlist_tracks: FK to missing playlist/track is rejected', () async {
      expect(
        () => exec("INSERT INTO playlist_tracks VALUES ('nope', 'nope', 0, 0)"),
        throwsSqlite(),
      );
    });

    test('FK actions: CASCADE on playlist delete, RESTRICT on track delete, SET NULL on settings', () async {
      await track('t1');
      await playlist('p1', 'a');
      await exec("INSERT INTO playlist_tracks VALUES ('p1', 't1', 0, 0)");
      await exec("UPDATE settings SET focus_playlist_id = 'p1'");
      expect(() => exec("DELETE FROM tracks WHERE id = 't1'"), throwsSqlite());
      await exec("DELETE FROM playlists WHERE id = 'p1'");
      expect(await db.select(db.playlistTracks).get(), isEmpty);
      expect(
        (await db.select(db.settings).getSingle()).focusPlaylistId,
        isNull,
      );
      // Deleting a playlist never deletes tracks.
      expect(await db.select(db.tracks).get(), hasLength(1));
    });

    test('playlist_tracks: UNIQUE(playlist_id, position)', () async {
      await track('t1', key: 'k1');
      await track('t2', key: 'k2');
      await playlist('p1', 'a');
      await exec("INSERT INTO playlist_tracks VALUES ('p1', 't1', 0, 0)");
      expect(
        () => exec("INSERT INTO playlist_tracks VALUES ('p1', 't2', 0, 0)"),
        throwsSqlite(),
      );
    });

    test('active_session: singleton and status-dependent CHECKs', () async {
      Future<void> session(
        String status, {
        String deadline = 'NULL',
        String paused = 'NULL',
        int id = 1,
      }) => exec(
        "INSERT INTO active_session(singleton_id, session_id, status, config_json, phase_ordinal, "
        "deadline_utc_ms, paused_remaining_ms, revision, started_at_ms, updated_at_ms) "
        "VALUES ($id, 's$id$status', '$status', '{}', 0, $deadline, $paused, 0, 0, 0)",
      );
      expect(
        () => session('running'),
        throwsSqlite(),
      ); // running needs a deadline
      expect(() => session('paused'), throwsSqlite()); // paused needs remaining
      await session('running', deadline: '1000');
      expect(
        () => session('running', deadline: '1', id: 2),
        throwsSqlite(),
      ); // singleton
    });

    test('session_effects: RESTRICT keeps the owning session while cleanup is tracked', () async {
      await exec(
        "INSERT INTO active_session(singleton_id, session_id, status, config_json, phase_ordinal, "
        "deadline_utc_ms, revision, started_at_ms, updated_at_ms) VALUES (1, 's1', 'running', '{}', 0, 1, 0, 0, 0)",
      );
      await exec(
        "INSERT INTO session_effects(session_id, dnd_cleanup_pending, updated_at_ms) VALUES ('s1', 1, 0)",
      );
      expect(
        () => exec("DELETE FROM active_session WHERE session_id = 's1'"),
        throwsSqlite(),
      );
    });
  });

  test('transaction rollback leaves no partial writes', () async {
    await expectLater(
      db.transaction(() async {
        await db.customStatement(
          "INSERT INTO playlists(id, name, name_key, created_at_ms, updated_at_ms) VALUES ('p1','A','a',0,0)",
        );
        await db.customStatement(
          "INSERT INTO playlist_tracks VALUES ('p1', 'missing', 0, 0)",
        ); // FK fails
      }),
      throwsA(anything),
    );
    expect(await db.select(db.playlists).get(), isEmpty);
  });

  group('lifecycle on an existing file', () {
    test('reopening keeps data and does not re-seed', () async {
      final t = tempFileDatabase();
      addTearDown(() => t.dir.deleteSync(recursive: true));
      final first = t.open();
      await first.customStatement('UPDATE settings SET cycles = 7');
      await first.close();

      final second = t.open();
      final rows = await second.select(second.settings).get();
      expect(rows, hasLength(1));
      expect(rows.single.cycles, 7);
      await second.close();
    });

    test(
      'a newer schema version is refused without modifying the file',
      () async {
        final t = tempFileDatabase();
        addTearDown(() => t.dir.deleteSync(recursive: true));
        final first = t.open();
        await first.customStatement('UPDATE settings SET cycles = 9');
        await first.close();
        // Simulate a database written by a future app version.
        final raw = sqlite.sqlite3.open(t.file.path);
        raw.execute('PRAGMA user_version = 99');
        raw.close();

        final again = t.open();
        await expectLater(
          again.select(again.settings).get(),
          throwsA(anything),
        );
        await again.close();

        final check = sqlite.sqlite3.open(t.file.path);
        expect(check.select('PRAGMA user_version').single.values.single, 99);
        expect(check.select('SELECT cycles FROM settings').single['cycles'], 9);
        check.close();
      },
    );
  });
}
