// Developer gallery: renders every section in every theme without exceptions,
// at small sizes and large text (Phase 3 §20). Sample data only.
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/dev/component_gallery_screen.dart';
import 'package:focusflow/core/design/design_system.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/design_harness.dart';

Future<void> _scrollThrough(WidgetTester tester) async {
  final scrollable = find.byType(Scrollable).first;
  for (var i = 0; i < 120; i++) {
    final pos = tester.state<ScrollableState>(scrollable).position;
    if (pos.pixels >= pos.maxScrollExtent) break;
    await tester.drag(scrollable, const Offset(0, -400));
    await tester.pump();
    expect(tester.takeException(), isNull);
  }
  expect(find.text('Theme previews'), findsOneWidget);
}

void main() {
  for (final d in ThemeRegistry.all) {
    testWidgets('renders all sections in ${d.displayName}', (tester) async {
      setViewport(tester, const Size(390, 844));
      await tester.pumpWidget(
        themedApp(
          ComponentGalleryScreen(initialThemeId: d.id),
          scaffold: false,
        ),
      );
      expect(tester.takeException(), isNull);
      await _scrollThrough(tester);
    });
  }

  testWidgets('320 wide at 200% text: nothing overflows', (tester) async {
    setViewport(tester, const Size(320, 568));
    await tester.pumpWidget(
      themedApp(const ComponentGalleryScreen(), textScale: 2, scaffold: false),
    );
    expect(tester.takeException(), isNull);
    await _scrollThrough(tester);
  });

  testWidgets('preview theme is local to the gallery page', (tester) async {
    await tester.pumpWidget(
      themedApp(const ComponentGalleryScreen(), scaffold: false),
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Dark'));
    await tester.pumpAndSettle();
    final inGallery = tester.element(find.text('Colour tokens'));
    expect(FocusFlowTokens.of(inGallery), same(ThemeRegistry.dark.tokens));
    // The app-level theme (MaterialApp) is unchanged.
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme, same(ThemeRegistry.light.themeData));
  });
}
