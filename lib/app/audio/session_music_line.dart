import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import '../../features/music/presentation/widgets/music_widgets.dart';
import '../../shared/widgets/app_button.dart';
import 'audio_coordinator.dart';
import 'focus_audio_state.dart';

/// Active-session music line + Pause/Resume music (prototype v0.2 active
/// screen, docs/AUDIO_INTEGRATION.md §10). Lives in the app layer because it
/// joins the session and the player through the AudioCoordinator; the
/// session screen only receives it as a slot.
///
/// Selects [FocusAudioState] only, so timer ticks never rebuild it.
class SessionMusicLine extends ConsumerWidget {
  const SessionMusicLine({super.key});

  /// Accessible name of the disabled button (prototype `btnLabel`).
  static const offLabel = 'Music unavailable during break, cue or pause';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(audioCoordinatorProvider);
    if (s.status == FocusMusicStatus.hidden) return const SizedBox.shrink();
    final line = musicLineText(s);
    final button = _button(ref, s);
    // Secondary captions: why the system paused music, why no cue sound.
    final notes = [?s.systemReason, ?cueIssueText(s.cueIssue)];
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // Announced politely when the music state changes (not per tick).
            Semantics(
              liveRegion: true,
              child: CompactMusicStatus(status: line),
            ),
            ?button,
          ],
        ),
        for (final note in notes) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(note, style: text.labelMedium!.copyWith(color: t.textSecondary)),
        ],
      ],
    );
  }

  Widget? _button(WidgetRef ref, FocusAudioState s) {
    if (s.status == FocusMusicStatus.timerOnly) return null;
    final audio = ref.read(audioCoordinatorProvider.notifier);
    if (s.canResumeMusic) {
      return AppButton(
        label: 'Resume music',
        variant: AppButtonVariant.secondary,
        onPressed: audio.resumeMusic,
      );
    }
    if (s.canPauseMusic) {
      return AppButton(
        label: 'Pause music',
        variant: AppButtonVariant.secondary,
        onPressed: audio.pauseMusic,
      );
    }
    return Semantics(
      label: offLabel,
      button: true,
      enabled: false,
      excludeSemantics: true,
      child: const AppButton(
        label: 'Music off',
        variant: AppButtonVariant.secondary,
        onPressed: null,
      ),
    );
  }
}

/// The music line text for [s] (prototype v0.2 wording). Public for tests.
String musicLineText(FocusAudioState s) {
  final title = s.trackTitle ?? 'Music';
  return switch (s.status) {
    FocusMusicStatus.hidden => '',
    FocusMusicStatus.timerOnly => 'Timer only · no playlist',
    FocusMusicStatus.starting => 'Starting music…',
    FocusMusicStatus.loading => '$title · starting',
    FocusMusicStatus.recoveryPending => '$title · waiting for you',
    FocusMusicStatus.playing => title,
    FocusMusicStatus.pausedForCue => 'Music paused for cue',
    FocusMusicStatus.pausedForBreak => '$title · paused for break',
    FocusMusicStatus.finished => 'Music finished for this session',
    FocusMusicStatus.pausedWithTimer => '$title · paused with timer',
    FocusMusicStatus.pausedByUser => '$title · paused by you',
    FocusMusicStatus.pausedBySystem => '$title · paused by system',
    FocusMusicStatus.unavailable => s.unavailableReason ?? 'No playable tracks',
    FocusMusicStatus.degraded => 'Music muted · audio could not be confirmed',
  };
}

/// Why the countdown sound is not heard; the visual warning always shows.
String? cueIssueText(CueIssue? issue) => switch (issue) {
  null => null,
  CueIssue.assetUnavailable => 'Countdown sound unavailable · visual only',
  CueIssue.blockedBySystem => 'Countdown sound blocked by the system',
  CueIssue.silenceUnconfirmed =>
    'Countdown sound skipped · music could not be paused',
};
