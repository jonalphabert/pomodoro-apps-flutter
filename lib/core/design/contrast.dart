import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// WCAG 2.x relative luminance / contrast ratio. Used by tests to validate
/// every foreground/background pair the UI uses, and by theme preview cards
/// to state the text contrast. Pure and cheap; no rendering involved.
abstract final class Contrast {
  static double _channel(double c) =>
      c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

  /// Alpha is ignored: tokens are opaque by contract.
  static double luminance(Color c) =>
      0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

  static double ratio(Color a, Color b) {
    final x = luminance(a);
    final y = luminance(b);
    return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
  }

  /// Normal text.
  static const double aaText = 4.5;

  /// Large text and non-text UI (borders, focus rings, phase bars).
  static const double aaLarge = 3;

  /// Enhanced (AAA) text; the high-contrast target for primary text.
  static const double aaaText = 7;
}
