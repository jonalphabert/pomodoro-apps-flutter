import 'package:material_ui/material_ui.dart';

/// Motion tokens (Design_System.md §6, prototype v0.2 handoff). Motion is
/// restrained: no per-tick animation, no loops, crossfades for phase changes.
/// Every duration collapses to zero when the OS asks for reduced motion.
abstract final class AppMotion {
  /// Press feedback (100–150ms).
  static const press = Duration(milliseconds: 120);

  /// Route, component and phase crossfades (180–240ms).
  static const transition = Duration(milliseconds: 220);

  /// Sheets and dialogs (<= 300ms).
  static const sheet = Duration(milliseconds: 260);

  static const Curve enter = Curves.easeOut;
  static const Curve exit = Curves.easeIn;

  /// `true` when the platform requests reduced/disabled animations.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [base] or [Duration.zero] under reduced motion.
  static Duration of(BuildContext context, Duration base) =>
      reduced(context) ? Duration.zero : base;
}
