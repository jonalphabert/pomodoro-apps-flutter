/// Pure Dart music catalog model (Database_local.md §2 `tracks`).
///
/// No Flutter, Drift or platform imports. A future playback consumer gets
/// stable [Track.id]s and resolves a current authorised source at play time
/// (`MediaLibraryPort.check`); it never trusts a cached locator blindly.
library;

/// Persistent `tracks.source_kind` values. `iosBookmark` and
/// `managedImport` exist in the schema but are not produced in Phase 5.
enum SourceKind {
  mediastore('mediastore'),
  saf('saf'),
  iosBookmark('ios_bookmark'),
  managedImport('managed_import');

  const SourceKind(this.sql);
  final String sql;

  static SourceKind fromSql(String value) =>
      values.firstWhere((k) => k.sql == value);
}

/// Persistent `tracks.availability` values. Transient conditions (scan
/// running, volume not mounted, media permission currently off) are
/// application state, never written here.
enum TrackAvailability {
  available,
  missing,
  denied,
  corrupt;

  static TrackAvailability fromSql(String value) => values.byName(value);
}

/// One catalogued song. Display strings are already sanitised.
class Track {
  const Track({
    required this.id,
    required this.sourceKind,
    required this.sourceKey,
    required this.locator,
    required this.title,
    required this.availability,
    required this.lastSeenAtMs,
    this.artist,
    this.album,
    this.durationMs,
    this.mimeType,
    this.sizeBytes,
    this.modifiedAtMs,
  });

  final String id;
  final SourceKind sourceKind;

  /// Stable source identity (MediaStore: `volume:id`; SAF: provider
  /// authority + document id). Never shown, never logged.
  final String sourceKey;

  /// `content://` URI. Never shown, never logged.
  final String locator;
  final String title;
  final String? artist;
  final String? album;

  /// `null` = unknown (never fabricated as zero).
  final int? durationMs;
  final String? mimeType;
  final int? sizeBytes;
  final int? modifiedAtMs;
  final TrackAvailability availability;
  final int lastSeenAtMs;

  bool get isAvailable => availability == TrackAvailability.available;

  @override
  bool operator ==(Object other) =>
      other is Track &&
      other.id == id &&
      other.sourceKind == sourceKind &&
      other.sourceKey == sourceKey &&
      other.locator == locator &&
      other.title == title &&
      other.artist == artist &&
      other.album == album &&
      other.durationMs == durationMs &&
      other.mimeType == mimeType &&
      other.sizeBytes == sizeBytes &&
      other.modifiedAtMs == modifiedAtMs &&
      other.availability == availability &&
      other.lastSeenAtMs == lastSeenAtMs;

  @override
  int get hashCode => Object.hash(
    id,
    sourceKind,
    sourceKey,
    locator,
    title,
    artist,
    album,
    durationMs,
    mimeType,
    sizeBytes,
    modifiedAtMs,
    availability,
    lastSeenAtMs,
  );

  /// Redacted on purpose (Security.md): no title, key or locator.
  @override
  String toString() => 'Track(${availability.name})';
}

/// A validated source row ready for upsert (from a scan or an import).
class TrackCandidate {
  const TrackCandidate({
    required this.sourceKind,
    required this.sourceKey,
    required this.locator,
    required this.title,
    this.artist,
    this.album,
    this.durationMs,
    this.mimeType,
    this.sizeBytes,
    this.modifiedAtMs,
  });

  final SourceKind sourceKind;
  final String sourceKey;
  final String locator;
  final String title;
  final String? artist;
  final String? album;
  final int? durationMs;
  final String? mimeType;
  final int? sizeBytes;
  final int? modifiedAtMs;

  @override
  String toString() => 'TrackCandidate(${sourceKind.sql})';
}
