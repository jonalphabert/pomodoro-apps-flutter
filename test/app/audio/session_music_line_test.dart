import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/audio/audio_coordinator.dart';
import 'package:focusflow/app/audio/focus_audio_state.dart';
import 'package:focusflow/app/audio/session_music_line.dart';
import 'package:focusflow/core/design/design_system.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/design_harness.dart';

/// Phase 7 active-screen music line (docs/AUDIO_INTEGRATION.md §10):
/// separate pause wording per cause, 48dp controls, all themes, 200% text.
class _FixedAudio extends AudioCoordinator {
  _FixedAudio(this.fixed);
  final FocusAudioState fixed;
  int pauses = 0;
  int resumes = 0;

  @override
  FocusAudioState build() => fixed;

  @override
  bool pauseMusic() {
    pauses++;
    return true;
  }

  @override
  bool resumeMusic() {
    resumes++;
    return true;
  }
}

void main() {
  late _FixedAudio audio;

  Future<void> pump(
    WidgetTester tester,
    FocusAudioState s, {
    AppThemeDefinition theme = ThemeRegistry.light,
    double textScale = 1,
  }) async {
    audio = _FixedAudio(s);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [audioCoordinatorProvider.overrideWith(() => audio)],
        child: themedApp(
          const Padding(padding: EdgeInsets.all(16), child: SessionMusicLine()),
          theme: theme,
          textScale: textScale,
        ),
      ),
    );
    await tester.pump();
  }

  const title = 'Quiet Hours';

  test('each pause cause has its own wording', () {
    String line(FocusMusicStatus st) =>
        musicLineText(FocusAudioState(status: st, trackTitle: title));
    expect(line(FocusMusicStatus.pausedForCue), 'Music paused for cue');
    expect(line(FocusMusicStatus.pausedForBreak), '$title · paused for break');
    expect(line(FocusMusicStatus.finished), 'Music finished for this session');
    expect(
      line(FocusMusicStatus.pausedWithTimer),
      '$title · paused with timer',
    );
    expect(line(FocusMusicStatus.pausedByUser), '$title · paused by you');
    expect(line(FocusMusicStatus.pausedBySystem), '$title · paused by system');
    expect(line(FocusMusicStatus.recoveryPending), '$title · waiting for you');
    expect(line(FocusMusicStatus.timerOnly), 'Timer only · no playlist');
    final all = {
      for (final st in FocusMusicStatus.values)
        if (st != FocusMusicStatus.hidden) line(st),
    };
    expect(
      all.length,
      FocusMusicStatus.values.length - 1,
      reason: 'no two states share a line',
    );
  });

  testWidgets('playing: Pause music calls the coordinator', (tester) async {
    await pump(
      tester,
      const FocusAudioState(
        status: FocusMusicStatus.playing,
        trackTitle: title,
        canPauseMusic: true,
      ),
    );
    expect(find.text(title), findsOneWidget);
    await tester.tap(find.text('Pause music'));
    expect(audio.pauses, 1);
    expect(
      tester.getSize(find.widgetWithText(OutlinedButton, "Pause music")).height,
      greaterThanOrEqualTo(48),
    );
  });

  testWidgets('paused by you: Resume music; 48dp target', (tester) async {
    await pump(
      tester,
      const FocusAudioState(
        status: FocusMusicStatus.pausedByUser,
        trackTitle: title,
        canResumeMusic: true,
      ),
    );
    expect(find.text('$title · paused by you'), findsOneWidget);
    final button = find.widgetWithText(OutlinedButton, "Resume music");
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    await tester.tap(find.text('Resume music'));
    expect(audio.resumes, 1);
  });

  testWidgets('break / cue: disabled "Music off" with an accessible reason', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(
      tester,
      const FocusAudioState(
        status: FocusMusicStatus.pausedForCue,
        trackTitle: title,
      ),
    );
    expect(find.text('Music paused for cue'), findsOneWidget);
    expect(find.text('Music off'), findsOneWidget);
    expect(find.bySemanticsLabel(SessionMusicLine.offLabel), findsOneWidget);
    await tester.tap(find.text('Music off'), warnIfMissed: false);
    expect(audio.pauses + audio.resumes, 0);
    handle.dispose();
  });

  testWidgets('timer only: no button', (tester) async {
    await pump(
      tester,
      const FocusAudioState(status: FocusMusicStatus.timerOnly),
    );
    expect(find.text('Timer only · no playlist'), findsOneWidget);
    expect(find.text('Music off'), findsNothing);
    expect(find.text('Pause music'), findsNothing);
  });

  testWidgets('hidden (no session): renders nothing', (tester) async {
    await pump(tester, const FocusAudioState());
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('system pause and cue issue show reasons as captions', (
    tester,
  ) async {
    await pump(
      tester,
      const FocusAudioState(
        status: FocusMusicStatus.pausedBySystem,
        trackTitle: title,
        canResumeMusic: true,
        systemReason: 'Headphones disconnected.',
        cueIssue: CueIssue.blockedBySystem,
      ),
    );
    expect(find.text('Headphones disconnected.'), findsOneWidget);
    expect(find.text('Countdown sound blocked by the system'), findsOneWidget);
  });

  for (final theme in ThemeRegistry.all) {
    testWidgets('${theme.displayName} at 200% text: no overflow', (
      tester,
    ) async {
      setViewport(tester, const Size(360, 640));
      await pump(
        tester,
        const FocusAudioState(
          status: FocusMusicStatus.pausedBySystem,
          trackTitle: 'A very long track title that must ellipsize cleanly',
          canResumeMusic: true,
          systemReason: 'Paused for a call or another app.',
          cueIssue: CueIssue.silenceUnconfirmed,
        ),
        theme: theme,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Resume music'), findsOneWidget);
    });
  }
}
