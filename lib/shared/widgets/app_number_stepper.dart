import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import 'app_text_field.dart';
import 'dashed_border.dart';

/// Minus / numeric field / plus. Presentation only: it reports what the user
/// typed or stepped to and shows the [errorText] the parent computed. Domain
/// validation (e.g. focus 1–180 min) stays with the caller.
///
/// Buttons are 48 × 48 and become dashed + disabled at [min] / [max].
class AppNumberStepper extends StatefulWidget {
  const AppNumberStepper({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.unit,
    this.errorText,
    this.helperText,
    this.enabled = true,
  });

  final String label;

  /// Current value; `null` when the field holds no valid integer.
  final int? value;
  final int min;
  final int max;

  /// Called with the parsed value, or `null` for empty/non-integer input.
  final ValueChanged<int?> onChanged;

  /// Plural unit used in accessible names ("minutes").
  final String? unit;
  final String? errorText;
  final String? helperText;
  final bool enabled;

  @override
  State<AppNumberStepper> createState() => _AppNumberStepperState();
}

class _AppNumberStepperState extends State<AppNumberStepper> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value?.toString() ?? '',
  );
  final FocusNode _focus = FocusNode();

  @override
  void didUpdateWidget(AppNumberStepper old) {
    super.didUpdateWidget(old);
    // Sync external changes (stepping, presets) without fighting typing.
    final external = widget.value?.toString() ?? '';
    if (!_focus.hasFocus && _controller.text != external) {
      _controller.text = external;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _step(int delta) {
    final base = widget.value ?? widget.min;
    final next = (base + delta).clamp(widget.min, widget.max);
    _controller.text = '$next';
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    final canDec = widget.enabled && (v == null || v > widget.min);
    final canInc = widget.enabled && (v == null || v < widget.max);
    final unit = widget.unit == null ? '' : ' ${widget.unit}';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StepButton(
          icon: Icons.remove,
          label: 'Decrease ${widget.label.toLowerCase()}',
          onPressed: canDec ? () => _step(-1) : null,
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: AppTextField(
            label: widget.label,
            controller: _controller,
            focusNode: _focus,
            enabled: widget.enabled,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 4,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            helperText:
                widget.helperText ?? 'Allowed ${widget.min}–${widget.max}$unit',
            errorText: widget.errorText,
            onChanged: (s) => widget.onChanged(int.tryParse(s)),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        _StepButton(
          icon: Icons.add,
          label: 'Increase ${widget.label.toLowerCase()}',
          onPressed: canInc ? () => _step(1) : null,
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final enabled = onPressed != null;
    final button = IconButton(
      onPressed: onPressed,
      tooltip: label,
      icon: Icon(icon),
      style: IconButton.styleFrom(
        fixedSize: const Size.square(AppSizes.minTouchTarget),
        backgroundColor: t.surface,
        disabledBackgroundColor: t.disabledFill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          side: enabled
              ? BorderSide(color: t.outline, width: t.borderWidth)
              : BorderSide.none,
        ),
      ),
    );
    if (enabled) return button;
    return CustomPaint(
      foregroundPainter: DashedBorderPainter(
        color: t.disabledOutline,
        radius: AppRadius.sm,
        dash: 4,
        gap: 3,
      ),
      child: button,
    );
  }
}
