// Shared component states and semantics (Design_System §4; Testing T20).
import 'dart:ui' show CheckedState, Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/design/design_system.dart';
import 'package:focusflow/shared/widgets/app_button.dart';
import 'package:focusflow/shared/widgets/app_card.dart';
import 'package:focusflow/shared/widgets/app_dialog.dart';
import 'package:focusflow/shared/widgets/app_number_stepper.dart';
import 'package:focusflow/shared/widgets/app_settings_tile.dart';
import 'package:focusflow/shared/widgets/app_state_views.dart';
import 'package:focusflow/shared/widgets/app_text_field.dart';
import 'package:focusflow/shared/widgets/dashed_border.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/design_harness.dart';

void main() {
  group('AppButton', () {
    testWidgets('enabled: tappable, 48dp minimum, labelled', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        themedApp(
          Center(
            child: AppButton(label: 'Start focus', onPressed: () => taps++),
          ),
        ),
      );
      await tester.tap(find.text('Start focus'));
      expect(taps, 1);
      final size = tester.getSize(find.byType(FilledButton));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(find.byType(DashedBorderPainter), findsNothing);
    });

    testWidgets('disabled: no tap, dashed outline, visible + spoken reason', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        themedApp(
          const Center(
            child: AppButton(
              label: 'Start focus',
              onPressed: null,
              disabledReason: 'Fix the highlighted value to start.',
            ),
          ),
        ),
      );
      expect(find.text('Fix the highlighted value to start.'), findsOneWidget);
      final paint = tester.widgetList<CustomPaint>(find.byType(CustomPaint));
      expect(
        paint.any((p) => p.foregroundPainter is DashedBorderPainter),
        isTrue,
      );
      final node = tester.getSemantics(find.byType(FilledButton));
      expect(node.flagsCollection.isEnabled, Tristate.isFalse);
      expect(node.hint, contains('Fix the highlighted value'));
      // Disabled is not opacity: uses the disabled fill token.
      final ctx = tester.element(find.text('Start focus'));
      final bg = tester
          .widget<FilledButton>(find.byType(FilledButton))
          .style!
          .backgroundColor!
          .resolve({WidgetState.disabled});
      expect(bg, FocusFlowTokens.of(ctx).disabledFill);
      handle.dispose();
    });

    testWidgets('loading: ignores repeated taps and announces progress', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        themedApp(
          Center(
            child: AppButton(
              label: 'Start focus',
              loading: true,
              onPressed: () => taps++,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Start focus'));
      await tester.tap(find.text('Start focus'));
      expect(taps, 0);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(FilledButton)).value,
        'In progress',
      );
      handle.dispose();
    });

    testWidgets('keyboard focus shows an outer ring', (tester) async {
      await tester.pumpWidget(
        themedApp(
          Center(
            child: AppButton(label: 'Go', onPressed: () {}),
          ),
        ),
      );
      final style = Theme.of(tester.element(find.text('Go')))
          .filledButtonTheme
          .style!;
      final focused = style.side!.resolve({WidgetState.focused});
      expect(focused, isNotNull);
      expect(focused!.strokeAlign, BorderSide.strokeAlignOutside);
      expect(style.side!.resolve(<WidgetState>{}), isNull);
    });

    testWidgets('destructive uses the error token', (tester) async {
      await tester.pumpWidget(
        themedApp(
          Center(
            child: AppButton(
              label: 'Stop',
              variant: AppButtonVariant.destructive,
              onPressed: () {},
            ),
          ),
        ),
      );
      final t = FocusFlowTokens.of(tester.element(find.text('Stop')));
      final style = tester
          .widget<OutlinedButton>(find.byType(OutlinedButton))
          .style!;
      expect(style.foregroundColor!.resolve({}), t.error);
      expect(style.side!.resolve({})!.color, t.error);
    });

    testWidgets('AppIconButton requires and exposes a label', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        themedApp(
          Center(
            child: AppIconButton(
              icon: Icons.skip_next,
              label: 'Next',
              onPressed: () {},
            ),
          ),
        ),
      );
      expect(find.byTooltip('Next'), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });

  group('AppNumberStepper', () {
    Widget stepper(int? value, ValueChanged<int?> onChanged, {String? error}) =>
        themedApp(
          Padding(
            padding: const EdgeInsets.all(16),
            child: AppNumberStepper(
              label: 'Cycles',
              unit: 'cycles',
              value: value,
              min: 1,
              max: 20,
              errorText: error,
              onChanged: onChanged,
            ),
          ),
        );

    testWidgets('steps within bounds and disables at the bound', (
      tester,
    ) async {
      int? got;
      await tester.pumpWidget(stepper(19, (v) => got = v));
      await tester.tap(find.byTooltip('Increase cycles'));
      expect(got, 20);
      await tester.pumpWidget(stepper(20, (v) => got = v));
      final inc = tester.widget<IconButton>(
        find.ancestor(
          of: find.byIcon(Icons.add),
          matching: find.byType(IconButton),
        ),
      );
      expect(inc.onPressed, isNull);
      final dec = tester.widget<IconButton>(
        find.ancestor(
          of: find.byIcon(Icons.remove),
          matching: find.byType(IconButton),
        ),
      );
      expect(dec.onPressed, isNotNull);
    });

    testWidgets('typed input reports parsed integers; digits only', (
      tester,
    ) async {
      final got = <int?>[];
      await tester.pumpWidget(stepper(4, got.add));
      await tester.enterText(find.byType(TextField), '12');
      await tester.enterText(find.byType(TextField), '');
      await tester.enterText(find.byType(TextField), '2.5');
      expect(got, [12, null, 25]); // '.' is filtered out
    });

    testWidgets('error text is shown and part of the field semantics', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(stepper(21, (_) {}, error: 'Use 1–20 cycles.'));
      expect(find.text('Use 1–20 cycles.'), findsOneWidget);
      expect(find.text('Allowed 1–20 cycles'), findsNothing);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      handle.dispose();
    });
  });

  testWidgets('AppTextField shows helper, then error', (tester) async {
    await tester.pumpWidget(
      themedApp(
        const Padding(
          padding: EdgeInsets.all(16),
          child: AppTextField(label: 'Name', helperText: '1–80 characters'),
        ),
      ),
    );
    expect(find.text('1–80 characters'), findsOneWidget);
    await tester.pumpWidget(
      themedApp(
        const Padding(
          padding: EdgeInsets.all(16),
          child: AppTextField(label: 'Name', errorText: 'Name is required.'),
        ),
      ),
    );
    expect(find.text('Name is required.'), findsOneWidget);
  });

  group('AppCard', () {
    testWidgets('selected + checked card is one radio-like node', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        themedApp(
          Center(
            child: AppCard(
              onTap: () {},
              selected: true,
              checked: true,
              semanticLabel: 'Classic, 25 minutes focus',
              child: const Text('Classic'),
            ),
          ),
        ),
      );
      final node = tester.getSemantics(
        find.bySemanticsLabel('Classic, 25 minutes focus'),
      );
      expect(node.flagsCollection.isChecked, CheckedState.isTrue);
      expect(node.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
      handle.dispose();
    });

    testWidgets('high contrast: no shadow, outline border', (tester) async {
      await tester.pumpWidget(
        themedApp(
          const Center(child: AppCard(child: Text('x'))),
          theme: ThemeRegistry.highContrastLight,
        ),
      );
      final box = tester.widget<DecoratedBox>(
        find
            .ancestor(of: find.text('x'), matching: find.byType(DecoratedBox))
            .last,
      );
      final deco = box.decoration as BoxDecoration;
      expect(deco.boxShadow, isEmpty);
      expect((deco.border! as Border).top.width, 2);
    });
  });

  testWidgets('AppSettingsTile.toggle: whole row toggles, one switch node', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    bool? value;
    await tester.pumpWidget(
      themedApp(
        AppSettingsTile.toggle(
          icon: Icons.light_mode_outlined,
          title: 'Keep screen awake',
          value: false,
          onChanged: (v) => value = v,
        ),
      ),
    );
    await tester.tap(find.text('Keep screen awake'));
    expect(value, isTrue);
    final node = tester.getSemantics(find.text('Keep screen awake'));
    expect(node.flagsCollection.isToggled, Tristate.isFalse);
    expect(node.label, contains('Keep screen awake'));
    expect(
      tester.getSize(find.byType(AppSettingsTile)).height,
      greaterThanOrEqualTo(56),
    );
    handle.dispose();
  });

  group('showAppSheet', () {
    Future<void> open(WidgetTester tester, {bool reduce = false}) async {
      await tester.pumpWidget(
        themedApp(
          Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showAppSheet<bool>(
                  context: context,
                  title: 'End this session?',
                  message: 'The timer is still running.',
                  actions: const [
                    AppDialogAction(
                      label: 'Keep going',
                      result: false,
                      variant: AppButtonVariant.primary,
                    ),
                    AppDialogAction(
                      label: 'End session',
                      result: true,
                      variant: AppButtonVariant.destructive,
                    ),
                  ],
                ),
                child: const Text('open'),
              ),
            ),
          ),
          reduceMotion: reduce,
        ),
      );
      await tester.tap(find.text('open'));
    }

    testWidgets('portrait: bottom sheet', (tester) async {
      setViewport(tester, const Size(390, 844));
      await open(tester);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('End session'), findsOneWidget);
    });

    testWidgets('landscape: centred dialog capped at 460dp', (tester) async {
      setViewport(tester, const Size(844, 390));
      await open(tester);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(Dialog), findsOneWidget);
      expect(tester.getSize(find.byType(Dialog)).width, lessThanOrEqualTo(460));
      await tester.tap(find.text('Keep going'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('reduced motion: the sheet is fully shown after one frame', (
      tester,
    ) async {
      setViewport(tester, const Size(844, 390));
      await open(tester, reduce: true);
      await tester.pump(); // route push
      await tester.pump(); // first frame: no transition
      final fade = find.ancestor(
        of: find.text('End this session?'),
        matching: find.byType(FadeTransition),
      );
      for (final f in tester.widgetList<FadeTransition>(fade)) {
        expect(f.opacity.value, 1);
      }
      expect(find.text('End this session?'), findsOneWidget);
    });
  });

  testWidgets('state views: empty action, error live region, loading label', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var scans = 0;
    await tester.pumpWidget(
      themedApp(
        ListView(
          children: [
            AppEmptyState(
              title: 'No songs yet',
              message: 'Scan or import.',
              actionLabel: 'Scan for music',
              onAction: () => scans++,
            ),
            const AppErrorState(
              title: 'Access denied',
              message: 'Timer still works.',
            ),
            const AppLoadingState(label: 'Scanning music…'),
            const AppProgressIndicator(
              semanticsLabel: 'Scan progress',
              value: 0.5,
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Scan for music'));
    expect(scans, 1);
    expect(find.bySemanticsLabel('Scanning music…'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Scan progress')).value,
      '50%',
    );
    handle.dispose();
  });
}
