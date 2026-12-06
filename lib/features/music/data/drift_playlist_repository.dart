import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../domain/focus_music.dart';
import '../domain/playlist.dart';
import '../domain/playlist_repository.dart';
import 'drift_track_repository.dart';

/// Drift playlists (Database_local.md §2, §5 transaction invariants).
///
/// Position rewrite (reorder/remove): inside one transaction every member
/// is first shifted to `position + (max + 1)` — strictly above every
/// current and every final position, so neither the row-by-row UNIQUE
/// check nor the `position >= 0` CHECK can fire — and then assigned its
/// final contiguous position 0..n-1.
class DriftPlaylistRepository implements PlaylistRepository, FocusMusicQuery {
  DriftPlaylistRepository(this._db, {required this.newId, required this.nowMs});

  final AppDatabase _db;
  final String Function() newId;
  final int Function() nowMs;

  /// Positions above this indicate corruption; refuse instead of risking
  /// integer overflow in the temporary shift.
  static const _maxSafePosition = 1 << 50;

  static const _summarySql =
      'SELECT p.id AS id, p.name AS name, p.updated_at_ms AS updated_at_ms, '
      'COUNT(pt.track_id) AS track_count, '
      "COALESCE(SUM(t.availability = 'available'), 0) AS available_count, "
      "COALESCE(SUM(CASE WHEN t.availability = 'available' "
      'THEN t.duration_ms END), 0) AS known_ms, '
      "COALESCE(SUM(t.availability = 'available' AND t.duration_ms IS NULL), "
      '0) AS unknown_count '
      'FROM playlists p '
      'LEFT JOIN playlist_tracks pt ON pt.playlist_id = p.id '
      'LEFT JOIN tracks t ON t.id = pt.track_id ';

  @override
  Future<List<PlaylistSummary>> list() => _guard(() async {
    final rows = await _db
        .customSelect(
          '$_summarySql GROUP BY p.id ORDER BY p.name COLLATE NOCASE, p.id',
          readsFrom: {_db.playlists, _db.playlistTracks, _db.tracks},
        )
        .get();
    return [for (final r in rows) _summary(r)];
  });

  Future<PlaylistSummary?> summary(String playlistId) => _guard(() async {
    final row = await _db
        .customSelect(
          '$_summarySql WHERE p.id = ?1 GROUP BY p.id',
          variables: [Variable.withString(playlistId)],
          readsFrom: {_db.playlists, _db.playlistTracks, _db.tracks},
        )
        .getSingleOrNull();
    return row == null ? null : _summary(row);
  });

  @override
  Future<PlaylistDetail?> detail(String playlistId) => _guard(() async {
    final p = await _playlist(playlistId);
    if (p == null) return null;
    final rows =
        await (_db.select(_db.playlistTracks).join([
                innerJoin(
                  _db.tracks,
                  _db.tracks.id.equalsExp(_db.playlistTracks.trackId),
                ),
              ])
              ..where(_db.playlistTracks.playlistId.equals(playlistId))
              ..orderBy([OrderingTerm.asc(_db.playlistTracks.position)]))
            .get();
    return PlaylistDetail(
      playlist: _toPlaylist(p),
      tracks: [
        for (final r in rows)
          DriftTrackRepository.toDomain(r.readTable(_db.tracks)),
      ],
    );
  });

  @override
  Future<Playlist> create(String name) {
    final display = _validName(name);
    final key = PlaylistName.key(name);
    return _guard(
      () => _db.transaction(() async {
        await _ensureNameFree(key);
        final now = nowMs();
        final p = Playlist(
          id: newId(),
          name: display,
          createdAtMs: now,
          updatedAtMs: now,
        );
        await _db
            .into(_db.playlists)
            .insert(
              PlaylistsCompanion.insert(
                id: p.id,
                name: display,
                nameKey: key,
                createdAtMs: now,
                updatedAtMs: now,
              ),
            );
        return p;
      }),
    );
  }

  @override
  Future<void> rename(String playlistId, String name) {
    final display = _validName(name);
    final key = PlaylistName.key(name);
    return _guard(
      () => _db.transaction(() async {
        final p = await _requirePlaylist(playlistId);
        if (p.name == display) return;
        await _ensureNameFree(key, exceptId: playlistId);
        await (_db.update(
          _db.playlists,
        )..where((t) => t.id.equals(playlistId))).write(
          PlaylistsCompanion(
            name: Value(display),
            nameKey: Value(key),
            updatedAtMs: Value(nowMs()),
          ),
        );
      }),
    );
  }

  @override
  Future<void> delete(String playlistId) => _guard(() async {
    final n = await (_db.delete(
      _db.playlists,
    )..where((t) => t.id.equals(playlistId))).go();
    if (n == 0) throw const PlaylistFailure(PlaylistFailureKind.notFound);
  });

  @override
  Future<int> addTracks(String playlistId, List<String> trackIds) {
    final wanted = <String>[
      ...{...trackIds},
    ]; // dedupe, keep order
    return _guard(
      () => _db.transaction(() async {
        await _requirePlaylist(playlistId);
        final members = (await _orderedIds(playlistId)).toSet();
        final toAdd = [
          for (final id in wanted)
            if (!members.contains(id)) id,
        ];
        if (toAdd.isEmpty) return 0;
        final known = <String>{};
        for (var i = 0; i < toAdd.length; i += DriftTrackRepository.maxParams) {
          final end = i + DriftTrackRepository.maxParams;
          final chunk = toAdd.sublist(
            i,
            end > toAdd.length ? toAdd.length : end,
          );
          final rows =
              await (_db.selectOnly(_db.tracks)
                    ..addColumns([_db.tracks.id])
                    ..where(_db.tracks.id.isIn(chunk)))
                  .get();
          known.addAll(rows.map((r) => r.read(_db.tracks.id)!));
        }
        if (known.length != toAdd.length) {
          throw const PlaylistFailure(PlaylistFailureKind.unknownTrack);
        }
        var next = await _maxPosition(playlistId) + 1;
        final now = nowMs();
        await _db.batch((b) {
          for (final id in toAdd) {
            b.insert(
              _db.playlistTracks,
              PlaylistTracksCompanion.insert(
                playlistId: playlistId,
                trackId: id,
                position: next++,
                addedAtMs: now,
              ),
            );
          }
        });
        await _touch(playlistId, now);
        return toAdd.length;
      }),
    );
  }

  @override
  Future<void> removeTrack(String playlistId, String trackId) => _guard(
    () => _db.transaction(() async {
      await _requirePlaylist(playlistId);
      final ordered = await _orderedIds(playlistId);
      if (!ordered.contains(trackId)) return; // idempotent
      await (_db.delete(_db.playlistTracks)..where(
            (t) => t.playlistId.equals(playlistId) & t.trackId.equals(trackId),
          ))
          .go();
      await _rewritePositions(playlistId, [
        for (final id in ordered)
          if (id != trackId) id,
      ]);
      await _touch(playlistId, nowMs());
    }),
  );

  @override
  Future<void> reorder(String playlistId, List<String> orderedTrackIds) =>
      _guard(
        () => _db.transaction(() async {
          await _requirePlaylist(playlistId);
          final current = await _orderedIds(playlistId);
          final requested = orderedTrackIds.toSet();
          if (requested.length != orderedTrackIds.length ||
              current.length != orderedTrackIds.length ||
              !requested.containsAll(current)) {
            throw const PlaylistFailure(PlaylistFailureKind.staleOrder);
          }
          var same = true;
          for (var i = 0; i < current.length; i++) {
            if (current[i] != orderedTrackIds[i]) same = false;
          }
          if (same) return;
          await _rewritePositions(playlistId, orderedTrackIds);
          await _touch(playlistId, nowMs());
        }),
      );

  @override
  Future<FocusMusicSnapshot> snapshotFor(String? playlistId) async {
    if (playlistId == null) return FocusMusicSnapshot.timerOnly;
    final s = await summary(playlistId);
    if (!FocusMusicStatus.of(s).usesPlaylist) {
      return FocusMusicSnapshot.timerOnly;
    }
    final ids = await _guard(() => _orderedIds(playlistId));
    return FocusMusicSnapshot(
      playlistId: playlistId,
      trackIds: List.unmodifiable(ids),
    );
  }

  // ------------------------------------------------------------- helpers

  Future<void> _rewritePositions(
    String playlistId,
    List<String> ordered,
  ) async {
    final max = await _maxPosition(playlistId);
    if (max < -1 || max > _maxSafePosition) {
      throw const PlaylistFailure(
        PlaylistFailureKind.storage,
        detail: 'position out of safe range',
      );
    }
    final offset = max + 1;
    await _db.customUpdate(
      'UPDATE playlist_tracks SET position = position + ?1 '
      'WHERE playlist_id = ?2',
      variables: [Variable.withInt(offset), Variable.withString(playlistId)],
      updates: {_db.playlistTracks},
    );
    for (var i = 0; i < ordered.length; i++) {
      final n =
          await (_db.update(_db.playlistTracks)..where(
                (t) =>
                    t.playlistId.equals(playlistId) &
                    t.trackId.equals(ordered[i]),
              ))
              .write(PlaylistTracksCompanion(position: Value(i)));
      if (n != 1) {
        throw const PlaylistFailure(PlaylistFailureKind.staleOrder);
      }
    }
  }

  Future<int> _maxPosition(String playlistId) async {
    final row = await _db
        .customSelect(
          'SELECT COALESCE(MAX(position), -1) AS m FROM playlist_tracks '
          'WHERE playlist_id = ?1',
          variables: [Variable.withString(playlistId)],
        )
        .getSingle();
    return row.read<int>('m');
  }

  Future<List<String>> _orderedIds(String playlistId) async {
    final rows =
        await (_db.select(_db.playlistTracks)
              ..where((t) => t.playlistId.equals(playlistId))
              ..orderBy([(t) => OrderingTerm.asc(t.position)]))
            .get();
    return [for (final r in rows) r.trackId];
  }

  Future<PlaylistRow?> _playlist(String id) => (_db.select(
    _db.playlists,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<PlaylistRow> _requirePlaylist(String id) async {
    final p = await _playlist(id);
    if (p == null) throw const PlaylistFailure(PlaylistFailureKind.notFound);
    return p;
  }

  Future<void> _ensureNameFree(String key, {String? exceptId}) async {
    final clash =
        await (_db.select(_db.playlists)..where(
              (t) =>
                  t.nameKey.equals(key) &
                  (exceptId == null
                      ? const Constant(true)
                      : t.id.equals(exceptId).not()),
            ))
            .getSingleOrNull();
    if (clash != null) {
      throw const PlaylistFailure(PlaylistFailureKind.duplicateName);
    }
  }

  Future<void> _touch(String playlistId, int now) =>
      (_db.update(_db.playlists)..where((t) => t.id.equals(playlistId))).write(
        PlaylistsCompanion(updatedAtMs: Value(now)),
      );

  static String _validName(String raw) {
    if (PlaylistName.validate(raw) != null) {
      throw const PlaylistFailure(PlaylistFailureKind.invalidName);
    }
    return PlaylistName.display(raw);
  }

  static PlaylistSummary _summary(QueryRow r) => PlaylistSummary(
    id: r.read<String>('id'),
    name: r.read<String>('name'),
    trackCount: r.read<int>('track_count'),
    availableCount: r.read<int>('available_count'),
    knownDurationMs: r.read<int>('known_ms'),
    unknownDurationCount: r.read<int>('unknown_count'),
    updatedAtMs: r.read<int>('updated_at_ms'),
  );

  static Playlist _toPlaylist(PlaylistRow r) => Playlist(
    id: r.id,
    name: r.name,
    createdAtMs: r.createdAtMs,
    updatedAtMs: r.updatedAtMs,
  );

  /// Maps driver errors; the UNIQUE index on `name_key` is the final guard
  /// even if a concurrent writer slipped past the pre-check.
  static Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on PlaylistFailure {
      rethrow;
    } catch (e) {
      final text = e.toString();
      if (text.contains('UNIQUE') && text.contains('name_key')) {
        throw const PlaylistFailure(PlaylistFailureKind.duplicateName);
      }
      if (text.contains('FOREIGN KEY')) {
        throw const PlaylistFailure(PlaylistFailureKind.unknownTrack);
      }
      throw PlaylistFailure(
        PlaylistFailureKind.storage,
        detail: e.runtimeType.toString(),
      );
    }
  }
}
