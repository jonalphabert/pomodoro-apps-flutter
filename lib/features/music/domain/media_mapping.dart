import 'media_library_port.dart';
import 'track.dart';
import 'track_metadata.dart';

/// Pure conversion of untrusted platform rows into upsert candidates.
/// Returns `null` for rows that are not MP3 candidates or lack a usable
/// identity; callers count them as skipped (never as "missing").
abstract final class MediaMapping {
  static const maxKeyLength = 1024;

  static TrackCandidate? fromMediaStore(String volume, MediaStoreRow r) {
    if (!TrackMetadata.isValidVolumeName(volume) || r.mediaId < 0) return null;
    if (!TrackMetadata.isMp3Candidate(
      mimeType: r.mimeType,
      displayName: r.displayName,
    )) {
      return null;
    }
    final vol = volume.toLowerCase();
    return TrackCandidate(
      sourceKind: SourceKind.mediastore,
      sourceKey: TrackMetadata.mediaStoreKey(vol, r.mediaId),
      // Built from the queried collection + ID (MediaStore.Audio.Media
      // .getContentUri(volume) / EXTERNAL_CONTENT_URI for "external").
      locator: 'content://media/$vol/audio/media/${r.mediaId}',
      title: TrackMetadata.titleFor(title: r.title, displayName: r.displayName),
      artist: TrackMetadata.sanitize(r.artist),
      album: TrackMetadata.sanitize(r.album),
      durationMs: TrackMetadata.durationOrNull(r.durationMs),
      mimeType: _mime(r.mimeType),
      sizeBytes: TrackMetadata.nonNegativeOrNull(r.sizeBytes),
      modifiedAtMs: TrackMetadata.secondsToMs(r.modifiedSeconds),
    );
  }

  /// SAF document → candidate, or the reason it was not imported.
  static ({TrackCandidate? candidate, ImportItemStatus status}) fromDocument(
    ImportedDocument d,
  ) {
    if (d.status != ImportItemStatus.ok) {
      return (candidate: null, status: d.status);
    }
    final key = d.sourceKey;
    if (key == null || key.isEmpty || key.length > maxKeyLength) {
      return (candidate: null, status: ImportItemStatus.failed);
    }
    if (!TrackMetadata.isContentUri(d.locator)) {
      return (candidate: null, status: ImportItemStatus.failed);
    }
    if (!TrackMetadata.isMp3Candidate(
      mimeType: d.mimeType,
      displayName: d.displayName,
    )) {
      return (candidate: null, status: ImportItemStatus.notMp3);
    }
    return (
      candidate: TrackCandidate(
        sourceKind: SourceKind.saf,
        sourceKey: key,
        locator: d.locator!,
        title: TrackMetadata.titleFor(
          title: d.title,
          displayName: d.displayName,
        ),
        artist: TrackMetadata.sanitize(d.artist),
        album: TrackMetadata.sanitize(d.album),
        durationMs: TrackMetadata.durationOrNull(d.durationMs),
        mimeType: _mime(d.mimeType),
        sizeBytes: TrackMetadata.nonNegativeOrNull(d.sizeBytes),
        modifiedAtMs: TrackMetadata.nonNegativeOrNull(d.modifiedAtMs),
      ),
      status: ImportItemStatus.ok,
    );
  }

  static String? _mime(String? raw) {
    final m = raw?.trim().toLowerCase();
    if (m == null || m.isEmpty || m.length > 100) return null;
    return m;
  }
}
