import 'track.dart';

/// Result of one batched upsert (one transaction).
class UpsertResult {
  const UpsertResult({
    this.added = 0,
    this.updated = 0,
    this.unchanged = 0,
    this.restored = 0,
    this.flagged = 0,
  });

  final int added;

  /// Metadata or locator changed (identity and playlists preserved).
  final int updated;
  final int unchanged;

  /// Previously missing/denied rows seen again (also counted in updated).
  final int restored;

  /// Suspected MediaStore ID reuse: the stored row was marked missing and
  /// kept unchanged; the new audio is not catalogued under that identity.
  final int flagged;

  UpsertResult operator +(UpsertResult o) => UpsertResult(
    added: added + o.added,
    updated: updated + o.updated,
    unchanged: unchanged + o.unchanged,
    restored: restored + o.restored,
    flagged: flagged + o.flagged,
  );
}

class LibraryStats {
  const LibraryStats({required this.total, required this.unavailable});
  final int total;
  final int unavailable;
}

/// Catalog persistence. Implementations use parameterised SQL only and
/// throw `AppFailure` on storage errors.
abstract interface class TrackRepository {
  /// Title-sorted page (case-insensitive, `id` tie-break). [query] is a
  /// literal substring of title or artist (`%`, `_`, `\` are not wildcards).
  Future<List<Track>> page({
    String query = '',
    int offset = 0,
    int limit = pageSize,
  });

  static const pageSize = 100;

  /// IDs of the same ordered result as [page] (title, `id` tie-break) in
  /// one query, for an immutable playback queue snapshot. Bounded by
  /// [limit]; no metadata is loaded.
  Future<List<String>> orderedIds({String query = '', int limit = 20000});

  Future<int> count({String query = ''});

  Future<LibraryStats> stats();

  Future<Track?> byId(String id);

  /// Rows of one source kind, `id` order, for bounded verification passes.
  Future<List<Track>> bySourceKind(
    SourceKind kind, {
    required int offset,
    required int limit,
  });

  /// Inserts new identities with fresh UUIDs and updates known ones in
  /// place (never delete + reinsert, so playlist rows stay attached).
  /// All candidates must share one source kind; duplicates in the batch
  /// keep the last row.
  Future<UpsertResult> upsertBatch(List<TrackCandidate> candidates);

  /// Scoped missing reconciliation, atomically: every row of [kind] whose
  /// key starts with [keyPrefix], is not in [seenKeys] and is not already
  /// missing becomes `missing`. Returns the number changed.
  Future<int> markMissingExcept({
    required SourceKind kind,
    required String keyPrefix,
    required Set<String> seenKeys,
  });

  /// Distinct MediaStore volume names present in the catalog.
  Future<Set<String>> mediaStoreVolumes();

  /// Writes a verified availability for the given IDs (one transaction).
  Future<void> setAvailability(Map<String, TrackAvailability> availabilityById);
}
