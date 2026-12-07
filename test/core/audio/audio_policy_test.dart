import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/audio/audio_policy.dart';

/// Phase 7 pure arbitration policy: the PRD §5 / Architecture §4 truth
/// table (T07/T08/T25/T29, A04) and cue eligibility after async boundaries
/// (T09/T10/T11, A01).
void main() {
  AudioDecision d(
    AudioWindow w, {
    bool queue = true,
    bool finalPhase = false,
    bool unavailable = false,
    bool restoring = false,
    bool user = false,
    bool system = false,
    bool noSilence = false,
    bool safety = false,
  }) => AudioPolicy.decide(
    AudioPolicyInput(
      window: w,
      hasFocusQueue: queue,
      isFinalPhase: finalPhase,
      musicUnavailable: unavailable,
      restoring: restoring,
      userHold: user,
      systemHold: system,
      silenceUnconfirmed: noSilence,
      cueSafetyHold: safety,
    ),
  );

  group('music gate truth table', () {
    test('only running focus > 5 s with a queue and no hold opens', () {
      for (final w in AudioWindow.values) {
        expect(d(w).musicGateOpen, w == AudioWindow.focus, reason: '$w');
      }
    });

    test('block reasons per window', () {
      expect(d(AudioWindow.none).block, MusicBlock.noSession);
      expect(d(AudioWindow.reserved).block, MusicBlock.starting);
      expect(d(AudioWindow.recovery).block, MusicBlock.recovery);
      expect(d(AudioWindow.terminal).block, MusicBlock.terminal);
      expect(d(AudioWindow.paused).block, MusicBlock.timerPaused);
      expect(d(AudioWindow.focusWarning).block, MusicBlock.warning);
      expect(d(AudioWindow.breakPhase).block, MusicBlock.breakPhase);
      expect(d(AudioWindow.breakWarning).block, MusicBlock.breakPhase);
      expect(
        d(AudioWindow.breakPhase, finalPhase: true).block,
        MusicBlock.finalBreak,
      );
      expect(d(AudioWindow.focus).block, MusicBlock.none);
    });

    test('timer-only session: never music, cues still eligible', () {
      for (final w in [
        AudioWindow.focus,
        AudioWindow.focusWarning,
        AudioWindow.breakWarning,
        AudioWindow.paused,
      ]) {
        final r = d(w, queue: false);
        expect(r.block, MusicBlock.timerOnly);
        expect(r.musicGateOpen, isFalse);
        expect(r.canResumeMusic, isFalse);
        expect(r.navigationAllowed, isFalse);
      }
      expect(d(AudioWindow.focusWarning, queue: false).cuesAllowed, isTrue);
    });

    test('holds keep music off in focus; precedence system > user', () {
      expect(d(AudioWindow.focus, user: true).block, MusicBlock.userHold);
      expect(d(AudioWindow.focus, system: true).block, MusicBlock.systemHold);
      expect(
        d(AudioWindow.focus, user: true, system: true).block,
        MusicBlock.systemHold,
      );
      expect(d(AudioWindow.focus, user: true).musicGateOpen, isFalse);
      expect(
        d(AudioWindow.focus, unavailable: true).block,
        MusicBlock.unavailable,
      );
      expect(d(AudioWindow.focus, restoring: true).block, MusicBlock.restoring);
      expect(
        d(AudioWindow.focus, noSilence: true, user: true).block,
        MusicBlock.silenceUnconfirmed,
      );
    });

    test('phase blocks win over holds for display (break stays break)', () {
      expect(
        d(AudioWindow.breakPhase, user: true).block,
        MusicBlock.breakPhase,
      );
      expect(d(AudioWindow.paused, system: true).block, MusicBlock.timerPaused);
      expect(d(AudioWindow.focusWarning, user: true).block, MusicBlock.warning);
    });

    test('ownership is reserved for every session window but terminal', () {
      for (final w in AudioWindow.values) {
        expect(
          d(w).reserveOwnership,
          w != AudioWindow.none && w != AudioWindow.terminal,
          reason: '$w',
        );
      }
    });
  });

  group('in-app music actions (A04, T25)', () {
    test('Resume music only in eligible focus with a hold or a failure', () {
      expect(d(AudioWindow.focus).canResumeMusic, isFalse);
      expect(d(AudioWindow.focus, user: true).canResumeMusic, isTrue);
      expect(d(AudioWindow.focus, system: true).canResumeMusic, isTrue);
      expect(d(AudioWindow.focus, unavailable: true).canResumeMusic, isTrue);
      for (final w in [
        AudioWindow.focusWarning,
        AudioWindow.breakPhase,
        AudioWindow.breakWarning,
        AudioWindow.paused,
        AudioWindow.recovery,
        AudioWindow.reserved,
      ]) {
        expect(d(w, user: true).canResumeMusic, isFalse, reason: '$w');
      }
      expect(
        d(AudioWindow.focus, user: true, restoring: true).canResumeMusic,
        isFalse,
      );
      expect(
        d(AudioWindow.focus, user: true, noSilence: true).canResumeMusic,
        isFalse,
      );
    });

    test('Pause music only while music may play', () {
      expect(d(AudioWindow.focus).canPauseMusic, isTrue);
      expect(d(AudioWindow.focus, user: true).canPauseMusic, isFalse);
      expect(d(AudioWindow.breakPhase).canPauseMusic, isFalse);
    });

    test('navigation in eligible focus even when held; never elsewhere', () {
      expect(d(AudioWindow.focus).navigationAllowed, isTrue);
      expect(d(AudioWindow.focus, user: true).navigationAllowed, isTrue);
      expect(
        d(AudioWindow.focus, unavailable: true).navigationAllowed,
        isFalse,
      );
      for (final w in [
        AudioWindow.focusWarning,
        AudioWindow.breakPhase,
        AudioWindow.breakWarning,
        AudioWindow.paused,
        AudioWindow.recovery,
      ]) {
        expect(d(w).navigationAllowed, isFalse, reason: '$w');
      }
    });
  });

  group('cue window', () {
    test('warning windows only; safety and unconfirmed silence suppress', () {
      expect(d(AudioWindow.focusWarning).cueWindow, isTrue);
      expect(d(AudioWindow.breakWarning).cueWindow, isTrue);
      expect(d(AudioWindow.focus).cueWindow, isFalse);
      expect(d(AudioWindow.paused).cueWindow, isFalse);
      expect(d(AudioWindow.focusWarning).cuesAllowed, isTrue);
      expect(d(AudioWindow.focusWarning, safety: true).cuesAllowed, isFalse);
      expect(d(AudioWindow.breakWarning, noSilence: true).cuesAllowed, isFalse);
      // Music is closed in the warning even with cues suppressed (T29).
      expect(d(AudioWindow.focusWarning, safety: true).musicGateOpen, isFalse);
    });
  });

  group('cue verdict after async boundaries', () {
    CueVerdict v({
      bool current = true,
      int remainingMs = 4900,
      int seconds = 5,
      bool audible = true,
      double gain = 1,
      bool safety = false,
      bool silent = true,
    }) => AudioPolicy.cueVerdict(
      current: current,
      remainingMs: remainingMs,
      seconds: seconds,
      cueMs: 120,
      audible: audible,
      gain: gain,
      safetyHold: safety,
      silenceConfirmed: silent,
    );

    test('plays inside its own second with room to finish', () {
      expect(v(), CueVerdict.play);
      expect(v(remainingMs: 5000), CueVerdict.play);
      expect(v(remainingMs: 4120), CueVerdict.play);
      expect(v(remainingMs: 120, seconds: 1), CueVerdict.play);
    });

    test('late: second passed or no room before the next tick', () {
      expect(v(remainingMs: 4000), CueVerdict.late);
      expect(v(remainingMs: 4119), CueVerdict.late);
      expect(v(remainingMs: 119, seconds: 1), CueVerdict.late);
      expect(v(remainingMs: 0, seconds: 1), CueVerdict.late);
      expect(v(remainingMs: 2500, seconds: 5), CueVerdict.late);
    });

    test('stale, disabled, muted, unsafe and unconfirmed silence', () {
      expect(v(current: false), CueVerdict.stale);
      expect(v(audible: false), CueVerdict.disabled);
      expect(v(gain: 0), CueVerdict.muted);
      expect(v(gain: double.nan), CueVerdict.muted);
      expect(v(safety: true), CueVerdict.unsafe);
      expect(v(silent: false), CueVerdict.noSilence);
    });
  });
}
