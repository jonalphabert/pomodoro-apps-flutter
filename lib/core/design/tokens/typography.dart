import 'package:material_ui/material_ui.dart';

import 'color_tokens.dart';

/// Type scale (Design_System.md §3). System sans only (Roboto on Android,
/// SF on iOS): no bundled or downloaded fonts. All styles except the
/// countdown follow the OS text scaler.
abstract final class AppTypography {
  static const _tabular = [FontFeature.tabularFigures()];

  /// Maps the FocusFlow hierarchy onto Material 3 roles so stock widgets
  /// (buttons, list tiles, dialogs) pick up the right style automatically.
  static TextTheme textTheme(FocusFlowTokens t) {
    TextStyle s(double size, double lineHeight, FontWeight w, Color c) =>
        TextStyle(
          fontSize: size,
          height: lineHeight / size,
          fontWeight: w,
          color: c,
          leadingDistribution: TextLeadingDistribution.even,
        );
    const regular = FontWeight.w400;
    const medium = FontWeight.w500;
    const semibold = FontWeight.w600;
    final p = t.textPrimary;
    final sec = t.textSecondary;
    return TextTheme(
      displayLarge: s(57, 64, regular, p),
      displayMedium: s(45, 52, regular, p),
      displaySmall: s(36, 44, regular, p),
      headlineLarge: s(32, 40, semibold, p),
      // Page title 28/34 semibold.
      headlineMedium: s(28, 34, semibold, p),
      headlineSmall: s(24, 30, semibold, p),
      // Section heading 20/26 semibold.
      titleLarge: s(20, 26, semibold, p),
      titleMedium: s(16, 24, semibold, p),
      titleSmall: s(14, 20, semibold, p),
      // Body 16/24 (bodyMedium is the default `Text` style).
      bodyLarge: s(16, 24, regular, p),
      bodyMedium: s(16, 24, regular, p),
      // Caption 12/18: never used for critical status.
      bodySmall: s(12, 18, regular, sec),
      // Control label 14/20 medium (buttons).
      labelLarge: s(14, 20, medium, p),
      labelMedium: s(12, 16, medium, p),
      labelSmall: s(11, 16, medium, sec),
    );
  }

  /// Countdown digits: tabular figures, weight 600, line height 1.0. The
  /// caller sizes it to the available space and disables text scaling.
  static TextStyle timer(double fontSize, Color color) => TextStyle(
    fontSize: fontSize,
    height: 1,
    fontWeight: FontWeight.w600,
    color: color,
    fontFeatures: _tabular,
    letterSpacing: 0,
  );

  /// Tabular figures for any numeric value (durations, counts).
  static TextStyle numeric(TextStyle base) =>
      base.copyWith(fontFeatures: _tabular);
}

/// Semantic names for the FocusFlow hierarchy. Prefer these over raw Material
/// role names in feature code.
extension AppTextStyles on TextTheme {
  TextStyle get pageTitle => headlineMedium!;
  TextStyle get sectionHeading => titleLarge!;
  TextStyle get body => bodyLarge!;
  TextStyle get bodyStrong => titleMedium!;
  TextStyle get controlLabel => labelLarge!;
  TextStyle get caption => bodySmall!;
  TextStyle get numericValue => AppTypography.numeric(titleMedium!);
}
