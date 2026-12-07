/// Pure audio arbitration policy (Phase 7, docs/AUDIO_INTEGRATION.md §4).
///
/// Maps the committed timer window, playback ownership, sticky user/system
/// holds and safety flags to the desired music gate and cue eligibility.
/// No Flutter, Riverpod, plugin or I/O imports: every decision is a pure
/// function so the whole truth table is unit-testable.
///
/// Priority (highest first): OS/safety interruptions, countdown cue, focus
/// music, standalone music. Priority never overrides OS mute, focus denial,
/// volume or route safety.
library;

/// Where the session is, as far as audio is concerned. Derived from the
/// committed session state (never from a widget timer).
enum AudioWindow {
  /// No session: Phase 6 standalone rules apply.
  none,

  /// A Start is being committed or the startup restore is still loading:
  /// ownership is reserved, nothing plays.
  reserved,

  /// Cold recovery awaiting Resume / End: silent, no autonomous play.
  recovery,

  /// Running focus with more than five seconds left.
  focus,

  /// Running focus, 5..1 s left.
  focusWarning,

  /// Running break with more than five seconds left.
  breakPhase,

  /// Running break, 5..1 s left.
  breakWarning,

  /// Timer paused (any phase).
  paused,

  /// Completed (summary shown) or being cleaned up.
  terminal,
}

/// Why focus music is not playing (or `none` when it may play). Also the
/// source of the active-screen status text.
enum MusicBlock {
  none,
  noSession,
  starting,
  timerOnly,
  restoring,
  recovery,
  timerPaused,
  warning,
  breakPhase,
  finalBreak,
  userHold,
  systemHold,
  unavailable,
  silenceUnconfirmed,
  terminal,
}

class AudioPolicyInput {
  const AudioPolicyInput({
    required this.window,
    this.isFinalPhase = false,
    this.hasFocusQueue = false,
    this.musicUnavailable = false,
    this.restoring = false,
    this.userHold = false,
    this.systemHold = false,
    this.silenceUnconfirmed = false,
    this.cueSafetyHold = false,
  });

  final AudioWindow window;

  /// The current phase is the final break (music is finished).
  final bool isFinalPhase;

  /// The immutable session snapshot holds at least one track.
  final bool hasFocusQueue;

  /// Every candidate failed or media access is off (bounded skip halted).
  final bool musicUnavailable;

  /// A recovered session's playback snapshot is still being read.
  final bool restoring;

  /// Sticky: the user (in-app, notification, headset) paused music.
  final bool userHold;

  /// Sticky: an unsafe OS interruption (call, focus loss, duck, noisy route)
  /// paused music. Cleared only by an explicit in-app Resume music.
  final bool systemHold;

  /// Silence could not be confirmed (stop/pause/mute timed out): new
  /// playback and cues stay blocked until it is.
  final bool silenceUnconfirmed;

  /// An interruption is in progress or the output route just became unsafe:
  /// cues are visual only.
  final bool cueSafetyHold;
}

class AudioDecision {
  const AudioDecision({
    required this.reserveOwnership,
    required this.musicGateOpen,
    required this.block,
    required this.cueWindow,
    required this.cuesAllowed,
    required this.canPauseMusic,
    required this.canResumeMusic,
    required this.navigationAllowed,
  });

  /// Standalone playback is blocked; the session owns the music engine.
  final bool reserveOwnership;

  /// Focus music may play now. When `false` every pending start, resume and
  /// auto-advance must be invalidated.
  final bool musicGateOpen;
  final MusicBlock block;

  /// Inside a 5..1 s warning window (music must be silent here even when
  /// cues are disabled or muted).
  final bool cueWindow;

  /// Safety allows an audible cue (the event still needs `audible`, a
  /// non-zero gain, confirmed silence and a current token).
  final bool cuesAllowed;

  /// The in-app "Pause music" action is meaningful.
  final bool canPauseMusic;

  /// The in-app "Resume music" action may clear a hold / retry now.
  final bool canResumeMusic;

  /// Seek / next / previous may change the focus entry (never autoplay).
  final bool navigationAllowed;
}

abstract final class AudioPolicy {
  static AudioDecision decide(AudioPolicyInput i) {
    final w = i.window;
    final reserve = w != AudioWindow.none && w != AudioWindow.terminal;
    final cueWindow =
        w == AudioWindow.focusWarning || w == AudioWindow.breakWarning;
    final block = _block(i);
    final eligibleFocus =
        w == AudioWindow.focus &&
        i.hasFocusQueue &&
        !i.restoring &&
        !i.silenceUnconfirmed;
    return AudioDecision(
      reserveOwnership: reserve,
      musicGateOpen: block == MusicBlock.none,
      block: block,
      cueWindow: cueWindow,
      cuesAllowed: cueWindow && !i.cueSafetyHold && !i.silenceUnconfirmed,
      canPauseMusic: block == MusicBlock.none,
      canResumeMusic:
          eligibleFocus && (i.userHold || i.systemHold || i.musicUnavailable),
      navigationAllowed: eligibleFocus && !i.musicUnavailable,
    );
  }

  static MusicBlock _block(AudioPolicyInput i) {
    switch (i.window) {
      case AudioWindow.none:
        return MusicBlock.noSession;
      case AudioWindow.reserved:
        return MusicBlock.starting;
      case AudioWindow.recovery:
        return MusicBlock.recovery;
      case AudioWindow.terminal:
        return MusicBlock.terminal;
      case AudioWindow.paused:
      case AudioWindow.breakPhase:
      case AudioWindow.breakWarning:
      case AudioWindow.focusWarning:
      case AudioWindow.focus:
        break;
    }
    if (!i.hasFocusQueue) return MusicBlock.timerOnly;
    switch (i.window) {
      case AudioWindow.paused:
        return MusicBlock.timerPaused;
      case AudioWindow.breakPhase:
      case AudioWindow.breakWarning:
        return i.isFinalPhase ? MusicBlock.finalBreak : MusicBlock.breakPhase;
      case AudioWindow.focusWarning:
        return MusicBlock.warning;
      default:
        break;
    }
    if (i.restoring) return MusicBlock.restoring;
    if (i.silenceUnconfirmed) return MusicBlock.silenceUnconfirmed;
    if (i.systemHold) return MusicBlock.systemHold;
    if (i.userHold) return MusicBlock.userHold;
    if (i.musicUnavailable) return MusicBlock.unavailable;
    return MusicBlock.none;
  }

  /// Final eligibility of one cue after every asynchronous boundary
  /// (docs/AUDIO_INTEGRATION.md §6). [remainingMs] is the current monotonic
  /// remainder of the phase the token belongs to.
  static CueVerdict cueVerdict({
    required bool current,
    required int remainingMs,
    required int seconds,
    required int cueMs,
    required bool audible,
    required double gain,
    required bool safetyHold,
    required bool silenceConfirmed,
  }) {
    if (!current) return CueVerdict.stale;
    if (!audible) return CueVerdict.disabled;
    if (!(gain > 0)) return CueVerdict.muted;
    if (safetyHold) return CueVerdict.unsafe;
    final shown = remainingMs <= 0 ? 0 : (remainingMs + 999) ~/ 1000;
    // The cue must still belong to its second and finish inside it (and
    // inside the phase): no late beep bleeding into the next tick.
    if (shown != seconds || remainingMs - (seconds - 1) * 1000 < cueMs) {
      return CueVerdict.late;
    }
    if (!silenceConfirmed) return CueVerdict.noSilence;
    return CueVerdict.play;
  }
}

enum CueVerdict {
  play,

  /// Session, phase or revision moved on.
  stale,

  /// The eligible second (or the time to finish inside it) has passed.
  late,

  /// Cues disabled for this session (visual warning only).
  disabled,

  /// Cue gain is zero (visual warning only).
  muted,

  /// Interruption or unsafe route: visual only.
  unsafe,

  /// Music silence could not be confirmed: suppressed, reported degraded.
  noSilence,
}
