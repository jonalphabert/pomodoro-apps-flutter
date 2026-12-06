import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/design/design_system.dart';
import '../../application/music_player_controller.dart';
import '../../domain/playback_state.dart';
import 'music_widgets.dart';

/// Mini-player above the portrait navigation bar: shown while a track is
/// loaded (playing, paused, completed with replay), hidden when nothing is
/// queued or a focus session blocks standalone music.
class ConnectedMiniPlayer extends ConsumerWidget {
  const ConnectedMiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = ref.watch(
      musicPlayerProvider.select((s) => s.hasQueue && !s.blockedBySession),
    );
    if (!visible) return const SizedBox.shrink();
    final title = ref.watch(
      musicPlayerProvider.select((s) => s.currentTrack?.title ?? 'Loading…'),
    );
    final artist = ref.watch(
      musicPlayerProvider.select((s) => s.currentTrack?.artist),
    );
    final status = ref.watch(musicPlayerProvider.select(_miniStatus));
    final showsPause = ref.watch(
      musicPlayerProvider.select((s) => s.showsPause),
    );
    final enabled = ref.watch(
      musicPlayerProvider.select((s) => s.controlsEnabled),
    );
    final canNext = ref.watch(musicPlayerProvider.select((s) => s.canSkipNext));
    final c = ref.read(musicPlayerProvider.notifier);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: MiniPlayerBar(
        title: title,
        artist: artist,
        status: status,
        isPlaying: showsPause,
        onOpen: () => context.push(AppRoutes.player),
        onTogglePlay: enabled ? c.togglePlayPause : null,
        onNext: canNext ? c.next : null,
        progress: const _MiniProgress(),
      ),
    );
  }

  static String? _miniStatus(PlayerState s) => switch (s.processing) {
    PlayerProcessing.loading || PlayerProcessing.buffering => 'Loading…',
    PlayerProcessing.completed => 'Finished',
    PlayerProcessing.error => 'Couldn’t play',
    _ => s.intent == PlaybackIntent.pause ? 'Paused' : null,
  };
}

/// Thin progress line; only this widget listens to position updates.
class _MiniProgress extends ConsumerWidget {
  const _MiniProgress();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = FocusFlowTokens.of(context);
    final duration = ref.watch(musicPlayerProvider.select((s) => s.duration));
    final position = ref.watch(playerPositionProvider).value ?? Duration.zero;
    final total = duration?.inMilliseconds ?? 0;
    final value = total <= 0
        ? 0.0
        : (position.inMilliseconds / total).clamp(0.0, 1.0);
    return LinearProgressIndicator(
      value: value,
      minHeight: 2,
      color: t.primary,
      backgroundColor: t.divider,
    );
  }
}
