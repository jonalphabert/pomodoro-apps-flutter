import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/design/design_system.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_percent_slider.dart';
import '../../../shared/widgets/app_state_views.dart';
import '../application/music_player_controller.dart';
import '../domain/playback_queue.dart';
import '../domain/playback_state.dart';
import 'music_sheets.dart';
import 'queue_sheet.dart';
import 'widgets/music_widgets.dart';

/// Full player (Design_System §4, prototype v0.2 "Full player"). Opening it
/// never starts playback; leaving it never stops playback. Each section
/// selects only the fields it shows; position ticks rebuild the seek bar
/// alone.
class PlayerScreen extends ConsumerWidget {
  const PlayerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasQueue = ref.watch(musicPlayerProvider.select((s) => s.hasQueue));
    return Scaffold(
      body: SafeArea(
        child: hasQueue
            ? const _PlayerBody()
            : AppEmptyState(
                icon: Icons.music_note_outlined,
                title: 'Nothing playing',
                message: 'Choose a song or a playlist in Music to start.',
                actionLabel: 'Go to Music',
                onAction: () => context.go(AppRoutes.music),
              ),
      ),
    );
  }
}

void _closePlayer(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(AppRoutes.music);
  }
}

class _PlayerBody extends StatelessWidget {
  const _PlayerBody();

  @override
  Widget build(BuildContext context) {
    final pad = AppLayout.screenPadding(context);
    return LayoutBuilder(
      builder: (context, c) {
        final landscape = c.maxWidth > c.maxHeight && c.maxWidth >= 560;
        const controls = [
          _IssueBanner(),
          _TitleBlock(),
          SizedBox(height: AppSpacing.md),
          _SeekBar(),
          SizedBox(height: AppSpacing.sm),
          _Transport(),
          SizedBox(height: AppSpacing.md),
          _ModeToggles(),
          SizedBox(height: AppSpacing.lg),
          _VolumeRow(),
          SizedBox(height: AppSpacing.sm),
          _StopRow(),
        ];
        if (landscape) {
          final art = (c.maxHeight - 2 * AppSpacing.xl).clamp(120.0, 320.0);
          return Column(
            children: [
              Padding(padding: pad.copyWith(bottom: 0), child: const _Header()),
              Expanded(
                child: Row(
                  children: [
                    Padding(
                      padding: pad,
                      child: _Artwork(size: art),
                    ),
                    Expanded(
                      child: ListView(
                        padding: pad.copyWith(left: 0),
                        children: controls,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        }
        final art = (c.maxWidth - pad.horizontal).clamp(120.0, 300.0);
        return AppContentWidth(
          child: ListView(
            padding: pad,
            children: [
              const _Header(),
              const SizedBox(height: AppSpacing.md),
              Center(child: _Artwork(size: art)),
              const SizedBox(height: AppSpacing.lg),
              ...controls,
            ],
          ),
        );
      },
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final source = ref.watch(musicPlayerProvider.select((s) => s.sourceLabel));
    return Row(
      children: [
        AppIconButton(
          icon: Icons.keyboard_arrow_down,
          label: 'Close player',
          onPressed: () => _closePlayer(context),
        ),
        Expanded(
          child: Column(
            children: [
              Semantics(
                header: true,
                child: Text('Now playing', style: text.controlLabel),
              ),
              if (source != null)
                Text(
                  source,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.caption.copyWith(color: t.textSecondary),
                ),
            ],
          ),
        ),
        AppIconButton(
          icon: Icons.queue_music,
          label: 'Open queue',
          onPressed: () =>
              showAdaptiveMusicSheet<void>(context, const QueueSheet()),
        ),
      ],
    );
  }
}

class _Artwork extends ConsumerWidget {
  const _Artwork({required this.size});
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = ref.watch(
      musicPlayerProvider.select((s) => s.currentTrack?.title ?? ''),
    );
    // Deterministic placeholder; no artwork decoding or network (MVP).
    return ArtworkPlaceholder(title: title, size: size);
  }
}

class _IssueBanner extends ConsumerWidget {
  const _IssueBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final issue = ref.watch(musicPlayerProvider.select((s) => s.issue));
    if (issue == null) return const SizedBox.shrink();
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final controller = ref.read(musicPlayerProvider.notifier);
    final severe =
        issue.kind == PlaybackIssueKind.allUnavailable ||
        issue.kind == PlaybackIssueKind.permissionOff ||
        issue.kind == PlaybackIssueKind.stopUnconfirmed ||
        issue.kind == PlaybackIssueKind.engineFailed;
    final retry =
        issue.kind == PlaybackIssueKind.allUnavailable ||
        issue.kind == PlaybackIssueKind.permissionOff;
    final dismissible = issue.kind != PlaybackIssueKind.stopUnconfirmed;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Semantics(
        liveRegion: true,
        container: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: t.surfaceAlt,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: severe ? t.error : t.warning,
              width: t.borderWidth,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.xxs,
              AppSpacing.xs,
            ),
            child: Row(
              children: [
                Icon(
                  severe ? Icons.error_outline : Icons.info_outline,
                  color: severe ? t.error : t.warning,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    issue.message,
                    style: text.body.copyWith(color: t.textPrimary),
                  ),
                ),
                if (retry)
                  TextButton(
                    onPressed: controller.play,
                    child: const Text('Try again'),
                  ),
                if (dismissible)
                  AppIconButton(
                    icon: Icons.close,
                    label: 'Dismiss message',
                    onPressed: controller.dismissIssue,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String? playerStatusText(PlayerState s) {
  if (s.blockedBySession) return 'Unavailable during a focus session';
  return switch (s.processing) {
    PlayerProcessing.loading => 'Loading…',
    PlayerProcessing.buffering => 'Buffering…',
    PlayerProcessing.completed => 'Finished',
    PlayerProcessing.error => 'Couldn’t play',
    PlayerProcessing.idle || PlayerProcessing.ready =>
      s.intent == PlaybackIntent.pause ? 'Paused' : null,
  };
}

class _TitleBlock extends ConsumerWidget {
  const _TitleBlock();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final title = ref.watch(
      musicPlayerProvider.select((s) => s.currentTrack?.title),
    );
    final artist = ref.watch(
      musicPlayerProvider.select((s) => s.currentTrack?.artist),
    );
    final status = ref.watch(musicPlayerProvider.select(playerStatusText));
    return Column(
      children: [
        Text(
          title ?? 'Loading…',
          textAlign: TextAlign.center,
          style: text.sectionHeading,
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          artist ?? 'Unknown artist',
          textAlign: TextAlign.center,
          style: text.body.copyWith(color: t.textSecondary),
        ),
        // Reserved slot: status changes never shift the controls, and they
        // are announced once (not every position tick).
        SizedBox(
          height: AppSizes.warningSlot,
          child: Center(
            child: Semantics(
              liveRegion: true,
              child: Text(
                status ?? '',
                style: text.caption.copyWith(color: t.textSecondary),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Seek slider with a local drag preview. Position updates never override
/// an active drag; a track change discards a stale preview; unknown
/// duration disables seeking.
class _SeekBar extends ConsumerStatefulWidget {
  const _SeekBar();

  @override
  ConsumerState<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends ConsumerState<_SeekBar> {
  double? _dragMs;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    ref.listen(
      musicPlayerProvider.select(
        (s) => (s.queue?.revision, s.queue?.current.entryId),
      ),
      (_, _) {
        if (_dragMs != null) setState(() => _dragMs = null);
      },
    );
    final duration = ref.watch(musicPlayerProvider.select((s) => s.duration));
    final canSeek = ref.watch(
      musicPlayerProvider.select((s) => s.canSeek && s.controlsEnabled),
    );
    final position = ref.watch(playerPositionProvider).value ?? Duration.zero;
    final totalMs = duration?.inMilliseconds.toDouble();
    final shownMs =
        _dragMs ??
        (totalMs == null
            ? 0.0
            : position.inMilliseconds.toDouble().clamp(0.0, totalMs));
    final elapsed = Duration(milliseconds: shownMs.round());
    final elapsedText = formatTrackDuration(elapsed);
    final totalText = formatTrackDuration(duration);
    final enabled = canSeek && totalMs != null && totalMs > 0;
    return Column(
      children: [
        Slider(
          value: enabled ? shownMs : 0,
          max: enabled ? totalMs : 1,
          semanticFormatterCallback: (_) => duration == null
              ? 'Seek unavailable, unknown length'
              : '$elapsedText of $totalText',
          onChangeStart: enabled ? (v) => setState(() => _dragMs = v) : null,
          onChanged: enabled ? (v) => setState(() => _dragMs = v) : null,
          onChangeEnd: enabled
              ? (v) {
                  ref
                      .read(musicPlayerProvider.notifier)
                      .seek(Duration(milliseconds: v.round()));
                  setState(() => _dragMs = null);
                }
              : null,
        ),
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(elapsedText, style: text.numericValue),
                Text(totalText, style: text.numericValue),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Transport extends ConsumerWidget {
  const _Transport();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showsPause = ref.watch(
      musicPlayerProvider.select((s) => s.showsPause),
    );
    final enabled = ref.watch(
      musicPlayerProvider.select((s) => s.controlsEnabled),
    );
    final canNext = ref.watch(musicPlayerProvider.select((s) => s.canSkipNext));
    final canPrev = ref.watch(
      musicPlayerProvider.select((s) => s.canSkipPrevious),
    );
    final c = ref.read(musicPlayerProvider.notifier);
    return PlaybackControls(
      isPlaying: showsPause,
      onPrevious: canPrev ? c.previous : null,
      onPlayPause: enabled ? c.togglePlayPause : null,
      onNext: canNext ? c.next : null,
    );
  }
}

class _ModeToggles extends ConsumerWidget {
  const _ModeToggles();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shuffle = ref.watch(musicPlayerProvider.select((s) => s.shuffle));
    final repeat = ref.watch(musicPlayerProvider.select((s) => s.repeat));
    final c = ref.read(musicPlayerProvider.notifier);
    final repeatLabel = switch (repeat) {
      PlaybackRepeat.off => 'off',
      PlaybackRepeat.all => 'all',
      PlaybackRepeat.one => 'one',
    };
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        _TogglePill(
          icon: Icons.shuffle,
          label: 'Shuffle ${shuffle ? 'on' : 'off'}',
          selected: shuffle,
          semanticsLabel: 'Shuffle',
          onPressed: () => c.setShuffle(!shuffle),
        ),
        _TogglePill(
          icon: repeat == PlaybackRepeat.one ? Icons.repeat_one : Icons.repeat,
          label: 'Repeat $repeatLabel',
          selected: repeat != PlaybackRepeat.off,
          semanticsLabel: 'Repeat: $repeatLabel. Change',
          onPressed: c.cycleRepeat,
        ),
      ],
    );
  }
}

/// Pill toggle: the state is in the text ("Shuffle on"), not colour only.
class _TogglePill extends StatelessWidget {
  const _TogglePill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.semanticsLabel,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final String semanticsLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    return Semantics(
      button: true,
      toggled: selected,
      label: semanticsLabel,
      excludeSemantics: true,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: AppSizes.iconSm),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(AppSizes.minTouchTarget, 44),
          foregroundColor: selected ? t.onPrimary : t.textPrimary,
          backgroundColor: selected ? t.primary : t.surface,
          side: BorderSide(
            color: selected ? t.primary : t.cardBorder,
            width: t.borderWidth,
          ),
          shape: const StadiumBorder(),
        ),
      ),
    );
  }
}

class _VolumeRow extends ConsumerWidget {
  const _VolumeRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gain = ref.watch(musicPlayerProvider.select((s) => s.gain));
    final c = ref.read(musicPlayerProvider.notifier);
    return AppPercentSlider(
      label: 'Music volume',
      icon: Icons.volume_up_outlined,
      value: gain,
      onChanged: c.previewGain,
      onChangeEnd: c.commitGain,
    );
  }
}

class _StopRow extends ConsumerWidget {
  const _StopRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
    child: AppButton(
      label: 'Stop and clear queue',
      icon: Icons.stop,
      variant: AppButtonVariant.secondary,
      onPressed: () {
        ref.read(musicPlayerProvider.notifier).stop();
        _closePlayer(context);
      },
    ),
  );
}
