import 'package:material_ui/material_ui.dart';

import '../../../../core/design/design_system.dart';
import '../../../../shared/widgets/app_card.dart';

/// Preset card (v0.2): radius 20, large tabular "25/5". Selected = 2dp
/// primary border + primary title + filled check badge, so selection never
/// relies on colour alone. Read as one radio-like node.
class PresetCard extends StatelessWidget {
  const PresetCard({
    super.key,
    required this.title,
    required this.value,
    required this.caption,
    required this.semanticLabel,
    required this.selected,
    required this.onTap,
  });

  final String title;

  /// e.g. "25/5".
  final String value;

  /// e.g. "min · focus/break".
  final String caption;

  /// e.g. "Classic, 25 minutes focus, 5 minutes break".
  final String semanticLabel;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    return AppCard(
      onTap: onTap,
      selected: selected,
      checked: selected,
      semanticLabel: semanticLabel,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.md,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 76),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: text.titleSmall!.copyWith(
                      color: selected ? t.primary : t.textSecondary,
                    ),
                  ),
                ),
                if (selected) SelectedBadge(tokens: t),
              ],
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              value,
              style: AppTypography.numeric(text.headlineSmall!)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
            Text(caption, style: text.caption),
          ],
        ),
      ),
    );
  }
}

/// Filled check badge used for selected cards (non-colour selection cue).
class SelectedBadge extends StatelessWidget {
  const SelectedBadge({super.key, required this.tokens, this.size = 20});

  final FocusFlowTokens tokens;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: tokens.primary, shape: BoxShape.circle),
    child: Icon(Icons.check, size: size * 0.7, color: tokens.onPrimary),
  );
}
