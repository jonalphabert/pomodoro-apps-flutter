import 'session_snapshot.dart';

/// Result of reading the `active_session` singleton.
sealed class StoredSession {
  const StoredSession();
}

final class NoStoredSession extends StoredSession {
  const NoStoredSession();
}

final class ValidStoredSession extends StoredSession {
  const ValidStoredSession(this.snapshot);
  final SessionSnapshot snapshot;
}

/// A row exists but cannot be trusted (corrupt JSON, unsupported version,
/// broken invariants). Its data is kept until the user chooses to end it.
final class InvalidStoredSession extends StoredSession {
  const InvalidStoredSession({required this.reason, this.sessionId});
  final String reason;
  final String? sessionId;
}

/// Start found an existing session record (one active session at a time).
class SessionAlreadyExists implements Exception {
  const SessionAlreadyExists();
  @override
  String toString() => 'SessionAlreadyExists';
}

/// The stored revision is not the one this write was based on.
class SessionRevisionConflict implements Exception {
  const SessionRevisionConflict(this.expected);
  final int expected;
  @override
  String toString() => 'SessionRevisionConflict(expected $expected)';
}

enum ClearOutcome {
  cleared,

  /// Nothing stored (already cleared).
  notFound,

  /// A `session_effects` row with a cleanup obligation (DND rule,
  /// reminder) references this session; the record is preserved.
  cleanupPending,
}

/// Persistence port for the singleton session (Database_local.md §2, §5).
/// Implementations wrap driver errors in `AppFailure`.
abstract interface class SessionRepository {
  Future<StoredSession> load();

  /// Atomic insert; throws [SessionAlreadyExists] if any record exists.
  Future<void> insert(SessionSnapshot snapshot);

  /// Writes phase/deadline/revision/cue marker together; throws
  /// [SessionRevisionConflict] unless the stored row has [expectedRevision]
  /// and the same session ID.
  Future<void> update(
    SessionSnapshot snapshot, {
    required int expectedRevision,
  });

  /// Deletes the record of [sessionId] (or the unreadable singleton when
  /// `null`) unless cleanup obligations reference it.
  Future<ClearOutcome> clear(String? sessionId);
}

/// Focus playback checkpoint persistence in
/// `session_effects.playback_snapshot_json` (Database_local.md §2/§5,
/// docs/AUDIO_INTEGRATION.md §9). The payload is opaque to this port
/// (encoded by the audio layer); only its `seq` field is read to refuse a
/// stale overwrite.
abstract interface class PlaybackSnapshotRepository {
  /// The stored JSON for [sessionId], or `null`.
  Future<String?> readPlaybackSnapshot(String sessionId);

  /// Upserts the snapshot only while [sessionId] is the stored session and
  /// still live (running/paused): a late write can never resurrect a
  /// terminal or replaced session. A stored snapshot with a higher `seq`
  /// is kept. DND/reminder cleanup columns are never touched. Returns
  /// whether it was written.
  Future<bool> writePlaybackSnapshot(
    String sessionId,
    String json, {
    required int seq,
    required int nowMs,
  });

  /// Sets the snapshot to NULL (terminal cleanup). Keeps the row and its
  /// cleanup obligations; the session clear removes an obligation-free row.
  Future<void> clearPlaybackSnapshot(String sessionId, {required int nowMs});
}
