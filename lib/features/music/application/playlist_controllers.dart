import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../settings/application/settings_controller.dart';
import '../domain/focus_music.dart';
import '../domain/playlist.dart';
import '../domain/playlist_repository.dart';
import 'library_controller.dart';

/// Name-sorted playlist summaries; reloads after any catalog change.
final playlistsProvider = FutureProvider<List<PlaylistSummary>>((ref) {
  ref.watch(musicRevisionProvider);
  return ref.watch(playlistRepositoryProvider).list();
});

/// Ordered detail of one playlist (`null` once deleted).
final playlistDetailProvider = FutureProvider.family<PlaylistDetail?, String>((
  ref,
  playlistId,
) {
  ref.watch(musicRevisionProvider);
  return ref.watch(playlistRepositoryProvider).detail(playlistId);
});

/// Status of the focus-music selection for the setup screen (public).
final focusMusicStatusProvider = FutureProvider<FocusMusicStatus>((ref) async {
  final id = await ref.watch(
    settingsControllerProvider.selectAsync((s) => s.focusPlaylistId),
  );
  if (id == null) return FocusMusicStatus.none;
  final all = await ref.watch(playlistsProvider.future);
  return FocusMusicStatus.of(all.where((p) => p.id == id).firstOrNull);
});

/// Playlist commands. Each one is a single repository transaction; the
/// revision is bumped only after a successful commit (no premature
/// success). Errors surface as [PlaylistFailure].
class PlaylistCommands {
  PlaylistCommands(this._ref);

  final Ref _ref;

  PlaylistRepository get _repo => _ref.read(playlistRepositoryProvider);

  void _changed() => _ref.read(musicRevisionProvider.notifier).bump();

  Future<Playlist> create(String name) async {
    final p = await _repo.create(name);
    _changed();
    return p;
  }

  Future<void> rename(String playlistId, String name) async {
    await _repo.rename(playlistId, name);
    _changed();
  }

  Future<void> delete(String playlistId) async {
    await _repo.delete(playlistId);
    _changed();
    // The FK may have cleared settings.focus_playlist_id: refresh the
    // in-memory copy so a later settings save cannot write a stale ID.
    await _ref.read(settingsControllerProvider.notifier).reload();
  }

  Future<int> addTracks(String playlistId, List<String> trackIds) async {
    final n = await _repo.addTracks(playlistId, trackIds);
    if (n > 0) _changed();
    return n;
  }

  Future<void> removeTrack(String playlistId, String trackId) async {
    await _repo.removeTrack(playlistId, trackId);
    _changed();
  }

  /// Moves the track at [from] to [to] within [current] (the order the
  /// user saw). A concurrent change makes the repository reject it as
  /// stale; the view then reloads.
  Future<void> move(
    String playlistId,
    List<String> current,
    int from,
    int to,
  ) async {
    if (from == to || from < 0 || to < 0) return;
    if (from >= current.length || to >= current.length) return;
    final next = [...current];
    final id = next.removeAt(from);
    next.insert(to, id);
    try {
      await _repo.reorder(playlistId, next);
    } on PlaylistFailure catch (e) {
      if (e.kind == PlaylistFailureKind.staleOrder) _changed();
      rethrow;
    }
    _changed();
  }

  /// Selects (or clears with `null`) the focus playlist in settings.
  Future<void> selectFocusPlaylist(String? playlistId) => _ref
      .read(settingsControllerProvider.notifier)
      .change((s) => s.copyWith(focusPlaylistId: () => playlistId));
}

final playlistCommandsProvider = Provider<PlaylistCommands>(
  PlaylistCommands.new,
);
