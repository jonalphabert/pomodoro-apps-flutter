// Theme registry, tokens and ThemeData integration (PRD P-07; Design_System §2).
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/design/design_system.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('ThemeRegistry', () {
    test('contains exactly the five required IDs in display order', () {
      expect(ThemeRegistry.all.map((d) => d.id).toList(), [
        'light',
        'dark',
        'high_contrast_light',
        'high_contrast_dark',
        'pastel',
      ]);
    });

    test('IDs and display names are unique', () {
      final ids = ThemeRegistry.all.map((d) => d.id).toSet();
      final names = ThemeRegistry.all.map((d) => d.displayName).toSet();
      expect(ids, hasLength(ThemeRegistry.all.length));
      expect(names, hasLength(ThemeRegistry.all.length));
    });

    test('display names match the Phase 3 table', () {
      expect(ThemeRegistry.all.map((d) => d.displayName).toList(), [
        'Light',
        'Dark',
        'High Contrast Light',
        'High Contrast Dark',
        'Pastel',
      ]);
    });

    test('default is light', () {
      expect(ThemeRegistry.defaultId, ThemeIds.light);
      expect(ThemeRegistry.resolve(null).id, ThemeIds.light);
    });

    test('unknown, empty and legacy IDs fall back to light', () {
      for (final id in ['premium_gold', '', 'Light', 'dark ', 'oled']) {
        expect(ThemeRegistry.resolve(id).id, ThemeIds.light, reason: id);
        expect(ThemeRegistry.isKnown(id), isFalse, reason: id);
      }
      expect(ThemeRegistry.byId('nope'), isNull);
    });

    test('every known id resolves to itself', () {
      for (final d in ThemeRegistry.all) {
        expect(ThemeRegistry.resolve(d.id), same(d));
        expect(ThemeRegistry.isKnown(d.id), isTrue);
      }
    });

    test('brightness and high-contrast flags', () {
      Brightness b(String id) => ThemeRegistry.resolve(id).brightness;
      expect(b(ThemeIds.light), Brightness.light);
      expect(b(ThemeIds.dark), Brightness.dark);
      expect(b(ThemeIds.highContrastLight), Brightness.light);
      expect(b(ThemeIds.highContrastDark), Brightness.dark);
      expect(b(ThemeIds.pastel), Brightness.light);
      expect(
        ThemeRegistry.all.where((d) => d.isHighContrast).map((d) => d.id),
        [ThemeIds.highContrastLight, ThemeIds.highContrastDark],
      );
    });
  });

  group('tokens', () {
    test('match the Design_System.md §2 palette (spot checks per theme)', () {
      Color c(String id, Color Function(FocusFlowTokens) f) =>
          f(ThemeRegistry.resolve(id).tokens);
      expect(c('light', (t) => t.background), const Color(0xFFF7F7F3));
      expect(c('light', (t) => t.primary), const Color(0xFF365D45));
      expect(c('dark', (t) => t.surface), const Color(0xFF1C231E));
      expect(c('dark', (t) => t.warning), const Color(0xFFFFD28A));
      expect(
        c('high_contrast_light', (t) => t.breakPhase),
        const Color(0xFF003C80),
      );
      expect(c('high_contrast_dark', (t) => t.error), const Color(0xFFFF9D9D));
      expect(c('pastel', (t) => t.outline), const Color(0xFF8B7693));
    });

    test('high-contrast themes: 2dp borders, stronger ring, no shadows, '
        'divider equals outline', () {
      for (final d in ThemeRegistry.all) {
        final t = d.tokens;
        if (d.isHighContrast) {
          expect(t.borderWidth, 2, reason: d.id);
          expect(t.focusRingWidth, 3, reason: d.id);
          expect(t.cardShadow, isEmpty, reason: d.id);
          expect(t.raisedShadow, isEmpty, reason: d.id);
          expect(t.divider, t.outline, reason: d.id);
          expect(t.cardBorder, t.outline, reason: d.id);
        } else {
          expect(t.borderWidth, 1, reason: d.id);
          expect(t.focusRingWidth, 2, reason: d.id);
          expect(t.raisedShadow, isNotEmpty, reason: d.id);
        }
      }
      // Dark: no card shadow.
      expect(ThemeRegistry.dark.tokens.cardShadow, isEmpty);
    });

    test('focus phase colour equals primary in every theme (spec table)', () {
      for (final d in ThemeRegistry.all) {
        expect(d.tokens.focus, d.tokens.primary, reason: d.id);
      }
    });

    test('copyWith replaces only the given field', () {
      final t = ThemeRegistry.light.tokens;
      final u = t.copyWith(primary: const Color(0xFF000000));
      expect(u.primary, const Color(0xFF000000));
      expect(u.background, t.background);
      expect(u.isHighContrast, t.isHighContrast);
    });

    test('lerp interpolates colours and switches discrete values at 0.5', () {
      final a = ThemeRegistry.light.tokens;
      final b = ThemeRegistry.highContrastDark.tokens;
      expect(a.lerp(b, 0).background, a.background);
      expect(a.lerp(b, 1).background, b.background);
      expect(
        a.lerp(b, 0.5).background,
        Color.lerp(a.background, b.background, 0.5),
      );
      expect(a.lerp(b, 0.49).isHighContrast, isFalse);
      expect(a.lerp(b, 0.5).isHighContrast, isTrue);
      expect(a.lerp(b, 0.5).brightness, Brightness.dark);
      expect(a.lerp(null, 0.7), same(a));
    });
  });

  group('ThemeData', () {
    test('is built once per definition and carries the token extension', () {
      for (final d in ThemeRegistry.all) {
        final data = d.themeData;
        expect(identical(data, d.themeData), isTrue, reason: 'cached');
        expect(data.useMaterial3, isTrue);
        expect(data.extension<FocusFlowTokens>(), same(d.tokens));
        expect(data.brightness, d.brightness);
      }
    });

    test('ColorScheme roles map to semantic tokens', () {
      for (final d in ThemeRegistry.all) {
        final s = d.themeData.colorScheme;
        final t = d.tokens;
        expect(s.primary, t.primary, reason: d.id);
        expect(s.onPrimary, t.onPrimary, reason: d.id);
        expect(s.surface, t.surface, reason: d.id);
        expect(s.onSurface, t.textPrimary, reason: d.id);
        expect(s.onSurfaceVariant, t.textSecondary, reason: d.id);
        expect(s.error, t.error, reason: d.id);
        expect(s.outline, t.outline, reason: d.id);
        expect(s.outlineVariant, t.divider, reason: d.id);
        expect(d.themeData.scaffoldBackgroundColor, t.background, reason: d.id);
      }
    });

    test('typography follows the approved hierarchy', () {
      final text = ThemeRegistry.light.themeData.textTheme;
      void check(TextStyle s, double size, double lh, FontWeight w) {
        expect(s.fontSize, size);
        expect(s.height! * size, closeTo(lh, 0.001));
        expect(s.fontWeight, w);
      }

      check(text.pageTitle, 28, 34, FontWeight.w600);
      check(text.sectionHeading, 20, 26, FontWeight.w600);
      check(text.body, 16, 24, FontWeight.w400);
      check(text.controlLabel, 14, 20, FontWeight.w500);
      check(text.caption, 12, 18, FontWeight.w400);
      // System font (Roboto on Android), never a bundled package font.
      expect(text.pageTitle.fontFamily ?? '', isNot(startsWith('packages/')));
      final timer = AppTypography.timer(100, Colors.black);
      expect(timer.fontFeatures, contains(const FontFeature.tabularFigures()));
      expect(timer.fontWeight, FontWeight.w600);
      expect(timer.height, 1);
      expect(
        text.numericValue.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });

    test('system bar icons contrast with the theme ground', () {
      expect(
        systemOverlayStyleFor(ThemeRegistry.light.tokens)
            .statusBarIconBrightness,
        Brightness.dark,
      );
      expect(
        systemOverlayStyleFor(ThemeRegistry.highContrastDark.tokens)
            .systemNavigationBarIconBrightness,
        Brightness.light,
      );
    });
  });

  group('geometry and motion tokens', () {
    test('spacing and radius scales', () {
      expect(AppSpacing.scale, [4, 8, 12, 16, 20, 24, 32, 40, 48]);
      expect(AppRadius.scale, [8, 12, 16, 20, 24, 28]);
      expect(AppSizes.minTouchTarget, 48);
      expect([AppSizes.timerMin, AppSizes.timerMax], [64, 160]);
    });

    test('motion durations stay within the approved ranges', () {
      expect(AppMotion.press.inMilliseconds, inInclusiveRange(100, 150));
      expect(AppMotion.transition.inMilliseconds, inInclusiveRange(180, 240));
      expect(AppMotion.sheet.inMilliseconds, lessThanOrEqualTo(300));
    });

    testWidgets('reduced motion collapses durations to zero', (tester) async {
      late Duration normal;
      late Duration reduced;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(),
          child: Builder(
            builder: (c) {
              normal = AppMotion.of(c, AppMotion.sheet);
              return MediaQuery(
                data: const MediaQueryData(disableAnimations: true),
                child: Builder(
                  builder: (c2) {
                    reduced = AppMotion.of(c2, AppMotion.sheet);
                    return const SizedBox();
                  },
                ),
              );
            },
          ),
        ),
      );
      expect(normal, AppMotion.sheet);
      expect(reduced, Duration.zero);
    });

    test('screen padding: 16 compact, 20 portrait, 24 landscape', () {
      expect(AppLayout.horizontalPaddingFor(const Size(320, 568)), 16);
      expect(AppLayout.horizontalPaddingFor(const Size(390, 844)), 20);
      expect(AppLayout.horizontalPaddingFor(const Size(844, 390)), 24);
    });

    test('active layout modes from constraints', () {
      expect(
        AppLayout.activeModeFor(const Size(844, 390)),
        ActiveLayoutMode.landscape,
      );
      expect(
        AppLayout.activeModeFor(const Size(1100, 700)),
        ActiveLayoutMode.split,
      );
      expect(
        AppLayout.activeModeFor(const Size(390, 844)),
        ActiveLayoutMode.portrait,
      );
      // Tablet in portrait is still the portrait fallback.
      expect(
        AppLayout.activeModeFor(const Size(800, 1280)),
        ActiveLayoutMode.portrait,
      );
    });
  });
}
