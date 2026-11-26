import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/design/design_system.dart';
import 'countdown_format.dart';
import 'phase_visual.dart';

/// Display-only countdown. It receives the remaining time from its parent
/// and owns no timer, ticker or business state (Phase 4 supplies values).
///
/// * Tabular figures, weight 600, line height 1.0: digits never shift.
/// * Sized to the available space (64–160, smaller only when the space
///   requires it). Not text-scaled: it already fills the space. The font
///   size depends only on the constraints and on MM:SS vs H:MM:SS, so it
///   does not change between ticks.
/// * The warning label ("Break in 5s") sits in a reserved slot, so the
///   layout never jumps when it appears.
/// * Screen readers can query "12 minutes 4 seconds left in Focus"; nothing
///   is announced automatically.
class CountdownDisplay extends StatelessWidget {
  const CountdownDisplay({
    super.key,
    required this.remaining,
    required this.phase,
    this.warningLabel,
    this.paused = false,
    this.maxFontSize = AppSizes.timerMax,
  });

  final Duration remaining;
  final PhaseVisual phase;

  /// e.g. "Break in 5s"; `null` outside the last five seconds.
  final String? warningLabel;
  final bool paused;
  final double maxFontSize;

  /// Approximate advance width of the clock string in em for a tabular
  /// system font; FittedBox below guarantees no clipping either way.
  static double _emWidth(String template) => template.length > 5 ? 3.8 : 2.9;

  static double fontSizeFor(
    BoxConstraints c,
    String template, {
    required double slotHeight,
    double maxFontSize = AppSizes.timerMax,
  }) {
    var size = maxFontSize;
    if (c.hasBoundedWidth) {
      size = math.min(size, c.maxWidth / _emWidth(template));
    }
    if (c.hasBoundedHeight) {
      size = math.min(size, c.maxHeight - slotHeight);
    }
    return math.max(size, 12);
  }

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    // The slot grows with the user's text size but is always reserved.
    final slotHeight = math.max(
      AppSizes.warningSlot,
      MediaQuery.textScalerOf(context).scale(24) + AppSpacing.xs,
    );
    final template = countdownTemplate(remaining);
    final phaseName = paused ? '${phase.label}, paused' : phase.label;

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = fontSizeFor(
          constraints,
          template,
          slotHeight: slotHeight,
          maxFontSize: maxFontSize,
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              label: describeRemaining(remaining, phaseName),
              excludeSemantics: true,
              child: SizedBox(
                height: size,
                width: constraints.hasBoundedWidth
                    ? constraints.maxWidth
                    : null,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    formatCountdown(remaining),
                    maxLines: 1,
                    softWrap: false,
                    textScaler: TextScaler.noScaling,
                    style: AppTypography.timer(size, t.textPrimary),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: slotHeight,
              child: warningLabel == null
                  ? null
                  : Semantics(
                      label: warningLabel,
                      excludeSemantics: true,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.notifications_active_outlined,
                              color: t.warning,
                              size: AppSizes.iconSm,
                            ),
                            const SizedBox(width: AppSpacing.xs - 2),
                            Text(
                              warningLabel!,
                              style: text.titleMedium!.copyWith(
                                color: t.warning,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}
