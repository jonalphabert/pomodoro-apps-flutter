import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/design/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// Pumps [child] inside a themed app with deterministic text scale and
/// motion settings. No Riverpod, no database: design-system widgets only.
Widget themedApp(
  Widget child, {
  AppThemeDefinition theme = ThemeRegistry.light,
  double textScale = 1,
  bool reduceMotion = false,
  bool scaffold = true,
}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: theme.themeData,
  builder: (context, app) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: reduceMotion,
    ),
    child: app!,
  ),
  home: scaffold ? Scaffold(body: child) : child,
);

/// Sets a logical viewport (device pixel ratio 1) and restores it afterwards.
void setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Representative logical viewports from the Phase 3 brief (test dimensions,
/// not device-specific rules).
const viewports = <String, Size>{
  'small portrait 320x568': Size(320, 568),
  'portrait 390x844': Size(390, 844),
  'large portrait 430x932': Size(430, 932),
  'small landscape 640x360': Size(640, 360),
  'landscape 844x390': Size(844, 390),
  'large landscape 932x430': Size(932, 430),
  'tablet 800x1280': Size(800, 1280),
};
