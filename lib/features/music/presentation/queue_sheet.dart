import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../application/music_player_controller.dart';
import '../domain/playback_queue.dart';
import 'music_sheets.dart';
import 'widgets/music_widgets.dart';

/// Queue sheet: the actual effective (shuffled or canonical) order with the
/// current entry marked, lazily built (row metadata is loaded only for
/// built rows). Selecting a row plays that entry. Editing the active queue
/// is post-MVP; playlists are edited in Playlist detail.
class QueueSheet extends ConsumerStatefulWidget {
  const QueueSheet({super.key});

  @override
  ConsumerState<QueueSheet> createState() => _QueueSheetState();
}

class _QueueSheetState extends ConsumerState<QueueSheet> {
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset:
        ((ref.read(musicPlayerProvider).queue?.position ?? 0) - 1).clamp(
          0,
          1 << 20,
        ) *
        AppSizes.minRowHeight,
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final queue = ref.watch(musicPlayerProvider.select((s) => s.queue));
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final height = MediaQuery.sizeOf(context).height * 0.7;
    if (queue == null) {
      return SizedBox(
        height: 200,
        child: Center(child: Text('The queue is empty.', style: text.body)),
      );
    }
    final repeat = switch (queue.repeat) {
      PlaybackRepeat.off => 'off',
      PlaybackRepeat.all => 'all',
      PlaybackRepeat.one => 'one',
    };
    return SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text('Queue', style: text.sectionHeading),
                ),
                Text(
                  '${queue.length} in queue · shuffle '
                  '${queue.shuffle ? 'on' : 'off'} · repeat $repeat',
                  style: text.caption.copyWith(color: t.textSecondary),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              itemCount: queue.length,
              itemBuilder: (context, i) => _QueueRow(
                key: ValueKey((queue.revision, queue.entryAt(i).entryId)),
                queue: queue,
                position: i,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QueueRow extends ConsumerWidget {
  const _QueueRow({super.key, required this.queue, required this.position});

  final PlaybackQueue queue;
  final int position;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = queue.entryAt(position);
    final track = ref.watch(queueTrackProvider(entry.trackId)).value;
    final current = position == queue.position;
    final t = FocusFlowTokens.of(context);
    final available = track?.isAvailable ?? true;
    final row = TrackRow(
      title: track?.title ?? 'Loading…',
      artist: track?.artist,
      duration: track?.durationMs == null
          ? null
          : Duration(milliseconds: track!.durationMs!),
      status: !available
          ? TrackRowStatus.unavailable
          : current
          ? TrackRowStatus.nowPlaying
          : TrackRowStatus.available,
      unavailableReason: track == null || available
          ? null
          : '${unavailableReason(track)} · skipped',
      onTap: () => ref
          .read(musicPlayerProvider.notifier)
          .selectEntry(queue.revision, entry.entryId),
    );
    if (!current) return row;
    // Current entry: tinted with a primary outline (not colour only — the
    // row also says "Now playing").
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: t.primary, width: t.borderWidth),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        child: row,
      ),
    );
  }
}
