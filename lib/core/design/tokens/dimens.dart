/// Theme-independent geometry tokens (Design_System.md §3, prototype v0.2).
library;

/// Spacing scale: 4, 8, 12, 16, 20, 24, 32, 40, 48.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 40;
  static const double huge = 48;

  static const scale = [xxs, xs, sm, md, lg, xl, xxl, xxxl, huge];

  /// Default card content padding.
  static const double card = md;
}

/// Corner radii: 8, 12, 16, 20, 24, 28 (v0.2 adds 20 and 28).
abstract final class AppRadius {
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;

  /// Standard cards (v0.2; was 16 in Design_System v0.1).
  static const double card = 20;
  static const double lg = 24;

  /// Hero cards, desk-clock plate, floating nav.
  static const double hero = 28;

  static const scale = [xs, sm, md, card, lg, hero];
}

/// Component sizes.
abstract final class AppSizes {
  /// Minimum interactive target (Design_System §3).
  static const double minTouchTarget = 48;

  /// Minimum list/settings row height.
  static const double minRowHeight = 56;

  /// Primary call-to-action height.
  static const double ctaHeight = 56;

  static const double iconSm = 20;
  static const double iconMd = 24;

  /// Leading icon tile in settings rows.
  static const double iconTile = 40;

  /// Floating navigation bar inset from the screen edges.
  static const double navInset = 12;

  /// Reserved slot for the 5-second warning label so the clock never jumps.
  static const double warningSlot = 32;

  /// Countdown size range (sp); smaller only when the space requires it.
  static const double timerMin = 64;
  static const double timerMax = 160;

  /// Max width of a centred landscape dialog.
  static const double dialogMaxWidth = 460;

  /// Readable max content width on tablets.
  static const double maxContentWidth = 720;
}
