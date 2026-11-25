import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_number_stepper.dart';
import '../application/session_coordinator.dart';
import '../application/session_state.dart';
import '../application/setup_controller.dart';
import '../domain/pomodoro_config.dart';
import 'session_text.dart';
import 'widgets/preset_card.dart';

/// Pomodoro setup (PRD §3, AC01). Portrait preferred via the shell.
///
/// Start never navigates by itself: the route guard opens the session only
/// after the coordinator committed it (durable first).
class FocusSetupScreen extends ConsumerWidget {
  const FocusSetupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final draft = ref.watch(setupControllerProvider);
    final setup = ref.read(setupControllerProvider.notifier);
    final validation = draft.validation;
    final config = validation.config;
    final errors = validation.errors;
    final session = ref.watch(
      sessionCoordinatorProvider.select(
        (s) => (
          starting: s.starting,
          blocked: s.cleanupBlocked,
          error: s.issue?.kind == SessionIssueKind.startFailed
              ? s.issue!.message
              : null,
        ),
      ),
    );
    final pad = AppLayout.horizontalPaddingFor(MediaQuery.sizeOf(context));

    final String? disabledReason = session.blocked
        ? 'A previous session still needs cleanup. Restart FocusFlow to retry.'
        : config == null
        ? 'Fix the highlighted values to start.'
        : null;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AppContentWidth(
          // Short, fixed content: a plain scroll view keeps every field
          // built (form state, screen-reader traversal) at any text size.
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              pad,
              AppSpacing.md,
              pad,
              AppSpacing.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text('Focus', style: text.pageTitle),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  'Choose a rhythm, then start.',
                  style: text.body.copyWith(color: t.textSecondary),
                ),
                const SizedBox(height: AppSpacing.lg),
                _PresetRow(draft: draft, onSelect: setup.selectPreset),
                if (draft.preset == SessionPreset.custom) ...[
                  const SizedBox(height: AppSpacing.lg),
                  AppNumberStepper(
                    label: 'Focus minutes',
                    unit: 'minutes',
                    value: draft.customFocusMinutes,
                    min: PomodoroRules.focusMinMinutes,
                    max: PomodoroRules.focusMaxMinutes,
                    errorText: errors[SetupField.focus],
                    onChanged: setup.setCustomFocus,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppNumberStepper(
                    label: 'Break minutes',
                    unit: 'minutes',
                    value: draft.customBreakMinutes,
                    min: PomodoroRules.breakMinMinutes,
                    max: PomodoroRules.breakMaxMinutes,
                    errorText: errors[SetupField.breakDuration],
                    onChanged: setup.setCustomBreak,
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                AppNumberStepper(
                  label: 'Repeats',
                  unit: 'cycles',
                  value: draft.cycles,
                  min: PomodoroRules.cyclesMin,
                  max: PomodoroRules.cyclesMax,
                  errorText: errors[SetupField.cycles],
                  helperText: 'One cycle = focus + break',
                  onChanged: setup.setCycles,
                ),
                const SizedBox(height: AppSpacing.lg),
                _Summary(config: config),
                const SizedBox(height: AppSpacing.sm),
                const _TimerOnlyNote(),
                if (session.error != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  _ErrorNote(message: session.error!),
                ],
              ],
            ),
          ),
        ),
      ),
      // Sticky Start above the floating nav. heightFactor 1: the bar sizes to
      // its content instead of filling the screen.
      bottomNavigationBar: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSizes.maxContentWidth),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              pad,
              AppSpacing.xs,
              pad,
              AppSpacing.sm,
            ),
            child: AppButton(
              label: 'Start focus',
              icon: Icons.play_arrow,
              size: AppButtonSize.large,
              expand: true,
              loading: session.starting,
              disabledReason: disabledReason,
              onPressed: disabledReason == null
                  ? () => ref.read(setupControllerProvider.notifier).start()
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _PresetRow extends StatelessWidget {
  const _PresetRow({required this.draft, required this.onSelect});

  final SetupDraft draft;
  final ValueChanged<SessionPreset> onSelect;

  @override
  Widget build(BuildContext context) {
    String dash(int? v) => v?.toString() ?? '–';
    final f = draft.customFocusMinutes;
    final b = draft.customBreakMinutes;
    final cards = [
      PresetCard(
        title: 'Classic',
        value: '25/5',
        caption: 'min · focus/break',
        semanticLabel: 'Classic, 25 minutes focus, 5 minutes break',
        selected: draft.preset == SessionPreset.classic,
        onTap: () => onSelect(SessionPreset.classic),
      ),
      PresetCard(
        title: 'Deep Focus',
        value: '50/10',
        caption: 'min · focus/break',
        semanticLabel: 'Deep Focus, 50 minutes focus, 10 minutes break',
        selected: draft.preset == SessionPreset.deep,
        onTap: () => onSelect(SessionPreset.deep),
      ),
      PresetCard(
        title: 'Custom',
        value: '${dash(f)}/${dash(b)}',
        caption: 'min · your own',
        semanticLabel: f != null && b != null
            ? 'Custom, $f minutes focus, $b minutes break'
            : 'Custom durations',
        selected: draft.preset == SessionPreset.custom,
        onTap: () => onSelect(SessionPreset.custom),
      ),
    ];
    return Semantics(
      label: 'Preset',
      container: true,
      explicitChildNodes: true,
      child: LayoutBuilder(
        builder: (context, c) {
          final cols = AppLayout.gridColumns(
            context,
            availableWidth: c.maxWidth,
            minTileWidth: 96,
          );
          if (cols < 3) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final card in cards) ...[
                  card,
                  if (card != cards.last) const SizedBox(height: AppSpacing.xs),
                ],
              ],
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final card in cards) ...[
                  Expanded(child: card),
                  if (card != cards.last) const SizedBox(width: AppSpacing.xs),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.config});
  final PomodoroConfig? config;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final c = config;
    final title = c == null
        ? 'Total unavailable'
        : '${formatMinutes(c.totalMinutes)} total';
    final detail = c == null
        ? 'Enter valid durations to see the session length.'
        : '${c.cycles} ${c.cycles == 1 ? 'cycle' : 'cycles'} · '
              '${formatMinutes(c.totalFocusMinutes)} focus · final break '
              'included';
    return Semantics(
      container: true,
      liveRegion: false,
      child: AppCard(
        variant: AppCardVariant.standard,
        child: Row(
          children: [
            Icon(Icons.schedule, color: t.primary, size: AppSizes.iconMd),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.numeric(text.titleMedium!)),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    detail,
                    style: text.bodyMedium!.copyWith(color: t.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Truthful status of deferred features: no toggles, no permission prompts.
class _TimerOnlyNote extends StatelessWidget {
  const _TimerOnlyNote();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.music_off_outlined,
              color: t.textSecondary,
              size: AppSizes.iconSm,
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                'Timer only. Focus music, sound cues and Do Not Disturb '
                'arrive in later updates.',
                style: text.bodyMedium!.copyWith(color: t.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorNote extends StatelessWidget {
  const _ErrorNote({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: t.error, size: AppSizes.iconSm),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: text.bodyMedium!.copyWith(color: t.error),
            ),
          ),
        ],
      ),
    );
  }
}
