import 'playlist.dart';

/// Public contract consumed by the Pomodoro setup (no music internals).
///
/// Phase 5 only *records* a selection: the ordered stable track IDs are
/// snapshotted into the immutable session config at Start. Nothing is
/// resolved or played (Phase 6/7 consume the snapshot).
enum FocusMusicKind {
  /// Timer only (no playlist selected).
  none,
  ready,
  empty,

  /// Every member is currently unavailable.
  noPlayable,
}

class FocusMusicStatus {
  const FocusMusicStatus._(this.kind, this.playlist);

  static const none = FocusMusicStatus._(FocusMusicKind.none, null);

  /// [selected] is the summary of `settings.focus_playlist_id`, or `null`
  /// when nothing is selected (a deleted playlist is NULL via the FK).
  factory FocusMusicStatus.of(PlaylistSummary? selected) {
    if (selected == null) return none;
    if (selected.isEmpty) {
      return FocusMusicStatus._(FocusMusicKind.empty, selected);
    }
    if (!selected.hasPlayable) {
      return FocusMusicStatus._(FocusMusicKind.noPlayable, selected);
    }
    return FocusMusicStatus._(FocusMusicKind.ready, selected);
  }

  final FocusMusicKind kind;
  final PlaylistSummary? playlist;

  /// Whether Start records the playlist in the session config.
  bool get usesPlaylist => kind == FocusMusicKind.ready;
}

/// Snapshot recorded in `SessionConfig` at a successful Start.
class FocusMusicSnapshot {
  const FocusMusicSnapshot({this.playlistId, this.trackIds = const []});

  static const timerOnly = FocusMusicSnapshot();

  final String? playlistId;

  /// All members in playlist order (availability is re-checked at play
  /// time; Phase 6 skips unavailable entries boundedly).
  final List<String> trackIds;
}

abstract interface class FocusMusicQuery {
  /// Timer-only when [playlistId] is null, missing, empty or has no
  /// available track; otherwise the ordered member IDs.
  Future<FocusMusicSnapshot> snapshotFor(String? playlistId);
}
