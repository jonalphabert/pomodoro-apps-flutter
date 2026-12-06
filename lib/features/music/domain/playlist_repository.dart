import 'playlist.dart';

/// Playlist persistence. Every multi-row change is one transaction;
/// positions are always contiguous 0..n-1 after a successful command.
/// Failures are [PlaylistFailure]s.
abstract interface class PlaylistRepository {
  /// Name-sorted summaries with counts and known durations (one query).
  Future<List<PlaylistSummary>> list();

  Future<PlaylistDetail?> detail(String playlistId);

  Future<Playlist> create(String name);

  Future<void> rename(String playlistId, String name);

  /// Removes the playlist and its memberships only (tracks and files stay;
  /// `settings.focus_playlist_id` becomes NULL through the foreign key).
  Future<void> delete(String playlistId);

  /// Appends tracks not yet in the playlist, in the given order.
  /// Returns how many were added (duplicates are skipped).
  Future<int> addTracks(String playlistId, List<String> trackIds);

  /// Removes one membership; never deletes the track or its file.
  Future<void> removeTrack(String playlistId, String trackId);

  /// [orderedTrackIds] must be exactly the current membership in the new
  /// order, otherwise [PlaylistFailureKind.staleOrder] and nothing changes.
  Future<void> reorder(String playlistId, List<String> orderedTrackIds);
}
