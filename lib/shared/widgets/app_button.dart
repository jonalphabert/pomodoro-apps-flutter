import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import 'dashed_border.dart';

enum AppButtonVariant {
  /// Filled primary: the single main action (Start focus, Resume).
  primary,

  /// Outlined: secondary actions (Cancel, Keep going).
  secondary,

  /// Outlined in error colour: Stop, Delete. Confirm before acting.
  destructive,

  /// Text-only: low-emphasis actions.
  tertiary,
}

enum AppButtonSize {
  /// 48dp, the minimum touch target.
  regular(AppSizes.minTouchTarget),

  /// 56dp call-to-action.
  large(AppSizes.ctaHeight);

  const AppButtonSize(this.height);
  final double height;
}

/// Pill button with the FocusFlow states: default, pressed, focused (outer
/// ring from the theme), disabled (dashed outline + visible reason, never
/// opacity alone) and loading (locked against repeated taps).
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.regular,
    this.icon,
    this.loading = false,
    this.disabledReason,
    this.expand = false,
  });

  final String label;

  /// `null` disables the button.
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final IconData? icon;

  /// Shows progress and ignores taps (prevents double submission).
  final bool loading;

  /// Shown under a disabled button and read by screen readers.
  final String? disabledReason;

  /// Fill the available width.
  final bool expand;

  bool get _disabled => onPressed == null && !loading;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final labelStyle = size == AppButtonSize.large
        ? text.titleMedium
        : text.labelLarge;
    final minimum = Size(
      expand ? double.infinity : AppSizes.minTouchTarget,
      size.height,
    );

    final fg = switch (variant) {
      AppButtonVariant.primary => t.onPrimary,
      AppButtonVariant.destructive => t.error,
      _ => t.primary,
    };

    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          SizedBox.square(
            dimension: AppSizes.iconSm,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: fg),
          )
        else if (icon != null)
          Icon(icon, size: AppSizes.iconSm),
        if (loading || icon != null) const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(label, textAlign: TextAlign.center, softWrap: true),
        ),
      ],
    );

    // Loading keeps the enabled colours but drops the callback.
    final callback = loading ? null : onPressed;
    var style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(minimum),
      textStyle: WidgetStatePropertyAll(labelStyle),
    );
    if (loading) {
      style = style.copyWith(
        backgroundColor: WidgetStatePropertyAll(
          variant == AppButtonVariant.primary ? t.primary : Colors.transparent,
        ),
        foregroundColor: WidgetStatePropertyAll(fg),
      );
    }
    if (variant == AppButtonVariant.destructive) {
      style = style.copyWith(
        foregroundColor: WidgetStatePropertyAll(
          _disabled ? t.disabledForeground : t.error,
        ),
        iconColor: WidgetStatePropertyAll(
          _disabled ? t.disabledForeground : t.error,
        ),
        side: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.focused)
              ? BorderSide(
                  color: t.focusRing,
                  width: t.focusRingWidth,
                  strokeAlign: BorderSide.strokeAlignOutside,
                )
              : BorderSide(color: t.error, width: t.borderWidth),
        ),
      );
    }
    if (_disabled) {
      // The dashed outline replaces any solid side.
      style = style.copyWith(
        side: const WidgetStatePropertyAll(BorderSide.none),
        backgroundColor: WidgetStatePropertyAll(t.disabledFill),
      );
    }

    Widget button = switch (variant) {
      AppButtonVariant.primary => FilledButton(
        onPressed: callback,
        style: style,
        child: content,
      ),
      AppButtonVariant.secondary || AppButtonVariant.destructive =>
        OutlinedButton(onPressed: callback, style: style, child: content),
      AppButtonVariant.tertiary => TextButton(
        onPressed: callback,
        style: style,
        child: content,
      ),
    };

    if (_disabled) {
      button = CustomPaint(
        foregroundPainter: DashedBorderPainter(
          color: t.disabledOutline,
          radius: size.height / 2,
          width: 2,
        ),
        child: button,
      );
    }

    // Merged into the button's own node: loading is announced, and the
    // reason is read with a disabled button.
    button = MergeSemantics(
      child: Semantics(
        enabled: onPressed != null && !loading,
        value: loading ? 'In progress' : null,
        hint: _disabled ? disabledReason : null,
        child: button,
      ),
    );

    if (_disabled && disabledReason != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: expand
            ? CrossAxisAlignment.stretch
            : CrossAxisAlignment.start,
        children: [
          button,
          const SizedBox(height: AppSpacing.xs),
          ExcludeSemantics(
            child: Text(
              disabledReason!,
              style: text.labelLarge!.copyWith(
                color: t.textSecondary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ],
      );
    }
    return button;
  }
}

/// Icon-only control. A label is mandatory: it becomes the tooltip and the
/// accessible name. Always at least 48 × 48.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.filled = false,
    this.selected,
    this.size = AppSizes.minTouchTarget,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  /// Primary-filled circular variant (play/pause).
  final bool filled;

  /// Non-null for toggle buttons (shuffle, repeat).
  final bool? selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final style = filled
        ? IconButton.styleFrom(
            backgroundColor: t.primary,
            foregroundColor: t.onPrimary,
            disabledBackgroundColor: t.disabledFill,
            disabledForegroundColor: t.disabledForeground,
            minimumSize: Size.square(size),
          )
        : IconButton.styleFrom(
            minimumSize: Size.square(size),
            foregroundColor: selected == true ? t.primary : null,
            backgroundColor: selected == true ? t.surfaceAlt : null,
          );
    return IconButton(
      onPressed: onPressed,
      tooltip: label,
      isSelected: selected,
      style: style,
      iconSize: size >= 64 ? 32 : AppSizes.iconMd,
      icon: Icon(icon),
    );
  }
}
