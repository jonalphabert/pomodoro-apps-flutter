import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow_poc/main.dart';

void main() {
  testWidgets('POC home lists the four experiments', (tester) async {
    await tester.pumpWidget(const PocApp());
    expect(find.text('FocusFlow feasibility'), findsOneWidget);
    expect(find.textContaining('Exp 7–8'), findsOneWidget);
    expect(find.textContaining('Exp 9'), findsOneWidget);
    expect(find.textContaining('Exp 10'), findsOneWidget);
    expect(find.textContaining('Exp 11'), findsOneWidget);
  });

  testWidgets('home has no overflow at 200% text scale', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const PocApp());
    expect(tester.takeException(), isNull);
  });
}
