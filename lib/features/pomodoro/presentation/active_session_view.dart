import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../shared/widgets/app_button.dart';
import '../application/session_coordinator.dart';
import '../application/session_state.dart';
import '../domain/session_config.dart';
import '../domain/session_snapshot.dart';
import 'session_text.dart';
import 'widgets/active_session_layout.dart';
import 'widgets/countdown_display.dart';
import 'widgets/phase_visual.dart';
import 'widgets/session_progress.dart';

/// Active Focus (PRD §4). Each slot selects only what it shows, so a tick
/// rebuilds the clock, the bar and the cycle markers, never the controls or
/// the whole screen. No animation runs per tick.
class ActiveSessionView extends StatelessWidget {
  const ActiveSessionView({super.key, required this.onStop, this.musicStatus});

  /// Opens the Stop confirmation (owned by the session screen).
  final VoidCallback onStop;

  /// Session music line, injected by the app layer (Phase 7 audio
  /// coordinator); this feature never reads the player directly.
  final Widget? musicStatus;

  @override
  Widget build(BuildContext context) => ActiveSessionLayout(
    phase: const _PhaseSlot(),
    clock: const _ClockSlot(),
    progress: const _ProgressSlot(),
    info: const _InfoSlot(),
    controls: _ControlsSlot(onStop: onStop),
    musicStatus: musicStatus,
  );
}

class _PhaseSlot extends ConsumerWidget {
  const _PhaseSlot();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(
      sessionCoordinatorProvider.select(
        (s) => (phase: s.phase, paused: s.isPaused),
      ),
    );
    final p = v.phase;
    if (p == null) return const SizedBox.shrink();
    // Live region: TalkBack announces the phase once when it changes (and on
    // pause/resume), never every second.
    return Semantics(
      liveRegion: true,
      label: phaseAnnouncement(p, paused: v.paused),
      child: ExcludeSemantics(
        child: PhaseChip(phase: phaseVisualOf(p), paused: v.paused),
      ),
    );
  }
}

class _ClockSlot extends ConsumerWidget {
  const _ClockSlot();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(
      sessionCoordinatorProvider.select(
        (s) => (
          seconds: s.displaySeconds,
          phase: s.phase,
          paused: s.isPaused,
          warning: s.isWarning,
        ),
      ),
    );
    final p = v.phase;
    if (p == null) return const SizedBox.shrink();
    return CountdownDisplay(
      remaining: Duration(seconds: v.seconds),
      phase: phaseVisualOf(p),
      paused: v.paused,
      warningLabel: v.warning ? warningLabel(p, v.seconds) : null,
    );
  }
}

/// Segments are derived from the immutable config once per session.
final _segmentsProvider = Provider.autoDispose
    .family<List<SessionSegment>, SessionConfig>(
      (ref, c) => [
        for (var i = 0; i < c.phaseCount; i++)
          SessionSegment(
            phaseVisualOf(PhaseInfo.of(c, i)),
            Duration(milliseconds: c.phaseDurationMs(i)),
          ),
      ],
    );

double _phaseProgress(SessionState s) {
  final p = s.phase;
  if (p == null) return 1;
  final done = 1 - s.remainingMs / p.durationMs;
  // Quantised to 0.1 % so equal values do not rebuild the painter.
  return (done.clamp(0.0, 1.0) * 1000).round() / 1000;
}

class _ProgressSlot extends ConsumerWidget {
  const _ProgressSlot();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(
      sessionCoordinatorProvider.select(
        (s) => (
          config: s.snapshot?.config,
          ordinal: s.snapshot?.phaseOrdinal,
          progress: _phaseProgress(s),
          warning: s.isWarning,
        ),
      ),
    );
    if (v.config == null) return const SizedBox.shrink();
    return SessionBar(
      segments: ref.watch(_segmentsProvider(v.config!)),
      currentIndex: v.ordinal!,
      currentProgress: v.progress,
      warning: v.warning,
    );
  }
}

class _InfoSlot extends ConsumerWidget {
  const _InfoSlot();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(
      sessionCoordinatorProvider.select((s) {
        final p = s.phase;
        final c = s.snapshot?.config;
        if (p == null || c == null) return null;
        final cycleMs = c.focusMs + c.breakMs;
        final into = p.kind == PhaseKind.focus
            ? p.durationMs - s.remainingMs
            : c.focusMs + p.durationMs - s.remainingMs;
        return (
          phase: p,
          config: c,
          cycleProgress: ((into / cycleMs).clamp(0.0, 1.0) * 100).round() / 100,
        );
      }),
    );
    if (v == null) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(cycleLabel(v.phase), style: text.titleMedium),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          nextLabel(v.config, v.phase),
          style: text.bodyMedium!.copyWith(color: t.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xs),
        CycleMarkers(
          total: v.config.cycles,
          completed: v.phase.cycleIndex,
          currentProgress: v.cycleProgress,
        ),
      ],
    );
  }
}

class _ControlsSlot extends ConsumerWidget {
  const _ControlsSlot({required this.onStop});
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(
      sessionCoordinatorProvider.select(
        (s) =>
            (paused: s.isPaused, unsaved: s.unsaved, issue: s.issue?.message),
      ),
    );
    final coordinator = ref.read(sessionCoordinatorProvider.notifier);
    final controls = SessionControls(
      paused: v.paused,
      onPauseResume: v.paused ? coordinator.resume : coordinator.pause,
      onStop: onStop,
    );
    if (v.issue == null) return controls;
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Semantics(
          liveRegion: true,
          container: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              v.issue!,
              style: text.bodyMedium!.copyWith(color: t.error),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          alignment: WrapAlignment.end,
          children: [
            if (v.unsaved)
              AppButton(
                label: 'Retry saving',
                icon: Icons.refresh,
                variant: AppButtonVariant.secondary,
                onPressed: coordinator.retrySave,
              )
            else
              AppButton(
                label: 'Dismiss',
                variant: AppButtonVariant.tertiary,
                onPressed: coordinator.dismissIssue,
              ),
            controls,
          ],
        ),
      ],
    );
  }
}
