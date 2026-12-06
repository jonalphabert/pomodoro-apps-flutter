import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';

/// Labelled 0–100 % slider row (music volume in Settings and the player).
/// [onChanged] fires while dragging (preview only); [onChangeEnd] once on
/// release (commit/persist). Values are 0..1.
class AppPercentSlider extends StatelessWidget {
  const AppPercentSlider({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.onChangeEnd,
    this.icon,
    this.helper,
  });

  final String label;
  final double value;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;
  final IconData? icon;
  final String? helper;

  static String percent(double v) => '${(v.clamp(0, 1) * 100).round()}%';

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final safe = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: AppSizes.iconMd, color: t.textSecondary),
              const SizedBox(width: AppSpacing.sm),
            ],
            Expanded(child: Text(label, style: text.controlLabel)),
            ExcludeSemantics(
              child: Text(percent(safe), style: text.numericValue),
            ),
          ],
        ),
        Slider(
          value: safe,
          divisions: 100,
          label: percent(safe),
          semanticFormatterCallback: (v) => '$label ${percent(v)}',
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ),
        if (helper != null)
          Text(helper!, style: text.caption.copyWith(color: t.textSecondary)),
      ],
    );
  }
}
