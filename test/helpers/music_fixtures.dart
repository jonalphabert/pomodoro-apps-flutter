import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/core/id/session_id.dart';
import 'package:focusflow/features/music/data/drift_playlist_repository.dart';
import 'package:focusflow/features/music/data/drift_track_repository.dart';
import 'package:focusflow/features/music/domain/track.dart';
import 'package:focusflow/features/music/domain/track_metadata.dart';

/// Synthetic catalog rows (no real media; Testing.md fixtures policy).
TrackCandidate msCandidate(
  int id, {
  String volume = 'external_primary',
  String? title,
  String? artist = 'Artist',
  int? durationMs = 180000,
  int? sizeBytes = 4000000,
  int? modifiedAtMs = 1700000000000,
}) => TrackCandidate(
  sourceKind: SourceKind.mediastore,
  sourceKey: TrackMetadata.mediaStoreKey(volume, id),
  locator: 'content://media/$volume/audio/media/$id',
  title: title ?? 'Track ${id.toString().padLeft(5, '0')}',
  artist: artist,
  album: 'Album',
  durationMs: durationMs,
  mimeType: 'audio/mpeg',
  sizeBytes: sizeBytes,
  modifiedAtMs: modifiedAtMs,
);

TrackCandidate safCandidate(String docId, {String title = 'Imported'}) =>
    TrackCandidate(
      sourceKind: SourceKind.saf,
      sourceKey: 'com.android.externalstorage.documents/$docId',
      locator:
          'content://com.android.externalstorage.documents/document/$docId',
      title: title,
      mimeType: 'audio/mpeg',
    );

class TestClock {
  int ms = 1700000000000;
  int call() => ms;
}

({
  DriftTrackRepository tracks,
  DriftPlaylistRepository playlists,
  TestClock clock,
})
musicRepos(AppDatabase db) {
  final clock = TestClock();
  return (
    tracks: DriftTrackRepository(db, newId: newUuidV4, nowMs: clock.call),
    playlists: DriftPlaylistRepository(db, newId: newUuidV4, nowMs: clock.call),
    clock: clock,
  );
}
