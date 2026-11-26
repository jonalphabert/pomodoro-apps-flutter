// WCAG contrast of every foreground/background pair the UI uses, for all five
// themes (Design_System §6; Testing T20). Pair list follows the v0.2 handoff.
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/design/design_system.dart';
import 'package:material_ui/material_ui.dart';

typedef _Pair = (
  String name,
  Color Function(FocusFlowTokens) fg,
  Color Function(FocusFlowTokens) bg,
  double min,
);

final _pairs = <_Pair>[
  (
    'textPrimary/background (body, countdown)',
    (t) => t.textPrimary,
    (t) => t.background,
    Contrast.aaText,
  ),
  (
    'textPrimary/surface (cards, sheets)',
    (t) => t.textPrimary,
    (t) => t.surface,
    Contrast.aaText,
  ),
  (
    'textPrimary/surfaceAlt (tinted panels)',
    (t) => t.textPrimary,
    (t) => t.surfaceAlt,
    Contrast.aaText,
  ),
  (
    'textSecondary/background',
    (t) => t.textSecondary,
    (t) => t.background,
    Contrast.aaText,
  ),
  (
    'textSecondary/surface',
    (t) => t.textSecondary,
    (t) => t.surface,
    Contrast.aaText,
  ),
  (
    'textSecondary/surfaceAlt (hints, disabled text)',
    (t) => t.textSecondary,
    (t) => t.surfaceAlt,
    Contrast.aaText,
  ),
  (
    'onPrimary/primary (Start, Resume)',
    (t) => t.onPrimary,
    (t) => t.primary,
    Contrast.aaText,
  ),
  (
    'primary/surface (outlined text, selected)',
    (t) => t.primary,
    (t) => t.surface,
    Contrast.aaText,
  ),
  (
    'primary/background (text buttons)',
    (t) => t.primary,
    (t) => t.background,
    Contrast.aaText,
  ),
  (
    'primary/surfaceAlt (nav selected label)',
    (t) => t.primary,
    (t) => t.surfaceAlt,
    Contrast.aaText,
  ),
  (
    'focus/background (phase chip, large)',
    (t) => t.focus,
    (t) => t.background,
    Contrast.aaLarge,
  ),
  (
    'break/background (phase chip, large)',
    (t) => t.breakPhase,
    (t) => t.background,
    Contrast.aaLarge,
  ),
  (
    'warning/background ("Break in 5s")',
    (t) => t.warning,
    (t) => t.background,
    Contrast.aaText,
  ),
  (
    'warning/surface (warning label on plate)',
    (t) => t.warning,
    (t) => t.surface,
    Contrast.aaText,
  ),
  (
    'warning/surfaceAlt (warning bar on track)',
    (t) => t.warning,
    (t) => t.surfaceAlt,
    Contrast.aaLarge,
  ),
  (
    'error/surface (Stop, inline errors)',
    (t) => t.error,
    (t) => t.surface,
    Contrast.aaText,
  ),
  (
    'error/background (Stop on active screen)',
    (t) => t.error,
    (t) => t.background,
    Contrast.aaText,
  ),
  (
    'outline/surface (field, switch borders)',
    (t) => t.outline,
    (t) => t.surface,
    Contrast.aaLarge,
  ),
  (
    'outline/surfaceAlt (dashed disabled outline)',
    (t) => t.outline,
    (t) => t.surfaceAlt,
    Contrast.aaLarge,
  ),
  (
    'outline/background (chip/border on ground)',
    (t) => t.outline,
    (t) => t.background,
    Contrast.aaLarge,
  ),
  (
    'focusRing/background (keyboard focus)',
    (t) => t.focusRing,
    (t) => t.background,
    Contrast.aaLarge,
  ),
  (
    'focusRing/surface (keyboard focus on cards)',
    (t) => t.focusRing,
    (t) => t.surface,
    Contrast.aaLarge,
  ),
  (
    'primary/background (selected border, focus bar)',
    (t) => t.primary,
    (t) => t.background,
    Contrast.aaLarge,
  ),
  (
    'background/textPrimary (snackbar inverse)',
    (t) => t.background,
    (t) => t.textPrimary,
    Contrast.aaText,
  ),
];

void main() {
  test('WCAG formula: black/white is 21:1, identical colours 1:1', () {
    expect(
      Contrast.ratio(const Color(0xFF000000), const Color(0xFFFFFFFF)),
      closeTo(21, 0.001),
    );
    expect(
      Contrast.ratio(const Color(0xFF777777), const Color(0xFF777777)),
      closeTo(1, 0.001),
    );
    // Order-independent.
    expect(
      Contrast.ratio(const Color(0xFF365D45), const Color(0xFFF7F7F3)),
      closeTo(
        Contrast.ratio(const Color(0xFFF7F7F3), const Color(0xFF365D45)),
        1e-9,
      ),
    );
  });

  for (final d in ThemeRegistry.all) {
    group('${d.displayName} (${d.id})', () {
      for (final (name, fg, bg, min) in _pairs) {
        test('$name >= $min:1', () {
          final r = Contrast.ratio(fg(d.tokens), bg(d.tokens));
          expect(
            r,
            greaterThanOrEqualTo(min),
            reason: '$name = ${r.toStringAsFixed(2)}:1',
          );
        });
      }

      test('on-error/on-tertiary text on accent fills >= 4.5:1', () {
        final s = d.themeData.colorScheme;
        expect(Contrast.ratio(s.onError, s.error), greaterThanOrEqualTo(4.5));
        expect(
          Contrast.ratio(s.onTertiary, s.tertiary),
          greaterThanOrEqualTo(4.5),
        );
      });

      if (d.isHighContrast) {
        test(
          'high contrast: primary and secondary text >= 7:1 on every ground',
          () {
            for (final ground in [
              d.tokens.background,
              d.tokens.surface,
              d.tokens.surfaceAlt,
            ]) {
              expect(
                Contrast.ratio(d.tokens.textPrimary, ground),
                greaterThanOrEqualTo(7),
              );
              expect(
                Contrast.ratio(d.tokens.textSecondary, ground),
                greaterThanOrEqualTo(7),
              );
            }
          },
        );
      }
    });
  }

  test(
    'disabled text (textSecondary on surfaceAlt) >= 5.5:1 in every theme',
    () {
      for (final d in ThemeRegistry.all) {
        expect(
          Contrast.ratio(d.tokens.disabledForeground, d.tokens.disabledFill),
          greaterThanOrEqualTo(5.5),
          reason: d.id,
        );
      }
    },
  );
}
