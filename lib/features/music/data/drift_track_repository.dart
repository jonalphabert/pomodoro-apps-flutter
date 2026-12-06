import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/error/app_failure.dart';
import '../domain/track.dart';
import '../domain/track_metadata.dart';
import '../domain/track_repository.dart';

/// Drift implementation of the catalog (Database_local.md §2/§4).
///
/// * Upserts select existing rows by `(source_kind, source_key)` and then
///   INSERT new / UPDATE known rows in one transaction per batch; never
///   INSERT OR REPLACE (which would delete FK-linked rows).
/// * IN lists are chunked ([maxParams]) far below SQLite's variable limit.
class DriftTrackRepository implements TrackRepository {
  DriftTrackRepository(this._db, {required this.newId, required this.nowMs});

  final AppDatabase _db;
  final String Function() newId;
  final int Function() nowMs;

  static const maxParams = 500;

  /// Literal substring pattern for `LIKE ? ESCAPE '\'`.
  static String likePattern(String query) {
    final escaped = query
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
    return '%$escaped%';
  }

  static String normalizeQuery(String query) => query.trim();

  // Matches tracks_title_idx (title COLLATE NOCASE, id).
  static const _order = 'ORDER BY title COLLATE NOCASE, id';
  static const _search =
      r"(title LIKE ?1 ESCAPE '\' OR artist LIKE ?1 ESCAPE '\')";

  @override
  Future<List<Track>> page({
    String query = '',
    int offset = 0,
    int limit = TrackRepository.pageSize,
  }) => _guard(() async {
    final q = normalizeQuery(query);
    final safeLimit = limit.clamp(1, 500);
    final safeOffset = offset < 0 ? 0 : offset;
    final rows = q.isEmpty
        ? await _db
              .customSelect(
                'SELECT * FROM tracks $_order LIMIT ?1 OFFSET ?2',
                variables: [
                  Variable.withInt(safeLimit),
                  Variable.withInt(safeOffset),
                ],
                readsFrom: {_db.tracks},
              )
              .get()
        : await _db
              .customSelect(
                'SELECT * FROM tracks WHERE $_search $_order '
                'LIMIT ?2 OFFSET ?3',
                variables: [
                  Variable.withString(likePattern(q)),
                  Variable.withInt(safeLimit),
                  Variable.withInt(safeOffset),
                ],
                readsFrom: {_db.tracks},
              )
              .get();
    return [for (final r in rows) _toDomain(_db.tracks.map(r.data))];
  });

  @override
  Future<List<String>> orderedIds({String query = '', int limit = 20000}) =>
      _guard(() async {
        final q = normalizeQuery(query);
        final safeLimit = limit.clamp(1, 50000);
        final rows = q.isEmpty
            ? await _db
                  .customSelect(
                    'SELECT id FROM tracks $_order LIMIT ?1',
                    variables: [Variable.withInt(safeLimit)],
                    readsFrom: {_db.tracks},
                  )
                  .get()
            : await _db
                  .customSelect(
                    'SELECT id FROM tracks WHERE $_search $_order LIMIT ?2',
                    variables: [
                      Variable.withString(likePattern(q)),
                      Variable.withInt(safeLimit),
                    ],
                    readsFrom: {_db.tracks},
                  )
                  .get();
        return [for (final r in rows) r.read<String>('id')];
      });

  @override
  Future<int> count({String query = ''}) => _guard(() async {
    final q = normalizeQuery(query);
    final row = q.isEmpty
        ? await _db.customSelect('SELECT COUNT(*) AS c FROM tracks').getSingle()
        : await _db
              .customSelect(
                'SELECT COUNT(*) AS c FROM tracks WHERE $_search',
                variables: [Variable.withString(likePattern(q))],
              )
              .getSingle();
    return row.read<int>('c');
  });

  @override
  Future<LibraryStats> stats() => _guard(() async {
    final row = await _db
        .customSelect(
          "SELECT COUNT(*) AS total, "
          "COALESCE(SUM(availability != 'available'), 0) AS unavailable "
          'FROM tracks',
        )
        .getSingle();
    return LibraryStats(
      total: row.read<int>('total'),
      unavailable: row.read<int>('unavailable'),
    );
  });

  @override
  Future<Track?> byId(String id) => _guard(() async {
    final row = await (_db.select(
      _db.tracks,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _toDomain(row);
  });

  @override
  Future<List<Track>> bySourceKind(
    SourceKind kind, {
    required int offset,
    required int limit,
  }) => _guard(() async {
    final rows =
        await (_db.select(_db.tracks)
              ..where((t) => t.sourceKind.equals(kind.sql))
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(limit.clamp(1, maxParams), offset: offset))
            .get();
    return [for (final r in rows) _toDomain(r)];
  });

  @override
  Future<UpsertResult> upsertBatch(List<TrackCandidate> candidates) {
    if (candidates.isEmpty) return Future.value(const UpsertResult());
    final kind = candidates.first.sourceKind;
    if (candidates.any((c) => c.sourceKind != kind)) {
      throw ArgumentError('mixed source kinds in one batch');
    }
    // Duplicate identities within a batch: last row wins.
    final byKey = <String, TrackCandidate>{
      for (final c in candidates) c.sourceKey: c,
    };
    return _guard(
      () => _db.transaction(() async {
        final now = nowMs();
        final existing = <String, TrackRow>{};
        final keys = byKey.keys.toList();
        for (var i = 0; i < keys.length; i += maxParams) {
          final chunk = keys.sublist(
            i,
            i + maxParams > keys.length ? keys.length : i + maxParams,
          );
          final rows =
              await (_db.select(_db.tracks)..where(
                    (t) =>
                        t.sourceKind.equals(kind.sql) & t.sourceKey.isIn(chunk),
                  ))
                  .get();
          for (final r in rows) {
            existing[r.sourceKey] = r;
          }
        }

        var result = const UpsertResult();
        await _db.batch((b) {
          for (final c in byKey.values) {
            final row = existing[c.sourceKey];
            if (row == null) {
              b.insert(_db.tracks, _insertCompanion(c, now));
              result += const UpsertResult(added: 1);
              continue;
            }
            final stored = _toDomain(row);
            if (TrackMetadata.looksLikeDifferentAudio(stored, c)) {
              // Possible ID reuse: never repoint playlists to other audio.
              if (stored.availability != TrackAvailability.missing) {
                b.update(
                  _db.tracks,
                  const TracksCompanion(availability: Value('missing')),
                  where: (t) => t.id.equals(row.id),
                );
              }
              result += const UpsertResult(flagged: 1);
              continue;
            }
            // A rescan does not prove decodability: keep `corrupt` while
            // the file looks unchanged.
            final keepCorrupt =
                stored.availability == TrackAvailability.corrupt &&
                stored.sizeBytes == c.sizeBytes &&
                stored.modifiedAtMs == c.modifiedAtMs;
            final availability = keepCorrupt
                ? TrackAvailability.corrupt
                : TrackAvailability.available;
            final restored =
                availability == TrackAvailability.available &&
                (stored.availability == TrackAvailability.missing ||
                    stored.availability == TrackAvailability.denied);
            final changed =
                stored.locator != c.locator ||
                stored.title != c.title ||
                stored.artist != c.artist ||
                stored.album != c.album ||
                stored.durationMs != c.durationMs ||
                stored.mimeType != c.mimeType ||
                stored.sizeBytes != c.sizeBytes ||
                stored.modifiedAtMs != c.modifiedAtMs ||
                stored.availability != availability;
            b.update(
              _db.tracks,
              TracksCompanion(
                locator: Value(c.locator),
                title: Value(c.title),
                artist: Value(c.artist),
                album: Value(c.album),
                durationMs: Value(c.durationMs),
                mimeType: Value(c.mimeType),
                sizeBytes: Value(c.sizeBytes),
                modifiedAtMs: Value(c.modifiedAtMs),
                availability: Value(availability.name),
                lastSeenAtMs: Value(now),
              ),
              where: (t) => t.id.equals(row.id),
            );
            result += changed
                ? UpsertResult(updated: 1, restored: restored ? 1 : 0)
                : const UpsertResult(unchanged: 1);
          }
        });
        return result;
      }),
    );
  }

  @override
  Future<int> markMissingExcept({
    required SourceKind kind,
    required String keyPrefix,
    required Set<String> seenKeys,
  }) {
    if (keyPrefix.isEmpty) {
      // An empty prefix would widen the scope to every row of the kind.
      throw ArgumentError('empty key prefix');
    }
    return _guard(
      () => _db.transaction(() async {
        final rows = await _db
            .customSelect(
              'SELECT id, source_key FROM tracks WHERE source_kind = ?1 '
              'AND substr(source_key, 1, ?2) = ?3 '
              "AND availability != 'missing'",
              variables: [
                Variable.withString(kind.sql),
                Variable.withInt(keyPrefix.length),
                Variable.withString(keyPrefix),
              ],
              readsFrom: {_db.tracks},
            )
            .get();
        final unseen = [
          for (final r in rows)
            if (!seenKeys.contains(r.read<String>('source_key')))
              r.read<String>('id'),
        ];
        for (var i = 0; i < unseen.length; i += maxParams) {
          final chunk = unseen.sublist(
            i,
            i + maxParams > unseen.length ? unseen.length : i + maxParams,
          );
          await (_db.update(_db.tracks)..where((t) => t.id.isIn(chunk))).write(
            const TracksCompanion(availability: Value('missing')),
          );
        }
        return unseen.length;
      }),
    );
  }

  @override
  Future<Set<String>> mediaStoreVolumes() => _guard(() async {
    final rows = await _db
        .customSelect(
          "SELECT DISTINCT substr(source_key, 1, instr(source_key, ':') - 1) "
          "AS v FROM tracks WHERE source_kind = 'mediastore'",
        )
        .get();
    return {
      for (final r in rows)
        if (r.read<String>('v').isNotEmpty) r.read<String>('v'),
    };
  });

  @override
  Future<void> setAvailability(Map<String, TrackAvailability> byId) {
    if (byId.isEmpty) return Future.value();
    return _guard(
      () => _db.transaction(() async {
        final groups = <TrackAvailability, List<String>>{};
        byId.forEach((id, a) => (groups[a] ??= []).add(id));
        for (final entry in groups.entries) {
          final ids = entry.value;
          for (var i = 0; i < ids.length; i += maxParams) {
            final chunk = ids.sublist(
              i,
              i + maxParams > ids.length ? ids.length : i + maxParams,
            );
            await (_db.update(_db.tracks)..where((t) => t.id.isIn(chunk)))
                .write(TracksCompanion(availability: Value(entry.key.name)));
          }
        }
      }),
    );
  }

  TracksCompanion _insertCompanion(TrackCandidate c, int now) =>
      TracksCompanion.insert(
        id: newId(),
        sourceKind: c.sourceKind.sql,
        sourceKey: c.sourceKey,
        locator: c.locator,
        title: c.title,
        artist: Value(c.artist),
        album: Value(c.album),
        durationMs: Value(c.durationMs),
        mimeType: Value(c.mimeType),
        sizeBytes: Value(c.sizeBytes),
        modifiedAtMs: Value(c.modifiedAtMs),
        availability: const Value('available'),
        lastSeenAtMs: now,
      );

  static Track _toDomain(TrackRow r) => Track(
    id: r.id,
    sourceKind: SourceKind.fromSql(r.sourceKind),
    sourceKey: r.sourceKey,
    locator: r.locator,
    title: r.title,
    artist: r.artist,
    album: r.album,
    durationMs: r.durationMs,
    mimeType: r.mimeType,
    sizeBytes: r.sizeBytes,
    modifiedAtMs: r.modifiedAtMs,
    availability: TrackAvailability.fromSql(r.availability),
    lastSeenAtMs: r.lastSeenAtMs,
  );

  /// Maps a driver row to the domain (shared with the playlist repository).
  static Track toDomain(TrackRow r) => _toDomain(r);

  static Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on AppFailure {
      rethrow;
    } on ArgumentError {
      rethrow;
    } catch (e) {
      throw AppFailure.from(e, fallback: FailureKind.database);
    }
  }
}
