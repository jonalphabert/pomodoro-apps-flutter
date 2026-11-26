import 'package:material_ui/material_ui.dart';

import '../tokens/dimens.dart';

/// Layout decisions come from the actual available constraints, never from a
/// device list or a global scale factor (Design_System.md §5, v0.2 handoff).
abstract final class AppBreakpoints {
  /// Below this width use compact padding and single-column grids.
  static const double compactWidth = 360;

  /// Active session: clock + side control column at or above this width.
  static const double splitWidth = 1000;

  /// Tablet / large window: wider grids.
  static const double expandedWidth = 600;

  /// Text scale at which multi-column card grids collapse to one column.
  static const double largeTextScale = 1.5;
}

enum ScreenSizeClass { compact, regular, expanded }

/// Active Focus layout modes (prototype v0.2 "land / split / port").
enum ActiveLayoutMode {
  /// Wider than tall, < 1000dp: clock centred, info + controls in one row.
  landscape,

  /// >= 1000dp wide: clock on the left (60%), control column on the right.
  split,

  /// Portrait fallback when the OS keeps portrait: stacked and scrollable.
  portrait,
}

abstract final class AppLayout {
  static ScreenSizeClass sizeClassOf(Size size) {
    if (size.width < AppBreakpoints.compactWidth) {
      return ScreenSizeClass.compact;
    }
    if (size.shortestSide >= AppBreakpoints.expandedWidth) {
      return ScreenSizeClass.expanded;
    }
    return ScreenSizeClass.regular;
  }

  /// Horizontal screen padding: 16 compact, 24 landscape, 20 portrait.
  static double horizontalPaddingFor(Size size) {
    if (size.width < AppBreakpoints.compactWidth) return AppSpacing.md;
    if (size.width > size.height) return AppSpacing.xl;
    return AppSpacing.lg;
  }

  static EdgeInsets screenPadding(BuildContext context) {
    final h = horizontalPaddingFor(MediaQuery.sizeOf(context));
    return EdgeInsets.fromLTRB(h, AppSpacing.md, h, AppSpacing.xl);
  }

  static ActiveLayoutMode activeModeFor(Size size) {
    if (size.width >= AppBreakpoints.splitWidth) return ActiveLayoutMode.split;
    if (size.width > size.height) return ActiveLayoutMode.landscape;
    return ActiveLayoutMode.portrait;
  }

  /// Column count for card grids (preset cards, theme previews). One column
  /// on narrow screens or at large text so labels wrap instead of clipping.
  static int gridColumns(
    BuildContext context, {
    required double availableWidth,
    required double minTileWidth,
    int max = 3,
  }) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    if (availableWidth < AppBreakpoints.compactWidth - 2 * AppSpacing.md ||
        scale >= AppBreakpoints.largeTextScale) {
      return 1;
    }
    final fit = (availableWidth / minTileWidth).floor();
    return fit.clamp(1, max);
  }
}

/// Centres content and caps its width on tablets so lines stay readable.
class AppContentWidth extends StatelessWidget {
  const AppContentWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppSizes.maxContentWidth),
      child: child,
    ),
  );
}
