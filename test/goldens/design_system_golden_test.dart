// Representative visual regression images (Phase 3 §23). Deterministic: fixed
// viewport, DPR 1, text scale 1, the flutter_test font, sample data only.
//
// Generate/compare ONLY inside the Docker dev container (Linux rendering);
// images from another OS will differ. Never regenerate just to make a failing
// test pass: inspect the diff in test/goldens/failures/ first.
//   docker compose run --rm dev flutter test --update-goldens test/goldens
@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/design/design_system.dart';
import 'package:focusflow/features/pomodoro/presentation/widgets/active_session_layout.dart';
import 'package:focusflow/features/pomodoro/presentation/widgets/countdown_display.dart';
import 'package:focusflow/features/pomodoro/presentation/widgets/phase_visual.dart';
import 'package:focusflow/features/pomodoro/presentation/widgets/session_progress.dart';
import 'package:focusflow/features/themes/presentation/theme_preview_card.dart';
import 'package:focusflow/shared/widgets/app_button.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/design_harness.dart';

const _segments = [
  SessionSegment(PhaseVisual.focus, Duration(minutes: 25)),
  SessionSegment(PhaseVisual.shortBreak, Duration(minutes: 5)),
  SessionSegment(PhaseVisual.focus, Duration(minutes: 25)),
  SessionSegment(PhaseVisual.finalBreak, Duration(minutes: 5)),
];

Widget _active({bool warning = false}) => ActiveSessionLayout(
  phase: const PhaseChip(phase: PhaseVisual.focus),
  clock: CountdownDisplay(
    remaining: warning
        ? const Duration(seconds: 4)
        : const Duration(minutes: 18, seconds: 42),
    phase: PhaseVisual.focus,
    warningLabel: warning ? 'Break in 4s' : null,
  ),
  progress: SessionBar(
    segments: _segments,
    currentIndex: 0,
    currentProgress: warning ? 0.99 : 0.25,
    warning: warning,
  ),
  info: const Text('Cycle 1 of 2 · Next: Break 5 min'),
  controls: SessionControls(paused: false, onPauseResume: () {}, onStop: () {}),
);

Widget _buttons() => Padding(
  padding: const EdgeInsets.all(16),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppButton(
        label: 'Start focus',
        icon: Icons.play_arrow,
        size: AppButtonSize.large,
        expand: true,
        onPressed: () {},
      ),
      const SizedBox(height: 8),
      const AppButton(
        label: "Can't start yet",
        size: AppButtonSize.large,
        expand: true,
        onPressed: null,
        disabledReason: 'Fix the highlighted value to start.',
      ),
      const SizedBox(height: 8),
      AppButton(
        label: 'Starting',
        size: AppButtonSize.large,
        expand: true,
        loading: true,
        onPressed: () {},
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          AppButton(
            label: 'Keep going',
            variant: AppButtonVariant.secondary,
            onPressed: () {},
          ),
          AppButton(
            label: 'Stop',
            variant: AppButtonVariant.destructive,
            onPressed: () {},
          ),
        ],
      ),
    ],
  ),
);

void main() {
  testWidgets('theme previews (all five)', (tester) async {
    setViewport(tester, const Size(390, 520));
    await tester.pumpWidget(
      themedApp(
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final d in ThemeRegistry.all)
                SizedBox(
                  width: 173,
                  child: ThemePreviewCard(
                    definition: d,
                    selected: d.id == ThemeIds.light,
                    onTap: () {},
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('theme_previews.png'),
    );
  });

  testWidgets('countdown across themes (running and warning)', (tester) async {
    setViewport(tester, const Size(400, 900));
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Column(
          children: [
            for (final (i, d) in ThemeRegistry.all.indexed)
              Expanded(
                child: Theme(
                  data: d.themeData,
                  child: ColoredBox(
                    color: d.tokens.background,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: CountdownDisplay(
                        remaining: i.isEven
                            ? const Duration(minutes: 24, seconds: 59)
                            : const Duration(hours: 1, minutes: 5),
                        phase: i == 1
                            ? PhaseVisual.shortBreak
                            : PhaseVisual.focus,
                        warningLabel: i == 3 ? 'Complete in 3s' : null,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    await expectLater(
      find.byType(Column).first,
      matchesGoldenFile('countdown_themes.png'),
    );
  });

  for (final d in [ThemeRegistry.light, ThemeRegistry.highContrastDark]) {
    testWidgets('button states (${d.id})', (tester) async {
      setViewport(tester, const Size(390, 360));
      await tester.pumpWidget(themedApp(_buttons(), theme: d));
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('buttons_${d.id}.png'),
      );
    });
  }

  testWidgets('active layout: landscape 844x390, dark, warning', (
    tester,
  ) async {
    setViewport(tester, const Size(844, 390));
    await tester.pumpWidget(
      themedApp(_active(warning: true), theme: ThemeRegistry.dark),
    );
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('active_landscape_dark.png'),
    );
  });

  testWidgets('active layout: compact portrait fallback 320x568, light', (
    tester,
  ) async {
    setViewport(tester, const Size(320, 568));
    await tester.pumpWidget(themedApp(_active()));
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('active_compact_light.png'),
    );
  });
}
