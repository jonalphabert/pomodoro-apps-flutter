// Display-only countdown, phase visuals and the Active layout skeleton
// (PRD §4; Design_System §3, §5; Testing T20/T21). No timer logic involved.
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/design/design_system.dart';
import 'package:focusflow/features/pomodoro/presentation/widgets/active_session_layout.dart';
import 'package:focusflow/features/pomodoro/presentation/widgets/countdown_display.dart';
import 'package:focusflow/features/pomodoro/presentation/widgets/countdown_format.dart';
import 'package:focusflow/features/pomodoro/presentation/widgets/phase_visual.dart';
import 'package:focusflow/features/pomodoro/presentation/widgets/session_progress.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/design_harness.dart';

void main() {
  group('formatting', () {
    test('MM:SS below one hour, H:MM:SS from one hour', () {
      expect(formatCountdown(const Duration(minutes: 25)), '25:00');
      expect(formatCountdown(const Duration(minutes: 4, seconds: 9)), '04:09');
      expect(
        formatCountdown(const Duration(minutes: 59, seconds: 59)),
        '59:59',
      );
      expect(formatCountdown(const Duration(hours: 1)), '1:00:00');
      expect(formatCountdown(const Duration(hours: 3)), '3:00:00');
      expect(
        formatCountdown(const Duration(hours: 1, minutes: 5, seconds: 7)),
        '1:05:07',
      );
    });

    test('rounds partial seconds up and never shows negative time', () {
      expect(formatCountdown(const Duration(milliseconds: 4001)), '00:05');
      expect(formatCountdown(const Duration(milliseconds: 1)), '00:01');
      expect(formatCountdown(Duration.zero), '00:00');
      expect(formatCountdown(const Duration(seconds: -3)), '00:00');
      expect(displaySeconds(const Duration(milliseconds: 59999)), 60);
    });

    test('template only depends on the MM:SS / H:MM:SS form', () {
      expect(countdownTemplate(const Duration(minutes: 12)), '00:00');
      expect(
        countdownTemplate(const Duration(minutes: 59, seconds: 59)),
        '00:00',
      );
      expect(countdownTemplate(const Duration(hours: 2)), '0:00:00');
    });

    test('accessible description', () {
      expect(
        describeRemaining(const Duration(minutes: 12, seconds: 4), 'Focus'),
        '12 minutes 4 seconds left in Focus',
      );
      expect(
        describeRemaining(const Duration(hours: 1, minutes: 1), 'Focus'),
        '1 hour 1 minute left in Focus',
      );
      expect(
        describeRemaining(const Duration(seconds: 1), 'Break'),
        '1 second left in Break',
      );
      expect(
        describeRemaining(Duration.zero, 'Final break'),
        '0 seconds left in Final break',
      );
    });
  });

  group('CountdownDisplay', () {
    Future<void> pump(
      WidgetTester tester, {
      Duration remaining = const Duration(minutes: 12, seconds: 4),
      String? warning,
      double textScale = 1,
      Size box = const Size(360, 200),
      bool paused = false,
    }) => tester.pumpWidget(
      themedApp(
        Center(
          child: SizedBox(
            width: box.width,
            height: box.height,
            child: CountdownDisplay(
              remaining: remaining,
              phase: PhaseVisual.focus,
              warningLabel: warning,
              paused: paused,
            ),
          ),
        ),
        textScale: textScale,
      ),
    );

    double fontSize(WidgetTester tester) =>
        tester.widget<Text>(find.byType(Text).first).style!.fontSize!;

    testWidgets('renders tabular digits with a queryable label', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      expect(find.text('12:04'), findsOneWidget);
      final style = tester.widget<Text>(find.text('12:04')).style!;
      expect(style.fontFeatures, contains(const FontFeature.tabularFigures()));
      expect(style.fontWeight, FontWeight.w600);
      expect(
        find.bySemanticsLabel('12 minutes 4 seconds left in Focus'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('long durations use H:MM:SS', (tester) async {
      await pump(tester, remaining: const Duration(hours: 2, minutes: 30));
      expect(find.text('2:30:00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('size is stable between ticks and clamped to 160', (
      tester,
    ) async {
      await pump(tester, box: const Size(1000, 600));
      expect(fontSize(tester), AppSizes.timerMax);
      await pump(
        tester,
        box: const Size(1000, 600),
        remaining: const Duration(minutes: 8, seconds: 11),
      );
      expect(fontSize(tester), AppSizes.timerMax);
    });

    testWidgets('shrinks below 64 only when the space requires it', (
      tester,
    ) async {
      await pump(tester, box: const Size(160, 90));
      expect(fontSize(tester), lessThan(AppSizes.timerMin));
      expect(tester.takeException(), isNull);
    });

    testWidgets('ignores the OS text scale (it already fills the space)', (
      tester,
    ) async {
      await pump(tester);
      final normal = tester.getSize(find.text('12:04'));
      await pump(tester, textScale: 2);
      expect(tester.getSize(find.text('12:04')), normal);
      expect(tester.takeException(), isNull);
    });

    testWidgets('warning slot is reserved: clock does not move', (
      tester,
    ) async {
      await pump(tester, remaining: const Duration(seconds: 6));
      final before = tester.getTopLeft(find.text('00:06'));
      await pump(
        tester,
        remaining: const Duration(seconds: 5),
        warning: 'Break in 5s',
      );
      expect(tester.getTopLeft(find.text('00:05')), before);
      expect(find.text('Break in 5s'), findsOneWidget);
      final t = FocusFlowTokens.of(tester.element(find.text('Break in 5s')));
      expect(
        tester.widget<Text>(find.text('Break in 5s')).style!.color,
        t.warning,
      );
    });

    testWidgets('paused is part of the label', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, paused: true);
      expect(
        find.bySemanticsLabel('12 minutes 4 seconds left in Focus, paused'),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  testWidgets('phase chip uses word + icon, not colour alone', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      themedApp(
        const Wrap(
          children: [
            PhaseChip(phase: PhaseVisual.focus),
            PhaseChip(phase: PhaseVisual.shortBreak, paused: true),
          ],
        ),
      ),
    );
    expect(find.text('Focus'), findsOneWidget);
    expect(find.byIcon(PhaseVisual.shortBreak.icon), findsOneWidget);
    expect(find.bySemanticsLabel('Break, paused'), findsOneWidget);
    handle.dispose();
  });

  test('session bar overall progress is to scale', () {
    const bar = SessionBar(
      segments: [
        SessionSegment(PhaseVisual.focus, Duration(minutes: 25)),
        SessionSegment(PhaseVisual.shortBreak, Duration(minutes: 5)),
      ],
      currentIndex: 1,
      currentProgress: 0.5,
    );
    expect(bar.overallProgress, closeTo(27.5 / 30, 1e-9));
  });

  group('ActiveSessionLayout', () {
    Widget layout() => ActiveSessionLayout(
      phase: const PhaseChip(phase: PhaseVisual.focus),
      clock: const CountdownDisplay(
        remaining: Duration(minutes: 18, seconds: 42),
        phase: PhaseVisual.focus,
      ),
      progress: const SessionBar(
        segments: [SessionSegment(PhaseVisual.focus, Duration(minutes: 25))],
        currentIndex: 0,
        currentProgress: 0.25,
      ),
      info: const Text('Cycle 1 of 2 · Next: Break 5 min'),
      controls: SessionControls(
        paused: false,
        onPauseResume: () {},
        onStop: () {},
      ),
    );

    for (final entry in viewports.entries) {
      testWidgets('fits ${entry.key} without overflow; controls reachable', (
        tester,
      ) async {
        setViewport(tester, entry.value);
        await tester.pumpWidget(themedApp(layout(), scaffold: true));
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Stop'));
        expect(find.text('Pause'), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
      });
    }

    testWidgets('200% text on small landscape: no overflow', (tester) async {
      setViewport(tester, const Size(640, 360));
      await tester.pumpWidget(themedApp(layout(), textScale: 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('large split layout puts controls beside the clock', (
      tester,
    ) async {
      setViewport(tester, const Size(1100, 700));
      await tester.pumpWidget(themedApp(layout()));
      final clock = tester.getCenter(find.text('18:42'));
      final stop = tester.getCenter(find.text('Stop'));
      expect(stop.dx, greaterThan(clock.dx));
    });
  });
}
