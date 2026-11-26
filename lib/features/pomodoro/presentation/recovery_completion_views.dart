import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_card.dart';
import '../application/session_coordinator.dart';
import '../application/session_state.dart';
import '../domain/session_recovery.dart';
import 'session_text.dart';
import 'widgets/countdown_display.dart';
import 'widgets/countdown_format.dart';
import 'widgets/phase_visual.dart';

/// Shared scrollable frame for the decision screens (portrait preferred,
/// works in any orientation and at 200 % text).
class _DecisionFrame extends StatelessWidget {
  const _DecisionFrame({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final pad = AppLayout.horizontalPaddingFor(MediaQuery.sizeOf(context));
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(pad, AppSpacing.lg, pad, AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

/// Cold-start recovery (PRD §5): Resume or End, nothing plays before a
/// choice. The countdown keeps projecting real elapsed time meanwhile.
class RecoveryView extends ConsumerWidget {
  const RecoveryView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final v = ref.watch(
      sessionCoordinatorProvider.select(
        (s) => (
          assessment: s.recovery,
          phase: s.phase,
          paused: s.isPaused,
          seconds: s.displaySeconds,
          issue: s.issue,
        ),
      ),
    );
    final coordinator = ref.read(sessionCoordinatorProvider.notifier);
    final a = v.assessment;
    if (a == null) return const SizedBox.shrink();

    if (a.kind == RecoveryKind.invalid || v.phase == null) {
      final loadFailed = v.issue?.kind == SessionIssueKind.loadFailed;
      return _DecisionFrame(
        children: [
          Semantics(
            header: true,
            liveRegion: true,
            child: Text(
              loadFailed
                  ? 'Saved session couldn’t be read'
                  : 'Saved session can’t be used',
              style: text.pageTitle,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            loadFailed
                ? (v.issue!.message)
                : 'FocusFlow found a session it can’t read safely, so it '
                      'won’t guess the time left. Ending it removes only this '
                      'session; your settings and music are kept.',
            style: text.body.copyWith(color: t.textSecondary),
          ),
          if (!loadFailed && a.diagnostic != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text('Details: ${a.diagnostic}', style: text.caption),
          ],
          const SizedBox(height: AppSpacing.xl),
          if (loadFailed)
            AppButton(
              label: 'Try again',
              icon: Icons.refresh,
              expand: true,
              onPressed: coordinator.retryRestore,
            )
          else
            AppButton(
              label: 'End session',
              variant: AppButtonVariant.destructive,
              expand: true,
              onPressed: coordinator.endRecovered,
            ),
        ],
      );
    }

    final p = v.phase!;
    final time = formatCountdown(Duration(seconds: v.seconds));
    final message = switch (a.basis) {
      RecoveryTimeBasis.frozen =>
        'Your session is paused: ${phaseVisualOf(p).label}, ${cycleLabel(p)}, '
            '$time left.',
      RecoveryTimeBasis.wallClockEstimate =>
        'FocusFlow was closed and the device restarted, so the time left is '
            'estimated from the device clock and may be off.',
      _ =>
        'FocusFlow was closed by the system. Your session kept time: '
            '${phaseVisualOf(p).label}, ${cycleLabel(p)}.',
    };
    return _DecisionFrame(
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text('Pick up where you left off?', style: text.pageTitle),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(message, style: text.body.copyWith(color: t.textSecondary)),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          'Nothing plays until you choose.',
          style: text.bodyMedium!.copyWith(color: t.textSecondary),
        ),
        const SizedBox(height: AppSpacing.lg),
        AppCard(
          variant: AppCardVariant.raised,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PhaseChip(phase: phaseVisualOf(p), paused: v.paused),
              const SizedBox(height: AppSpacing.xs),
              SizedBox(
                height: 112,
                child: CountdownDisplay(
                  remaining: Duration(seconds: v.seconds),
                  phase: phaseVisualOf(p),
                  paused: v.paused,
                  maxFontSize: 72,
                ),
              ),
            ],
          ),
        ),
        if (v.issue != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            v.issue!.message,
            style: text.bodyMedium!.copyWith(color: t.error),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        AppButton(
          label: v.paused ? 'Return to session' : 'Resume',
          icon: Icons.play_arrow,
          size: AppButtonSize.large,
          expand: true,
          onPressed: coordinator.resumeRecovered,
        ),
        const SizedBox(height: AppSpacing.xs),
        AppButton(
          label: 'End session',
          variant: AppButtonVariant.destructive,
          expand: true,
          onPressed: coordinator.endRecovered,
        ),
      ],
    );
  }
}

/// Completion summary (PRD §4). Acknowledging clears the record.
class CompletionView extends ConsumerWidget {
  const CompletionView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final v = ref.watch(
      sessionCoordinatorProvider.select(
        (s) => (summary: s.summary, issue: s.issue?.message),
      ),
    );
    final s = v.summary;
    if (s == null) return const SizedBox.shrink();
    final actual = switch (s.actualQuality) {
      ElapsedQuality.exact => formatElapsed(s.actualMs!),
      ElapsedQuality.approximate => '≈ ${formatElapsed(s.actualMs!)}',
      ElapsedQuality.unavailable => 'Unavailable',
    };
    final actualNote = switch (s.actualQuality) {
      ElapsedQuality.exact => 'Actual time includes pauses.',
      ElapsedQuality.approximate =>
        'Actual time is estimated from the device clock and includes pauses.',
      ElapsedQuality.unavailable =>
        'Actual time isn’t available because the device clock changed.',
    };
    final stats = [
      ('Focus blocks', '${s.completedFocusBlocks} of ${s.cycles}'),
      ('Cycles', '${s.cycles}'),
      ('Planned', formatMinutes(s.plannedMs ~/ 60000)),
      ('Actual', actual),
    ];
    return _DecisionFrame(
      children: [
        Icon(Icons.check_circle_outline, color: t.primary, size: 40),
        const SizedBox(height: AppSpacing.sm),
        Semantics(
          header: true,
          liveRegion: true,
          child: Text('Session complete', style: text.pageTitle),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Nice work. Every cycle finished.',
          style: text.body.copyWith(color: t.textSecondary),
        ),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final (label, value) in stats)
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 140),
                child: AppCard(
                  semanticLabel: '$label: $value',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: text.labelLarge!.copyWith(
                          color: t.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        value,
                        style: AppTypography.numeric(text.titleLarge!),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          actualNote,
          style: text.bodyMedium!.copyWith(color: t.textSecondary),
        ),
        if (v.issue != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(v.issue!, style: text.bodyMedium!.copyWith(color: t.error)),
        ],
        const SizedBox(height: AppSpacing.xl),
        AppButton(
          label: 'Return to setup',
          size: AppButtonSize.large,
          expand: true,
          onPressed: ref
              .read(sessionCoordinatorProvider.notifier)
              .acknowledgeCompletion,
        ),
      ],
    );
  }
}
