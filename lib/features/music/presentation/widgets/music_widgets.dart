import 'package:material_ui/material_ui.dart';

import '../../../../core/design/design_system.dart';
import '../../../../shared/widgets/app_button.dart';

/// Presentation-only music components (Design_System §4). They take display
/// values and callbacks; no scanning, playback or playlist logic lives here.

/// `null` (unknown length) renders as an en dash, never as a fake 0:00.
String formatTrackDuration(Duration? d) {
  if (d == null) return '–';
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = (s % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sec' : '$m:$sec';
}

/// Title initial on surfaceAlt; stands in for artwork (no BLOBs, no decoding).
class ArtworkPlaceholder extends StatelessWidget {
  const ArtworkPlaceholder({super.key, required this.title, this.size = 48});

  final String title;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final trimmed = title.trim();
    final initial = trimmed.isEmpty
        ? '♪'
        : trimmed.characters.first.toUpperCase();
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: t.surfaceAlt,
          borderRadius: BorderRadius.circular(
            size >= 96 ? AppRadius.hero : AppRadius.sm,
          ),
          border: t.isHighContrast
              ? Border.all(color: t.outline, width: t.borderWidth)
              : null,
        ),
        child: Text(
          initial,
          textScaler: TextScaler.noScaling,
          style: text.titleLarge!.copyWith(
            color: t.primary,
            fontSize: size * 0.42,
          ),
        ),
      ),
    );
  }
}

enum TrackRowStatus { available, nowPlaying, unavailable }

/// Library/playlist row: >= 56dp, title/artist ellipsize visually but the
/// full text stays in semantics; unavailable rows say why in text.
class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.title,
    required this.duration,
    this.artist,
    this.status = TrackRowStatus.available,
    this.unavailableReason,
    this.onTap,
    this.onMore,
  });

  final String title;

  /// `null` → "Unknown artist".
  final String? artist;

  /// `null` = unknown length (shown as a dash, announced as unknown).
  final Duration? duration;
  final TrackRowStatus status;
  final String? unavailableReason;

  /// `null` = the row has no primary action (e.g. no player yet); its
  /// semantics then do not promise playback.
  final VoidCallback? onTap;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final artistLabel = artist ?? 'Unknown artist';
    final unavailable = status == TrackRowStatus.unavailable;
    final playing = status == TrackRowStatus.nowPlaying;
    final dur = formatTrackDuration(duration);
    final spokenDur = duration == null ? 'unknown length' : dur;
    final verb = playing
        ? 'Now playing '
        : onTap != null
        ? 'Play '
        : '';
    final semantic = unavailable
        ? '$title by $artistLabel, unavailable${unavailableReason == null ? '' : ': $unavailableReason'}'
        : '$verb$title by $artistLabel, $spokenDur';

    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: !unavailable && onTap != null,
            label: semantic,
            excludeSemantics: true,
            child: InkWell(
              onTap: unavailable ? null : onTap,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppSizes.minRowHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(
                    children: [
                      ArtworkPlaceholder(title: title, size: 44),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodyLarge!.copyWith(
                                fontWeight: FontWeight.w500,
                                color: playing
                                    ? t.primary
                                    : unavailable
                                    ? t.textSecondary
                                    : t.textPrimary,
                              ),
                            ),
                            Text(
                              unavailable
                                  ? (unavailableReason ?? 'Unavailable')
                                  : artistLabel,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.labelLarge!.copyWith(
                                fontWeight: unavailable
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: unavailable ? t.error : t.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      if (playing)
                        Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.xxs),
                          child: Icon(
                            Icons.graphic_eq,
                            color: t.primary,
                            size: AppSizes.iconSm,
                          ),
                        ),
                      Text(
                        dur,
                        style: AppTypography.numeric(text.labelLarge!)
                            .copyWith(color: t.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (onMore != null)
          AppIconButton(
            icon: Icons.more_vert,
            label: 'More options for $title',
            onPressed: onMore,
          ),
      ],
    );
  }
}

/// Mini-player: two sibling targets (open player area, 48dp play/pause) and
/// no swipe gestures, so nothing conflicts with the navigation bar.
class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({
    super.key,
    required this.title,
    required this.isPlaying,
    required this.onOpen,
    required this.onTogglePlay,
    this.artist,
    this.status,
    this.onNext,
    this.progress,
  });

  final String title;
  final String? artist;

  /// Concise state shown instead of the artist ("Loading…", "Paused").
  final String? status;
  final bool isPlaying;
  final VoidCallback? onOpen;
  final VoidCallback? onTogglePlay;

  /// `null` hides Next (no next entry or no handler).
  final VoidCallback? onNext;

  /// Thin progress line under the row (decorative; excluded from
  /// semantics so position ticks are never announced).
  final Widget? progress;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final bar = DecoratedBox(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: t.cardBorder, width: t.borderWidth),
        boxShadow: t.raisedShadow,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xs,
          AppSpacing.xxs,
          AppSpacing.xxs,
          AppSpacing.xxs,
        ),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: 'Open player: $title',
                excludeSemantics: true,
                child: InkWell(
                  onTap: onOpen,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: AppSizes.minTouchTarget,
                    ),
                    child: Row(
                      children: [
                        ArtworkPlaceholder(title: title, size: 40),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelLarge!.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                status ?? artist ?? 'Unknown artist',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.caption,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (onNext != null)
              AppIconButton(
                icon: Icons.skip_next,
                label: 'Next track',
                onPressed: onNext,
              ),
            AppIconButton(
              icon: isPlaying ? Icons.pause : Icons.play_arrow,
              label: '${isPlaying ? 'Pause' : 'Play'} $title',
              filled: true,
              onPressed: onTogglePlay,
            ),
          ],
        ),
      ),
    );
    final line = progress;
    if (line == null) return bar;
    return Stack(
      children: [
        bar,
        Positioned(
          left: AppRadius.lg,
          right: AppRadius.lg,
          bottom: 1,
          child: ExcludeSemantics(child: line),
        ),
      ],
    );
  }
}

/// Previous / play-pause / next. Disabled controls stay in place.
class PlaybackControls extends StatelessWidget {
  const PlaybackControls({
    super.key,
    required this.isPlaying,
    required this.onPrevious,
    required this.onPlayPause,
    required this.onNext,
  });

  final bool isPlaying;
  final VoidCallback? onPrevious;
  final VoidCallback? onPlayPause;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      AppIconButton(
        icon: Icons.skip_previous,
        label: 'Previous',
        onPressed: onPrevious,
        size: 56,
      ),
      const SizedBox(width: AppSpacing.md),
      AppIconButton(
        icon: isPlaying ? Icons.pause : Icons.play_arrow,
        label: isPlaying ? 'Pause' : 'Play',
        onPressed: onPlayPause,
        filled: true,
        size: 72,
      ),
      const SizedBox(width: AppSpacing.md),
      AppIconButton(
        icon: Icons.skip_next,
        label: 'Next',
        onPressed: onNext,
        size: 56,
      ),
    ],
  );
}

/// Compact music line for the Active screen ("Quiet Hours · paused for cue").
class CompactMusicStatus extends StatelessWidget {
  const CompactMusicStatus({super.key, required this.status, this.title});

  final String? title;

  /// e.g. "playing", "paused for break", "timer only".
  final String status;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final line = title == null ? status : '$title · $status';
    return Semantics(
      label: 'Music: $line',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.music_note, size: AppSizes.iconSm, color: t.textSecondary),
          const SizedBox(width: AppSpacing.xxs),
          Flexible(
            child: Text(
              line,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.labelLarge!.copyWith(
                color: t.textSecondary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
