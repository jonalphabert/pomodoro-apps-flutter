import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/design/design_system.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_state_views.dart';
import '../../../shared/widgets/placeholder_view.dart';
import '../application/playlist_controllers.dart';
import '../domain/playlist.dart';
import '../domain/track.dart';
import 'add_tracks_page.dart';
import 'music_sheets.dart';
import 'widgets/music_widgets.dart';

/// Ordered playlist detail (PRD §6, Design_System §5). Reorder by drag
/// handle or by the Move up / Move down buttons (accessible alternative).
/// Every change is one transaction; the list shows the user's new order
/// optimistically until the committed order is reloaded.
class PlaylistDetailScreen extends ConsumerStatefulWidget {
  const PlaylistDetailScreen({super.key, required this.playlistId});

  final String playlistId;

  @override
  ConsumerState<PlaylistDetailScreen> createState() =>
      _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends ConsumerState<PlaylistDetailScreen> {
  /// New order shown until the provider delivers a different (reloaded)
  /// order than [_optimisticBase]; dropped on failure.
  List<String>? _optimistic;
  List<String>? _optimisticBase;
  bool _busy = false;

  PlaylistCommands get _commands => ref.read(playlistCommandsProvider);

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } on PlaylistFailure catch (e) {
      _optimistic = null;
      messenger.showSnackBar(SnackBar(content: Text(e.userMessage)));
    } catch (_) {
      _optimistic = null;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            const PlaylistFailure(PlaylistFailureKind.storage).userMessage,
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _move(List<String> current, int from, int to) {
    if (from == to) return;
    final next = [...current];
    next.insert(to, next.removeAt(from));
    setState(() {
      _optimistic = next;
      _optimisticBase = current;
    });
    _run(() => _commands.move(widget.playlistId, current, from, to));
  }

  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.music);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(playlistDetailProvider(widget.playlistId));
    final detail = async.value;
    if (detail == null) {
      if (async.isLoading) {
        return const Scaffold(
          body: Center(child: AppLoadingState(label: 'Loading playlist')),
        );
      }
      if (async.hasError) {
        return Scaffold(
          body: SafeArea(
            child: AppErrorState(
              title: 'Couldn’t open this playlist',
              message: 'Your music files are not affected.',
              onRetry: () =>
                  ref.invalidate(playlistDetailProvider(widget.playlistId)),
            ),
          ),
        );
      }
      return const PlaceholderView(
        title: 'Playlist not found',
        message: 'This playlist was deleted or does not exist.',
        showHomeAction: true,
      );
    }

    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final pad = AppLayout.horizontalPaddingFor(MediaQuery.sizeOf(context));
    final byId = {for (final tr in detail.tracks) tr.id: tr};
    final stored = detail.trackIds;
    final order = _optimistic != null && listEquals(_optimisticBase, stored)
        ? _optimistic!
        : stored;
    final tracks = [
      for (final id in order)
        if (byId[id] != null) byId[id]!,
    ];
    final name = detail.playlist.name;
    final unavailable = tracks.where((x) => !x.isAvailable).length;
    final knownMs = tracks
        .where((x) => x.isAvailable)
        .fold<int>(0, (s, x) => s + (x.durationMs ?? 0));
    final mins = (knownMs / 60000).round();
    final meta = tracks.isEmpty
        ? 'Empty playlist'
        : [
            tracks.length == 1 ? '1 song' : '${tracks.length} songs',
            if (knownMs > 0)
              mins >= 60 ? '${mins ~/ 60} h ${mins % 60} min' : '$mins min',
            if (unavailable > 0) '$unavailable unavailable',
          ].join(' · ');

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AppContentWidth(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, AppSpacing.xs, pad, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AppIconButton(
                            icon: Icons.arrow_back,
                            label: 'Back to Music',
                            onPressed: _leave,
                          ),
                          Text(
                            'Playlists',
                            style: text.labelLarge!.copyWith(
                              color: t.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Semantics(
                        header: true,
                        child: Text(name, style: text.pageTitle),
                      ),
                      Text(
                        meta,
                        style: AppTypography.numeric(text.bodyMedium!)
                            .copyWith(color: t.textSecondary),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          AppButton(
                            label: 'Add songs',
                            icon: Icons.add,
                            onPressed: _busy
                                ? null
                                : () => _addSongs(context, name, order),
                          ),
                          AppButton(
                            label: 'Rename',
                            icon: Icons.edit_outlined,
                            variant: AppButtonVariant.secondary,
                            onPressed: _busy
                                ? null
                                : () => _rename(context, name),
                          ),
                          AppButton(
                            label: 'Delete playlist',
                            icon: Icons.delete_outline,
                            variant: AppButtonVariant.destructive,
                            onPressed: _busy
                                ? null
                                : () => _delete(context, name),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Playback arrives in a later update. You can already '
                        'choose this playlist as focus music on the Focus tab.',
                        style: text.bodyMedium!.copyWith(
                          color: t.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (tracks.isEmpty)
                        const AppEmptyState(
                          icon: Icons.queue_music,
                          title: 'This playlist is empty',
                          message:
                              'Add songs from your library. Empty playlists '
                              'can’t be used for focus music.',
                        )
                      else
                        Text(
                          'Drag the handle or use the arrow buttons to '
                          'reorder.',
                          style: text.labelLarge!.copyWith(
                            color: t.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                sliver: SliverReorderableList(
                  itemCount: tracks.length,
                  // onReorderItem already adjusts the target for the removed item.
                  onReorderItem: (from, to) => _move(order, from, to),
                  itemBuilder: (context, i) => _MemberRow(
                    key: ValueKey(tracks[i].id),
                    index: i,
                    count: tracks.length,
                    track: tracks[i],
                    enabled: !_busy,
                    onUp: () => _move(order, i, i - 1),
                    onDown: () => _move(order, i, i + 1),
                    onRemove: () => _run(
                      () => _commands.removeTrack(
                        widget.playlistId,
                        tracks[i].id,
                      ),
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xxl)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addSongs(
    BuildContext context,
    String name,
    List<String> current,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final ids = await AddTracksPage.open(
      context,
      playlistName: name,
      existing: current.toSet(),
    );
    if (ids == null || ids.isEmpty || !mounted) return;
    await _run(() async {
      final n = await _commands.addTracks(widget.playlistId, ids);
      messenger.showSnackBar(
        SnackBar(content: Text(n == 1 ? 'Added 1 song' : 'Added $n songs')),
      );
    });
  }

  Future<void> _rename(BuildContext context, String current) =>
      showPlaylistNameSheet(
        context,
        title: 'Rename playlist',
        confirmLabel: 'Save name',
        initial: current,
        onSubmit: (name) => _commands.rename(widget.playlistId, name),
      );

  Future<void> _delete(BuildContext context, String name) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await confirmDeletePlaylist(context, name) || !mounted) return;
    await _run(() async {
      await _commands.delete(widget.playlistId);
      messenger.showSnackBar(
        SnackBar(content: Text('Deleted “$name”. Songs were not removed.')),
      );
      if (mounted) _leave();
    });
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    super.key,
    required this.index,
    required this.count,
    required this.track,
    required this.enabled,
    required this.onUp,
    required this.onDown,
    required this.onRemove,
  });

  final int index;
  final int count;
  final Track track;
  final bool enabled;
  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final sub = track.isAvailable
        ? '${track.artist ?? 'Unknown artist'} · ${formatTrackDuration(durationOf(track))}'
        : 'Unavailable · ${unavailableReason(track)}';
    return Material(
      type: MaterialType.transparency,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minRowHeight),
        child: Row(
          children: [
            ReorderableDragStartListener(
              index: index,
              enabled: enabled,
              child: Tooltip(
                message: 'Drag to reorder',
                child: SizedBox.square(
                  dimension: AppSizes.minTouchTarget,
                  child: ExcludeSemantics(
                    child: Icon(Icons.drag_indicator, color: t.textSecondary),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Semantics(
                label: 'Position ${index + 1} of $count: ${track.title}, $sub',
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${index + 1}. ${track.title}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyLarge!.copyWith(
                          color: track.isAvailable
                              ? t.textPrimary
                              : t.textSecondary,
                        ),
                      ),
                      Text(
                        sub,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyMedium!.copyWith(
                          color: track.isAvailable ? t.textSecondary : t.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AppIconButton(
              icon: Icons.arrow_upward,
              label: 'Move ${track.title} up',
              onPressed: enabled && index > 0 ? onUp : null,
            ),
            AppIconButton(
              icon: Icons.arrow_downward,
              label: 'Move ${track.title} down',
              onPressed: enabled && index < count - 1 ? onDown : null,
            ),
            AppIconButton(
              icon: Icons.remove_circle_outline,
              label: 'Remove ${track.title} from playlist',
              onPressed: enabled ? onRemove : null,
            ),
          ],
        ),
      ),
    );
  }
}
