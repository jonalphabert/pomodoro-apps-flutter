import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens/color_tokens.dart';
import '../tokens/dimens.dart';
import '../tokens/motion.dart';
import '../tokens/typography.dart';

/// Builds Material 3 [ThemeData] from semantic tokens. Stock Material widgets
/// are themed here so feature code rarely needs a custom wrapper. Called once
/// per theme definition (cached by `AppThemeDefinition.themeData`).
ThemeData buildThemeData(FocusFlowTokens t) {
  final text = AppTypography.textTheme(t);
  // Dark themes: text on error/warning fills needs the dark ground colour.
  final onAccent = t.isDark ? t.background : t.onPrimary;

  final scheme = ColorScheme(
    brightness: t.brightness,
    primary: t.primary,
    onPrimary: t.onPrimary,
    primaryContainer: t.surfaceAlt,
    onPrimaryContainer: t.textPrimary,
    secondary: t.breakPhase,
    onSecondary: onAccent,
    secondaryContainer: t.surfaceAlt,
    onSecondaryContainer: t.textPrimary,
    tertiary: t.warning,
    onTertiary: onAccent,
    error: t.error,
    onError: onAccent,
    surface: t.surface,
    onSurface: t.textPrimary,
    onSurfaceVariant: t.textSecondary,
    surfaceContainerLowest: t.surface,
    surfaceContainerLow: t.surface,
    surfaceContainer: t.surface,
    surfaceContainerHigh: t.surfaceAlt,
    surfaceContainerHighest: t.surfaceAlt,
    surfaceTint: Colors.transparent,
    outline: t.outline,
    outlineVariant: t.divider,
    inverseSurface: t.textPrimary,
    onInverseSurface: t.background,
    inversePrimary: t.background,
    shadow: const Color(0xFF000000),
    scrim: t.scrim,
  );

  // Keyboard focus ring drawn outside the control so it contrasts with the
  // screen ground whatever the fill colour (>= 3:1 change of state).
  final focusRing = BorderSide(
    color: t.focusRing,
    width: t.focusRingWidth,
    strokeAlign: BorderSide.strokeAlignOutside,
  );
  WidgetStateProperty<BorderSide?> side(BorderSide? rest) =>
      WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.focused) ? focusRing : rest,
      );
  WidgetStateProperty<Color?> colors(Color enabled, Color disabled) =>
      WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.disabled) ? disabled : enabled,
      );

  const pill = StadiumBorder();
  const minSize = Size(AppSizes.minTouchTarget, AppSizes.minTouchTarget);
  final buttonText = WidgetStatePropertyAll(text.labelLarge);
  const buttonPadding = WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
  );

  ButtonStyle button({
    required Color? background,
    required Color foreground,
    BorderSide? rest,
  }) => ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(minSize),
    padding: buttonPadding,
    shape: const WidgetStatePropertyAll(pill),
    textStyle: buttonText,
    backgroundColor: background == null
        ? const WidgetStatePropertyAll(Colors.transparent)
        : colors(background, t.disabledFill),
    foregroundColor: colors(foreground, t.disabledForeground),
    iconColor: colors(foreground, t.disabledForeground),
    side: side(rest),
    elevation: const WidgetStatePropertyAll(0),
    tapTargetSize: MaterialTapTargetSize.padded,
    animationDuration: AppMotion.press,
  );

  final controlBorder = BorderSide(color: t.outline, width: t.borderWidth);
  OutlineInputBorder field(Color c, double w) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.sm),
    borderSide: BorderSide(color: c, width: w),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: t.brightness,
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: t.background,
    canvasColor: t.background,
    dividerColor: t.divider,
    disabledColor: t.disabledForeground,
    focusColor: t.primary.withValues(alpha: 0.12),
    hoverColor: t.primary.withValues(alpha: 0.06),
    splashColor: t.primary.withValues(alpha: 0.12),
    highlightColor: Colors.transparent,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: _ReducedMotionAwareTransitions(),
        TargetPlatform.iOS: _ReducedMotionAwareTransitions(),
        TargetPlatform.fuchsia: _ReducedMotionAwareTransitions(),
        TargetPlatform.linux: _ReducedMotionAwareTransitions(),
        TargetPlatform.macOS: _ReducedMotionAwareTransitions(),
        TargetPlatform.windows: _ReducedMotionAwareTransitions(),
      },
    ),
    iconTheme: IconThemeData(color: t.textPrimary, size: AppSizes.iconMd),
    appBarTheme: AppBarTheme(
      backgroundColor: t.background,
      foregroundColor: t.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: text.titleLarge,
      systemOverlayStyle: systemOverlayStyleFor(t),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: button(background: t.primary, foreground: t.onPrimary),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button(
        background: null,
        foreground: t.primary,
        rest: controlBorder,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: button(background: null, foreground: t.primary),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(minSize),
        iconSize: const WidgetStatePropertyAll(AppSizes.iconMd),
        foregroundColor: colors(t.textPrimary, t.disabledForeground),
        side: side(null),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: t.surface,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      border: field(t.outline, t.borderWidth),
      enabledBorder: field(t.outline, t.borderWidth),
      focusedBorder: field(t.primary, t.focusRingWidth),
      errorBorder: field(t.error, t.borderWidth + 1),
      focusedErrorBorder: field(t.error, t.focusRingWidth),
      disabledBorder: field(t.divider, t.borderWidth),
      labelStyle: text.bodyLarge!.copyWith(color: t.textSecondary),
      floatingLabelStyle: text.labelLarge!.copyWith(color: t.textPrimary),
      hintStyle: text.bodyLarge!.copyWith(color: t.textSecondary),
      helperStyle: text.bodySmall!.copyWith(color: t.textSecondary),
      errorStyle: text.bodySmall!.copyWith(
        color: t.error,
        fontWeight: FontWeight.w600,
      ),
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.onPrimary : t.outline,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.primary : t.surfaceAlt,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? t.primary : t.outline,
      ),
      trackOutlineWidth: WidgetStatePropertyAll(t.borderWidth + 1),
      materialTapTargetSize: MaterialTapTargetSize.padded,
    ),
    cardTheme: CardThemeData(
      color: t.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: t.cardBorder, width: t.borderWidth),
      ),
    ),
    listTileTheme: ListTileThemeData(
      minTileHeight: AppSizes.minRowHeight,
      iconColor: t.textSecondary,
      textColor: t.textPrimary,
      titleTextStyle: text.bodyLarge,
      subtitleTextStyle: text.labelLarge!.copyWith(
        color: t.textSecondary,
        fontWeight: FontWeight.w400,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      elevation: 0,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      indicatorColor: t.surfaceAlt,
      indicatorShape: const StadiumBorder(),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? text.labelMedium!.copyWith(
                color: t.primary,
                fontWeight: FontWeight.w700,
              )
            : text.labelMedium!.copyWith(color: t.textSecondary),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          size: AppSizes.iconMd,
          color: s.contains(WidgetState.selected) ? t.primary : t.textSecondary,
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: t.surface,
      modalBackgroundColor: t.surface,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: t.scrim,
      showDragHandle: true,
      dragHandleColor: t.outline,
      elevation: 0,
      modalElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.lg),
        ),
        side: t.isHighContrast
            ? BorderSide(color: t.outline, width: t.borderWidth)
            : BorderSide.none,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: t.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      barrierColor: t.scrim,
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyLarge,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: t.isHighContrast
            ? BorderSide(color: t.outline, width: t.borderWidth)
            : BorderSide.none,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: t.textPrimary,
      contentTextStyle: text.bodyLarge!.copyWith(color: t.background),
      actionTextColor: t.background,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: t.divider,
      thickness: t.isHighContrast ? 2 : 1,
      space: 1,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: t.primary,
      linearTrackColor: t.surfaceAlt,
      circularTrackColor: Colors.transparent,
      linearMinHeight: 6,
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: t.primary,
      inactiveTrackColor: t.surfaceAlt,
      thumbColor: t.primary,
      overlayColor: t.primary.withValues(alpha: 0.12),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: t.textPrimary,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      textStyle: text.labelLarge!.copyWith(color: t.background),
    ),
    extensions: [t],
  );
}

/// Status/navigation bar icon brightness for edge-to-edge screens (Android
/// 15+ draws app content behind transparent system bars).
SystemUiOverlayStyle systemOverlayStyleFor(FocusFlowTokens t) {
  final icons = t.isDark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons,
    statusBarBrightness: t.brightness, // iOS
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: icons,
    systemNavigationBarContrastEnforced: false,
  );
}

/// Uses the platform's default route transition, or none when the OS asks
/// for reduced motion (`MediaQuery.disableAnimations`).
class _ReducedMotionAwareTransitions extends PageTransitionsBuilder {
  const _ReducedMotionAwareTransitions();

  static const _platformDefault = PageTransitionsTheme();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (AppMotion.reduced(context)) return child;
    return _platformDefault.buildTransitions<T>(
      route,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}
