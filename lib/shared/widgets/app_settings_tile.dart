import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';

/// Section heading (20/26 semibold), exposed as a semantic header.
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.only(
      top: AppSpacing.xl,
      bottom: AppSpacing.xs,
    ),
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: text.sectionHeading),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    subtitle!,
                    style: text.labelLarge!.copyWith(
                      color: t.textSecondary,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Groups settings rows on one card with decorative dividers (v0.2 sections).
class AppSettingsGroup extends StatelessWidget {
  const AppSettingsGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: t.cardBorder, width: t.borderWidth),
        boxShadow: t.cardShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                const Divider(indent: AppSpacing.md, endIndent: AppSpacing.md),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// Icon-tile settings row (v0.2): leading icon on a tinted tile, title,
/// subtitle stating the real capability, optional trailing control.
/// At least 56dp tall; text wraps at large scales instead of truncating.
class AppSettingsTile extends StatelessWidget {
  const AppSettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.showChevron = false,
  }) : _switchValue = null,
       _onSwitch = null;

  /// Row with a switch; tapping anywhere toggles. Read as one switch node
  /// whose label is the title.
  const AppSettingsTile.toggle({
    super.key,
    required this.icon,
    required this.title,
    required bool value,
    required ValueChanged<bool>? onChanged,
    this.subtitle,
    this.enabled = true,
  }) : _switchValue = value,
       _onSwitch = onChanged,
       trailing = null,
       onTap = null,
       showChevron = false;

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;
  final bool showChevron;
  final bool? _switchValue;
  final ValueChanged<bool>? _onSwitch;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final isSwitch = _switchValue != null;
    final active = enabled && (isSwitch ? _onSwitch != null : true);

    final Widget? trailingWidget = isSwitch
        ? ExcludeSemantics(
            child: Switch(
              value: _switchValue,
              onChanged: active ? _onSwitch : null,
            ),
          )
        : (trailing ??
              (showChevron
                  ? Icon(
                      Icons.chevron_right,
                      color: t.textSecondary,
                      size: AppSizes.iconMd,
                    )
                  : null));

    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.minRowHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: AppSizes.iconTile,
                height: AppSizes.iconTile,
                decoration: BoxDecoration(
                  color: t.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(
                  icon,
                  size: AppSizes.iconSm,
                  color: active ? t.primary : t.disabledForeground,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: text.bodyLarge!.copyWith(
                      fontWeight: FontWeight.w500,
                      color: active ? t.textPrimary : t.disabledForeground,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: text.labelLarge!.copyWith(
                        color: t.textSecondary,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                ],
              ),
            ),
            if (trailingWidget != null) ...[
              const SizedBox(width: AppSpacing.xs),
              trailingWidget,
            ],
          ],
        ),
      ),
    );

    final VoidCallback? tap = isSwitch
        ? (active ? () => _onSwitch!(!_switchValue) : null)
        : (enabled ? onTap : null);

    final content = tap == null
        ? row
        : Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: tap, child: row),
          );

    // One merged node: title + subtitle as the label, toggle/button state,
    // enabled flag and the row's tap action.
    return MergeSemantics(
      child: Semantics(
        toggled: isSwitch ? _switchValue : null,
        button: !isSwitch && onTap != null,
        enabled: active,
        child: content,
      ),
    );
  }
}
