import 'package:material_ui/material_ui.dart';

/// Semantic, theme-dependent design tokens (Design_System.md §2 plus the
/// owner-approved prototype v0.2 additions: `divider`, card/raised elevation,
/// high-contrast outlines). Screens read roles via [FocusFlowTokens.of]; they
/// never hard-code palette values.
///
/// This is the single source of truth for colour. Material's [ColorScheme] is
/// derived from it in `app_theme_factory.dart`.
@immutable
class FocusFlowTokens extends ThemeExtension<FocusFlowTokens> {
  const FocusFlowTokens({
    required this.brightness,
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
    required this.isHighContrast,
    required this.cardShadow,
    required this.raisedShadow,
    required this.scrim,
  });

  final Brightness brightness;

  /// Screen ground.
  final Color background;

  /// Cards, sheets, navigation.
  final Color surface;

  /// Tinted panels, progress tracks, disabled fills.
  final Color surfaceAlt;

  /// Body text and the countdown.
  final Color textPrimary;

  /// Supporting text; also disabled text (>= 5.5:1 in every theme).
  final Color textSecondary;

  /// Primary fill and selection.
  final Color primary;

  /// Foreground on [primary] fills only.
  final Color onPrimary;

  /// Control borders (>= 3:1 on [surface]).
  final Color outline;

  /// Focus phase label/bar. Phase colours are for large labels, icons and
  /// bars on [background], never body text.
  final Color focus;

  /// Break phase label/bar (`break` is a Dart keyword).
  final Color breakPhase;

  /// Five-second warning label/bar. Never a flashing full-screen effect.
  final Color warning;

  /// Errors and destructive actions.
  final Color error;

  /// Decorative separators only; never marks the edge of a control.
  final Color divider;

  /// High-contrast themes use 2dp outlines, a stronger focus ring and no
  /// shadows (a shadow is never the only boundary).
  final bool isHighContrast;

  /// Resting card elevation (v0.2): empty for dark and high-contrast themes.
  final List<BoxShadow> cardShadow;

  /// Raised elevation (v0.2) for the nav bar, desk-clock plate and hero cards.
  final List<BoxShadow> raisedShadow;

  /// Modal barrier colour.
  final Color scrim;

  bool get isDark => brightness == Brightness.dark;

  /// Control/card border width: 1dp, 2dp in high contrast.
  double get borderWidth => isHighContrast ? 2 : 1;

  /// Keyboard focus ring width: 2dp, 3dp in high contrast.
  double get focusRingWidth => isHighContrast ? 3 : 2;

  /// Focus ring colour: maximum contrast against both surface and background.
  Color get focusRing => textPrimary;

  /// Border for resting cards: divider normally, outline in high contrast.
  Color get cardBorder => isHighContrast ? outline : divider;

  /// Disabled state (not opacity): fill, text and dashed outline colours.
  Color get disabledFill => surfaceAlt;
  Color get disabledForeground => textSecondary;
  Color get disabledOutline => outline;

  static FocusFlowTokens of(BuildContext context) =>
      Theme.of(context).extension<FocusFlowTokens>()!;

  @override
  FocusFlowTokens copyWith({
    Brightness? brightness,
    Color? background,
    Color? surface,
    Color? surfaceAlt,
    Color? textPrimary,
    Color? textSecondary,
    Color? primary,
    Color? onPrimary,
    Color? outline,
    Color? focus,
    Color? breakPhase,
    Color? warning,
    Color? error,
    Color? divider,
    bool? isHighContrast,
    List<BoxShadow>? cardShadow,
    List<BoxShadow>? raisedShadow,
    Color? scrim,
  }) => FocusFlowTokens(
    brightness: brightness ?? this.brightness,
    background: background ?? this.background,
    surface: surface ?? this.surface,
    surfaceAlt: surfaceAlt ?? this.surfaceAlt,
    textPrimary: textPrimary ?? this.textPrimary,
    textSecondary: textSecondary ?? this.textSecondary,
    primary: primary ?? this.primary,
    onPrimary: onPrimary ?? this.onPrimary,
    outline: outline ?? this.outline,
    focus: focus ?? this.focus,
    breakPhase: breakPhase ?? this.breakPhase,
    warning: warning ?? this.warning,
    error: error ?? this.error,
    divider: divider ?? this.divider,
    isHighContrast: isHighContrast ?? this.isHighContrast,
    cardShadow: cardShadow ?? this.cardShadow,
    raisedShadow: raisedShadow ?? this.raisedShadow,
    scrim: scrim ?? this.scrim,
  );

  /// Colours interpolate; discrete values (brightness, high-contrast flag)
  /// switch at the midpoint. The app applies themes instantly
  /// (`themeAnimationDuration: Duration.zero`), so this mainly serves
  /// `AnimatedTheme` users and keeps the contract correct.
  @override
  FocusFlowTokens lerp(FocusFlowTokens? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    final second = t >= 0.5;
    return FocusFlowTokens(
      brightness: second ? other.brightness : brightness,
      background: c(background, other.background),
      surface: c(surface, other.surface),
      surfaceAlt: c(surfaceAlt, other.surfaceAlt),
      textPrimary: c(textPrimary, other.textPrimary),
      textSecondary: c(textSecondary, other.textSecondary),
      primary: c(primary, other.primary),
      onPrimary: c(onPrimary, other.onPrimary),
      outline: c(outline, other.outline),
      focus: c(focus, other.focus),
      breakPhase: c(breakPhase, other.breakPhase),
      warning: c(warning, other.warning),
      error: c(error, other.error),
      divider: c(divider, other.divider),
      isHighContrast: second ? other.isHighContrast : isHighContrast,
      cardShadow: BoxShadow.lerpList(cardShadow, other.cardShadow, t)!,
      raisedShadow: BoxShadow.lerpList(raisedShadow, other.raisedShadow, t)!,
      scrim: c(scrim, other.scrim),
    );
  }
}

/// Elevation recipes from prototype v0.2 (`Main.dc.html` theme logic).
abstract final class AppShadows {
  // rgba(20,30,20,0.05) / rgba(20,30,20,0.10)
  static const _tint5 = Color(0x0D141E14);
  static const _tint10 = Color(0x1A141E14);

  static const lightCard = [
    BoxShadow(color: _tint5, offset: Offset(0, 1), blurRadius: 2),
    BoxShadow(color: _tint5, offset: Offset(0, 4), blurRadius: 14),
  ];
  static const lightRaised = [
    BoxShadow(color: _tint5, offset: Offset(0, 2), blurRadius: 4),
    BoxShadow(color: _tint10, offset: Offset(0, 12), blurRadius: 32),
  ];

  /// Dark: no card shadow; raised uses one deep shadow (rgba(0,0,0,0.45)).
  static const darkRaised = [
    BoxShadow(color: Color(0x73000000), offset: Offset(0, 10), blurRadius: 30),
  ];

  static const none = <BoxShadow>[];
}
