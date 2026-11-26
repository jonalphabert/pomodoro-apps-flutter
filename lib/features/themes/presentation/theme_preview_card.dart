import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../shared/widgets/app_card.dart';

/// Contrast note for a theme, computed once per definition from its tokens.
final Map<String, String> _contrastNotes = {};

String themeContrastNote(AppThemeDefinition d) =>
    _contrastNotes.putIfAbsent(d.id, () {
      final r = Contrast.ratio(d.tokens.textPrimary, d.tokens.background);
      final value = '${r.toStringAsFixed(1)}:1';
      return d.isHighContrast ? 'AAA · text $value' : 'Text $value';
    });

/// Theme card (v0.2): a miniature portrait + landscape sample rendered with
/// the card's own [definition] via a local [Theme], so previews never touch
/// the active global theme. Lightweight: plain boxes and one text, no
/// Navigator, no timer, no nested app.
class ThemePreviewCard extends StatelessWidget {
  const ThemePreviewCard({
    super.key,
    required this.definition,
    required this.selected,
    required this.onTap,
  });

  final AppThemeDefinition definition;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final note = themeContrastNote(definition);
    return AppCard(
      onTap: onTap,
      selected: selected,
      checked: selected,
      semanticLabel: '${definition.displayName} theme, $note',
      padding: const EdgeInsets.all(AppSpacing.sm - 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Theme(
            data: definition.themeData,
            child: _MiniPreview(tokens: definition.tokens),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: Text(
                  definition.displayName,
                  style: text.labelLarge!.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (selected)
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: t.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.check, size: 14, color: t.onPrimary),
                ),
            ],
          ),
          Text(note, style: text.caption),
        ],
      ),
    );
  }
}

/// Portrait phone (title bar, primary button, card, nav) next to a landscape
/// clock with a focus progress bar. Fixed size; ignores text scaling.
class _MiniPreview extends StatelessWidget {
  const _MiniPreview({required this.tokens});

  final FocusFlowTokens tokens;

  @override
  Widget build(BuildContext context) {
    final c = tokens;
    BoxDecoration box(Color fill, {double r = 3, bool outlined = false}) =>
        BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(r),
          border: outlined ? Border.all(color: c.outline) : null,
        );
    return ExcludeSemantics(
      child: SizedBox(
        height: 62,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Portrait sample.
            Container(
              width: 36,
              height: 62,
              padding: const EdgeInsets.fromLTRB(4, 5, 4, 5),
              decoration: box(c.background, r: AppRadius.xs, outlined: true),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FractionallySizedBox(
                    widthFactor: 0.7,
                    child: Container(
                      height: 4,
                      decoration: box(c.textPrimary, r: 2),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(height: 18, decoration: box(c.primary, r: 4)),
                  const SizedBox(height: 3),
                  Container(
                    height: 8,
                    decoration: box(c.surface, outlined: true),
                  ),
                  const Spacer(),
                  Container(
                    height: 6,
                    decoration: box(c.surface, outlined: true),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            // Landscape sample.
            Expanded(
              child: Container(
                height: 42,
                decoration: box(c.background, r: AppRadius.xs, outlined: true),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '24:10',
                      textScaler: TextScaler.noScaling,
                      style: AppTypography.timer(
                        13,
                        c.textPrimary,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    FractionallySizedBox(
                      widthFactor: 0.7,
                      child: Container(
                        height: 3,
                        decoration: box(c.surfaceAlt, r: 2),
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: 0.4,
                          child: Container(decoration: box(c.focus, r: 2)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
