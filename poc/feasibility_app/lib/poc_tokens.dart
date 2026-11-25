// Feasibility POC — minimal subset of the prototype-v0.2 semantic tokens
// (Design_System.md §2 + proposed `divider`). Production ThemeExtension with
// all five themes is Phase 3; this only lets POC screens resemble the baseline.
import 'package:material_ui/material_ui.dart';

@immutable
class PocTokens extends ThemeExtension<PocTokens> {
  const PocTokens({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.textPrimary,
    required this.textSecondary,
    required this.primary,
    required this.onPrimary,
    required this.outline,
    required this.focus,
    required this.breakPhase,
    required this.warning,
    required this.error,
    required this.divider,
  });

  final Color background, surface, surfaceAlt, textPrimary, textSecondary;
  final Color primary, onPrimary, outline, focus, breakPhase, warning, error;
  final Color divider;

  static const light = PocTokens(
    background: Color(0xFFF7F7F3),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFEDF0EA),
    textPrimary: Color(0xFF202B23),
    textSecondary: Color(0xFF506054),
    primary: Color(0xFF365D45),
    onPrimary: Color(0xFFFFFFFF),
    outline: Color(0xFF78877B),
    focus: Color(0xFF365D45),
    breakPhase: Color(0xFF345A87),
    warning: Color(0xFF855000),
    error: Color(0xFFA12C34),
    divider: Color(0xFFDCE1D9),
  );

  static const dark = PocTokens(
    background: Color(0xFF121612),
    surface: Color(0xFF1C231E),
    surfaceAlt: Color(0xFF27332B),
    textPrimary: Color(0xFFEDF4EE),
    textSecondary: Color(0xFFBAC9BD),
    primary: Color(0xFFB0D7B7),
    onPrimary: Color(0xFF172A1D),
    outline: Color(0xFF83968A),
    focus: Color(0xFFB0D7B7),
    breakPhase: Color(0xFFB2D3FF),
    warning: Color(0xFFFFD28A),
    error: Color(0xFFFFB4B5),
    divider: Color(0xFF2F3B33),
  );

  static PocTokens of(BuildContext context) =>
      Theme.of(context).extension<PocTokens>()!;

  ThemeData toTheme(Brightness brightness) => ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: background,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: onPrimary,
      secondary: breakPhase,
      onSecondary: onPrimary,
      error: error,
      onError: onPrimary,
      surface: surface,
      onSurface: textPrimary,
      outline: outline,
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: divider),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: const StadiumBorder(),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: const StadiumBorder(),
        side: BorderSide(color: outline),
      ),
    ),
    extensions: [this],
  );

  @override
  PocTokens copyWith() => this;

  @override
  PocTokens lerp(PocTokens? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}
