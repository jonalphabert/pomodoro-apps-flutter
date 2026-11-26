import 'package:material_ui/material_ui.dart';

import '../../../../core/design/design_system.dart';

/// Presentation-only phase identity (icon, word, token colour). Phase 4 maps
/// its domain phase onto this; the design system owns no timer state.
enum PhaseVisual {
  focus('Focus', Icons.center_focus_strong_outlined),
  shortBreak('Break', Icons.coffee_outlined),
  finalBreak('Final break', Icons.flag_outlined),
  complete('Complete', Icons.check_circle_outline);

  const PhaseVisual(this.label, this.icon);

  final String label;
  final IconData icon;

  bool get isBreak => this == shortBreak || this == finalBreak;

  /// Phase colour is for large labels, icons and bars on background.
  Color color(FocusFlowTokens t) => switch (this) {
    PhaseVisual.focus => t.focus,
    PhaseVisual.shortBreak || PhaseVisual.finalBreak => t.breakPhase,
    PhaseVisual.complete => t.primary,
  };
}

/// Icon + word in the phase colour with a 1.5dp (HC 2dp) border, so phase is
/// never conveyed by colour alone. Optional "Paused" badge.
class PhaseChip extends StatelessWidget {
  const PhaseChip({super.key, required this.phase, this.paused = false});

  final PhaseVisual phase;
  final bool paused;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final c = phase.color(t);
    final chip = Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        color: t.background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c, width: t.isHighContrast ? 2 : 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(phase.icon, size: AppSizes.iconSm, color: c),
          const SizedBox(width: AppSpacing.xs - 2),
          Flexible(
            child: Text(
              phase.label,
              style: text.titleSmall!.copyWith(color: c),
            ),
          ),
        ],
      ),
    );
    return Semantics(
      label: paused ? '${phase.label}, paused' : phase.label,
      excludeSemantics: true,
      child: Wrap(
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          chip,
          if (paused)
            Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              decoration: BoxDecoration(
                color: t.surfaceAlt,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: t.outline, width: t.borderWidth),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.pause,
                    size: AppSizes.iconSm,
                    color: t.textPrimary,
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  Text('Paused', style: text.titleSmall),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
