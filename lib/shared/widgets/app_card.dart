import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';

enum AppCardVariant {
  /// Surface, radius 20, card elevation (none in dark/HC).
  standard,

  /// Surface, radius 28, raised elevation (desk-clock plate, sheets).
  raised,

  /// Primary fill, radius 28 (hero/quick-start style). HC adds an outline.
  hero,
}

/// Consistent surface with token-driven border, radius and elevation.
/// Tappable when [onTap] is set: ripple, keyboard focus ring, and
/// `selected` drawn as a 2dp primary border (callers add a non-colour cue
/// such as a check badge).
class AppCard extends StatefulWidget {
  const AppCard({
    super.key,
    required this.child,
    this.variant = AppCardVariant.standard,
    this.onTap,
    this.selected = false,
    this.padding = const EdgeInsets.all(AppSpacing.card),
    this.semanticLabel,
    this.checked,
  });

  final Widget child;
  final AppCardVariant variant;
  final VoidCallback? onTap;
  final bool selected;
  final EdgeInsetsGeometry padding;

  /// Replaces the children's semantics when set (one node per card).
  final String? semanticLabel;

  /// Non-null for radio-like cards (presets, themes): exposed as a checked
  /// state in a mutually exclusive group. Requires [semanticLabel].
  final bool? checked;

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final hero = widget.variant == AppCardVariant.hero;
    final radius = BorderRadius.circular(
      widget.variant == AppCardVariant.standard
          ? AppRadius.card
          : AppRadius.hero,
    );

    final BoxBorder? border;
    if (widget.selected) {
      border = Border.all(color: t.primary, width: t.isHighContrast ? 3 : 2);
    } else if (hero) {
      border = t.isHighContrast
          ? Border.all(color: t.outline, width: t.borderWidth)
          : null;
    } else {
      border = Border.all(color: t.cardBorder, width: t.borderWidth);
    }

    final decoration = BoxDecoration(
      color: hero ? t.primary : t.surface,
      borderRadius: radius,
      border: border,
      boxShadow: widget.variant == AppCardVariant.standard
          ? t.cardShadow
          : t.raisedShadow,
    );

    Widget content = Padding(padding: widget.padding, child: widget.child);
    if (hero) {
      content = DefaultTextStyle.merge(
        style: TextStyle(color: t.onPrimary),
        child: IconTheme.merge(
          data: IconThemeData(color: t.onPrimary),
          child: content,
        ),
      );
    }

    if (widget.onTap != null) {
      content = Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: radius,
          onFocusChange: (f) => setState(() => _focused = f),
          child: content,
        ),
      );
    }

    Widget card = DecoratedBox(
      decoration: decoration,
      position: DecorationPosition.background,
      child: content,
    );

    if (_focused) {
      card = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: t.focusRing, width: t.focusRingWidth),
        ),
        child: card,
      );
    }

    if (widget.semanticLabel != null) {
      card = Semantics(
        container: true,
        button: widget.onTap != null && widget.checked == null,
        checked: widget.checked,
        inMutuallyExclusiveGroup: widget.checked != null,
        selected: widget.onTap != null && widget.checked == null
            ? widget.selected
            : null,
        focusable: widget.onTap != null,
        label: widget.semanticLabel,
        excludeSemantics: true,
        onTap: widget.onTap,
        child: card,
      );
    }
    return card;
  }
}
