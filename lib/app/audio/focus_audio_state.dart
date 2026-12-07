/// UI-facing state of session audio (Phase 7, docs/AUDIO_INTEGRATION.md
/// §10). Built only by the AudioCoordinator; widgets select slices.
library;

/// What the active-screen music line says. Distinguishes "a play request
/// was sent" (loading) from observed playback (playing).
enum FocusMusicStatus {
  /// No session (nothing to show).
  hidden,

  /// No focus playlist in this session.
  timerOnly,

  /// Ownership handoff or recovered checkpoint still being prepared.
  starting,

  /// Cold recovery waiting for Resume / End.
  recoveryPending,

  /// Play requested, not yet observed playing.
  loading,
  playing,

  /// 5..1 s warning: paused before the cue.
  pausedForCue,
  pausedForBreak,

  /// Final break: music is done for this session.
  finished,
  pausedWithTimer,

  /// Held by the user (in-app, notification, headset): explicit resume.
  pausedByUser,

  /// Held after a call, another app, a duck request or a lost route.
  pausedBySystem,

  /// Every candidate failed or media access is off.
  unavailable,

  /// Silence could not be confirmed: muted, music and cues blocked.
  degraded,
}

/// Why the last countdown cue (in this session) was not audible. The
/// visual warning is always shown regardless.
enum CueIssue {
  /// The bundled cue could not be prepared (visual only this session).
  assetUnavailable,

  /// The OS refused audio focus or an interruption/unsafe route is active.
  blockedBySystem,

  /// Music silence could not be confirmed before the cue.
  silenceUnconfirmed,
}

class FocusAudioState {
  const FocusAudioState({
    this.status = FocusMusicStatus.hidden,
    this.trackTitle,
    this.canPauseMusic = false,
    this.canResumeMusic = false,
    this.systemReason,
    this.unavailableReason,
    this.cueIssue,
    this.checkpointUnsaved = false,
  });

  final FocusMusicStatus status;

  /// Sanitised catalogue title of the current focus entry.
  final String? trackTitle;
  final bool canPauseMusic;
  final bool canResumeMusic;

  /// For [FocusMusicStatus.pausedBySystem]: short reason text.
  final String? systemReason;

  /// For [FocusMusicStatus.unavailable]: short reason text.
  final String? unavailableReason;
  final CueIssue? cueIssue;

  /// The last focus playback checkpoint could not be saved (timer is
  /// unaffected; a cold recovery may resume from an older position).
  final bool checkpointUnsaved;

  @override
  bool operator ==(Object other) =>
      other is FocusAudioState &&
      other.status == status &&
      other.trackTitle == trackTitle &&
      other.canPauseMusic == canPauseMusic &&
      other.canResumeMusic == canResumeMusic &&
      other.systemReason == systemReason &&
      other.unavailableReason == unavailableReason &&
      other.cueIssue == cueIssue &&
      other.checkpointUnsaved == checkpointUnsaved;

  @override
  int get hashCode => Object.hash(
    status,
    trackTitle,
    canPauseMusic,
    canResumeMusic,
    systemReason,
    unavailableReason,
    cueIssue,
    checkpointUnsaved,
  );
}
