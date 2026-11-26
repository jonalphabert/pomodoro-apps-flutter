import 'package:material_ui/material_ui.dart';

import '../tokens/color_tokens.dart';
import 'app_theme_factory.dart';

/// Stable theme identifiers (Design_System.md §2). Persisted verbatim in
/// `settings.theme_id`; never rename an existing ID.
abstract final class ThemeIds {
  static const light = 'light';
  static const dark = 'dark';
  static const highContrastLight = 'high_contrast_light';
  static const highContrastDark = 'high_contrast_dark';
  static const pastel = 'pastel';
}

/// One built-in visual theme. Pure visual configuration: no business logic,
/// no persistence. Future themes (palette-based) are added as new entries in
/// [ThemeRegistry.all]; nothing outside this file needs to change.
@immutable
class AppThemeDefinition {
  const AppThemeDefinition({
    required this.id,
    required this.displayName,
    required this.tokens,
    this.version = 1,
  });

  final String id;

  /// English for MVP (Design_System §1); localisation hook later.
  final String displayName;
  final FocusFlowTokens tokens;

  /// Bumped when a definition's visual values change materially.
  final int version;

  Brightness get brightness => tokens.brightness;
  bool get isHighContrast => tokens.isHighContrast;

  /// Built once per definition and cached: ThemeData is never rebuilt on
  /// unrelated state changes or timer ticks.
  ThemeData get themeData =>
      ThemeRegistry._themeCache.putIfAbsent(id, () => buildThemeData(tokens));
}

/// Centralised lookup for the built-in themes. All MVP themes are free; there
/// is no entitlement or store logic (Architecture.md §6).
abstract final class ThemeRegistry {
  static const defaultId = ThemeIds.light;

  static const light = AppThemeDefinition(
    id: ThemeIds.light,
    displayName: 'Light',
    tokens: FocusFlowTokens(
      brightness: Brightness.light,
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
      isHighContrast: false,
      cardShadow: AppShadows.lightCard,
      raisedShadow: AppShadows.lightRaised,
      scrim: Color(0x73101410), // rgba(16,20,16,0.45)
    ),
  );

  static const dark = AppThemeDefinition(
    id: ThemeIds.dark,
    displayName: 'Dark',
    tokens: FocusFlowTokens(
      brightness: Brightness.dark,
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
      isHighContrast: false,
      cardShadow: AppShadows.none,
      raisedShadow: AppShadows.darkRaised,
      scrim: Color(0xB3000000), // rgba(0,0,0,0.7)
    ),
  );

  static const highContrastLight = AppThemeDefinition(
    id: ThemeIds.highContrastLight,
    displayName: 'High Contrast Light',
    tokens: FocusFlowTokens(
      brightness: Brightness.light,
      background: Color(0xFFFFFFFF),
      surface: Color(0xFFFFFFFF),
      surfaceAlt: Color(0xFFF2F2F2),
      textPrimary: Color(0xFF111111),
      textSecondary: Color(0xFF282828),
      primary: Color(0xFF004D2B),
      onPrimary: Color(0xFFFFFFFF),
      outline: Color(0xFF333333),
      focus: Color(0xFF004D2B),
      breakPhase: Color(0xFF003C80),
      warning: Color(0xFF6C3500),
      error: Color(0xFF850000),
      divider: Color(0xFF333333), // HC: divider == outline
      isHighContrast: true,
      cardShadow: AppShadows.none,
      raisedShadow: AppShadows.none,
      scrim: Color(0x73101410),
    ),
  );

  static const highContrastDark = AppThemeDefinition(
    id: ThemeIds.highContrastDark,
    displayName: 'High Contrast Dark',
    tokens: FocusFlowTokens(
      brightness: Brightness.dark,
      background: Color(0xFF000000),
      surface: Color(0xFF101010),
      surfaceAlt: Color(0xFF202020),
      textPrimary: Color(0xFFFFFFFF),
      textSecondary: Color(0xFFE8E8E8),
      primary: Color(0xFFA8FFBF),
      onPrimary: Color(0xFF000000),
      outline: Color(0xFFE8E8E8),
      focus: Color(0xFFA8FFBF),
      breakPhase: Color(0xFF96D4FF),
      warning: Color(0xFFFFDA60),
      error: Color(0xFFFF9D9D),
      divider: Color(0xFFE8E8E8), // HC: divider == outline
      isHighContrast: true,
      cardShadow: AppShadows.none,
      raisedShadow: AppShadows.none,
      scrim: Color(0xB3000000),
    ),
  );

  static const pastel = AppThemeDefinition(
    id: ThemeIds.pastel,
    displayName: 'Pastel',
    tokens: FocusFlowTokens(
      brightness: Brightness.light,
      background: Color(0xFFF8F2F8),
      surface: Color(0xFFFFF9FD),
      surfaceAlt: Color(0xFFF0E5F2),
      textPrimary: Color(0xFF392C40),
      textSecondary: Color(0xFF66556E),
      primary: Color(0xFF654A88),
      onPrimary: Color(0xFFFFFFFF),
      outline: Color(0xFF8B7693),
      focus: Color(0xFF654A88),
      breakPhase: Color(0xFF365C7A),
      warning: Color(0xFF815000),
      error: Color(0xFFA12C43),
      divider: Color(0xFFE8D9EA),
      isHighContrast: false,
      cardShadow: AppShadows.lightCard,
      raisedShadow: AppShadows.lightRaised,
      scrim: Color(0x73101410),
    ),
  );

  /// Display order on the theme selection page.
  static const all = [light, dark, highContrastLight, highContrastDark, pastel];

  static final Map<String, AppThemeDefinition> _byId = {
    for (final d in all) d.id: d,
  };

  static final Map<String, ThemeData> _themeCache = {};

  static bool isKnown(String? id) => id != null && _byId.containsKey(id);

  static AppThemeDefinition? byId(String? id) => id == null ? null : _byId[id];

  /// Safe lookup: unknown, removed or missing IDs fall back to Light.
  static AppThemeDefinition resolve(String? id) => _byId[id] ?? light;
}
