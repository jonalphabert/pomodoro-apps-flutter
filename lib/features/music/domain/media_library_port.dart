/// Platform media access contract (Architecture.md §5
/// `MediaLibraryPort.scan/resolve/import`). Pure Dart; the Android adapter
/// lives in `data/platform_media_library.dart`, tests use a fake.
library;

/// Shared-audio read permission as far as the OS lets us know it.
///
/// Android cannot tell "never asked" from "denied" without persisting
/// extra state, so before any request in this process the status is
/// [notGranted]. [permanentlyDenied] is only reported right after a request
/// that the OS answered without a dialog (no rationale) — the signal the
/// platform actually provides.
enum MediaPermission {
  granted,
  notGranted,
  denied,
  permanentlyDenied,
  unsupported,
}

enum MediaFailureKind {
  denied,
  revoked,
  unsupported,
  missing,
  corrupt,
  busy,

  /// Volume unmounted, provider offline or cloud-only document.
  unavailable,
  unexpected,
}

/// Typed platform failure. [message] is a fixed category text, never a
/// path, URI, file name or metadata (Security.md).
class MediaFailure implements Exception {
  const MediaFailure(this.kind, [this.message]);

  final MediaFailureKind kind;
  final String? message;

  @override
  String toString() =>
      'MediaFailure(${kind.name}${message == null ? '' : ': $message'})';
}

/// One raw MediaStore row as delivered by the platform. Untrusted: it is
/// validated and sanitised before it becomes a `TrackCandidate`.
class MediaStoreRow {
  const MediaStoreRow({
    required this.mediaId,
    this.displayName,
    this.title,
    this.artist,
    this.album,
    this.durationMs,
    this.mimeType,
    this.sizeBytes,
    this.modifiedSeconds,
  });

  final int mediaId;
  final String? displayName;
  final String? title;
  final String? artist;
  final String? album;
  final int? durationMs;
  final String? mimeType;
  final int? sizeBytes;

  /// MediaStore `DATE_MODIFIED`, seconds since epoch.
  final int? modifiedSeconds;
}

class MediaStoreBatch {
  const MediaStoreBatch({required this.rows, required this.end});
  final List<MediaStoreRow> rows;

  /// `true` once the cursor is exhausted (the handle is then closed).
  final bool end;
}

enum ImportItemStatus {
  ok,
  notMp3,

  /// The provider did not grant persistable read access; a temporary grant
  /// is not a durable import (no managed copy in Phase 5).
  noDurableAccess,

  /// Virtual / cloud-only document that cannot be opened offline.
  unavailable,
  failed,
}

/// One document returned by the system picker (untrusted).
class ImportedDocument {
  const ImportedDocument({
    required this.status,
    this.sourceKey,
    this.locator,
    this.displayName,
    this.title,
    this.artist,
    this.album,
    this.durationMs,
    this.mimeType,
    this.sizeBytes,
    this.modifiedAtMs,
  });

  final ImportItemStatus status;
  final String? sourceKey;
  final String? locator;
  final String? displayName;
  final String? title;
  final String? artist;
  final String? album;
  final int? durationMs;
  final String? mimeType;
  final int? sizeBytes;
  final int? modifiedAtMs;
}

class ImportSelection {
  const ImportSelection({required this.cancelled, required this.documents});
  final bool cancelled;
  final List<ImportedDocument> documents;
}

/// Result of checking one stored source right now.
enum SourceCheck {
  available,

  /// Confirmed gone (provider answered, row/document absent).
  missing,

  /// Grant or permission absent.
  denied,

  /// Not decidable now (offline provider, unmounted volume, I/O error).
  unavailable,

  /// The provider reports a type that is not an MP3 candidate.
  corrupt,
}

class SourceRef {
  const SourceRef({required this.kind, required this.locator});

  /// `tracks.source_kind` SQL value.
  final String kind;
  final String locator;
}

abstract interface class MediaLibraryPort {
  /// `false` on platforms without a shared indexed music collection
  /// (iOS, desktop): scanning is unsupported there, not "empty".
  bool get supportsScan;

  bool get supportsImport;

  Future<MediaPermission> permissionStatus();

  /// Shows the OS dialog when the OS allows it. Only call from an explicit
  /// user action (Scan / Refresh), never at startup.
  Future<MediaPermission> requestPermission();

  /// User-initiated only.
  Future<bool> openAppSettings();

  /// Currently attached external volumes (canonical names).
  Future<List<String>> listVolumes();

  /// Opens a bounded cursor for MP3 candidates of one volume.
  Future<int> openVolume(String volume);

  Future<MediaStoreBatch> readBatch(int handle, {int max = 250});

  /// Idempotent; also cancels a running provider query.
  Future<void> closeVolume(int handle);

  /// System document picker (multi-select). Takes persistable read grants.
  Future<ImportSelection> pickDocuments();

  /// Checks permission/grant and existence of each source, in order.
  Future<List<SourceCheck>> check(List<SourceRef> sources);
}
