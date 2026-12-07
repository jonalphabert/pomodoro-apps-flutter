/// Pure Dart standalone player state and platform ports (Phase 6,
/// docs/MUSIC_PLAYER.md). No Flutter, plugin or MethodChannel imports.
library;

import 'playback_queue.dart';
import 'track.dart';

/// Logical playback owner (Architecture §4): `standalone` for explicit
/// player use, `pomodoro` for a session focus queue (Phase 7).
enum PlaybackOwner { none, standalone, pomodoro }

/// Mapped engine processing state. `playing` is a separate flag: a play
/// request while loading is not proof of audible output, and `completed`
/// is never active playback.
enum PlayerProcessing { idle, loading, buffering, ready, completed, error }

/// What the user asked for most recently. Kept separate from what the
/// engine reports (`observedPlaying`).
enum PlaybackIntent { none, play, pause }

enum PlaybackIssueKind {
  /// One entry was skipped (missing / revoked / corrupt / unreadable).
  skipped,

  /// Every entry of the traversal failed; playback stopped.
  allUnavailable,

  /// Media permission is off (MediaStore); nothing was marked missing.
  permissionOff,

  /// The OS refused audio focus (e.g. during a call).
  focusDenied,

  /// Paused because another app/call took audio focus or the headset was
  /// unplugged. Resume is always explicit.
  interrupted,

  /// A Pomodoro session is active: standalone playback is unavailable.
  blockedBySession,

  /// Stopping the engine did not confirm in time; it was muted instead and
  /// controls stay disabled until a stop succeeds.
  stopUnconfirmed,

  /// Music volume could not be saved; the previous value was restored.
  gainNotSaved,

  /// Unexpected engine failure that is not tied to one file.
  engineFailed,
}

class PlaybackIssue {
  const PlaybackIssue(this.kind, this.message);
  final PlaybackIssueKind kind;

  /// Sanitised user-facing text (never a path, URI or source key).
  final String message;

  @override
  String toString() => 'PlaybackIssue(${kind.name})';
}

/// Immutable standalone player state. Published to the UI and the system
/// media bridge from one place. Position is **not** part of it (it changes
/// continuously); read it from the position stream.
class PlayerState {
  const PlayerState({
    this.owner = PlaybackOwner.none,
    this.queue,
    this.currentTrack,
    this.duration,
    this.processing = PlayerProcessing.idle,
    this.observedPlaying = false,
    this.intent = PlaybackIntent.none,
    this.shuffle = false,
    this.repeat = PlaybackRepeat.off,
    this.gain = 0.8,
    this.issue,
    this.blockedBySession = false,
    this.sourceLabel,
  });

  static const idle = PlayerState();

  final PlaybackOwner owner;

  /// `null` = nothing loaded (mini-player hidden).
  final PlaybackQueue? queue;

  /// Display metadata of the current entry (sanitised catalogue values).
  final Track? currentTrack;

  /// Decoder duration when known, else the catalogue estimate, else null.
  final Duration? duration;
  final PlayerProcessing processing;

  /// Engine `playing` flag as observed. Only [isAudible] combines it with
  /// the processing state.
  final bool observedPlaying;
  final PlaybackIntent intent;

  /// Runtime preferences kept while the owner is alive (not persisted;
  /// defaults off/off per Database_local.md).
  final bool shuffle;
  final PlaybackRepeat repeat;

  /// Music gain 0..1 (settings.music_gain), applied to the music engine
  /// only — never to system volume or cues.
  final double gain;
  final PlaybackIssue? issue;

  /// A Pomodoro session reserves the engine (starting, active, recovery):
  /// standalone commands are rejected (docs/AUDIO_INTEGRATION.md §5).
  final bool blockedBySession;

  /// Where the queue came from ("Songs", playlist name); display only.
  final String? sourceLabel;

  bool get hasQueue => queue != null;

  /// Best evidence of audible playback we have (not a guarantee: the OS
  /// may still be muted).
  bool get isAudible =>
      observedPlaying &&
      (processing == PlayerProcessing.ready ||
          processing == PlayerProcessing.buffering);

  bool get isLoading =>
      processing == PlayerProcessing.loading ||
      processing == PlayerProcessing.buffering;

  /// The play/pause button shows "Pause" while the user wants playback.
  bool get showsPause => intent == PlaybackIntent.play;

  bool get canSeek =>
      hasQueue &&
      duration != null &&
      (processing == PlayerProcessing.ready ||
          processing == PlayerProcessing.buffering ||
          processing == PlayerProcessing.completed);

  bool get controlsEnabled =>
      !blockedBySession && issue?.kind != PlaybackIssueKind.stopUnconfirmed;

  bool get canSkipNext => hasQueue && controlsEnabled && queue!.canSkipNext;

  bool get canSkipPrevious => hasQueue && controlsEnabled;

  PlayerState copyWith({
    PlaybackOwner? owner,
    PlaybackQueue? Function()? queue,
    Track? Function()? currentTrack,
    Duration? Function()? duration,
    PlayerProcessing? processing,
    bool? observedPlaying,
    PlaybackIntent? intent,
    bool? shuffle,
    PlaybackRepeat? repeat,
    double? gain,
    PlaybackIssue? Function()? issue,
    bool? blockedBySession,
    String? Function()? sourceLabel,
  }) => PlayerState(
    owner: owner ?? this.owner,
    queue: queue != null ? queue() : this.queue,
    currentTrack: currentTrack != null ? currentTrack() : this.currentTrack,
    duration: duration != null ? duration() : this.duration,
    processing: processing ?? this.processing,
    observedPlaying: observedPlaying ?? this.observedPlaying,
    intent: intent ?? this.intent,
    shuffle: shuffle ?? this.shuffle,
    repeat: repeat ?? this.repeat,
    gain: gain ?? this.gain,
    issue: issue != null ? issue() : this.issue,
    blockedBySession: blockedBySession ?? this.blockedBySession,
    sourceLabel: sourceLabel != null ? sourceLabel() : this.sourceLabel,
  );
}

// ------------------------------------------------------------------ ports

/// Engine processing as reported by the decoder adapter.
enum EngineProcessing { idle, loading, buffering, ready, completed }

/// Classified engine failure. [decoder] = the decoder rejected a source it
/// could open (format/parse/renderer); [transient] = I/O, timeout or an
/// unexpected engine error that says nothing about the file.
enum EngineFailureKind { decoder, transient }

class EngineFailure implements Exception {
  const EngineFailure(this.kind, {this.code});
  final EngineFailureKind kind;

  /// Platform code for diagnostics only (no message: platform messages may
  /// contain URIs).
  final int? code;

  @override
  String toString() => 'EngineFailure(${kind.name}, $code)';
}

/// Observed engine events. [loadToken] identifies the load they belong to
/// so stale events from a replaced source are ignored.
sealed class EngineEvent {
  const EngineEvent(this.loadToken);
  final int loadToken;
}

class EngineStateChanged extends EngineEvent {
  const EngineStateChanged(
    super.loadToken, {
    required this.processing,
    required this.playing,
  });
  final EngineProcessing processing;
  final bool playing;
}

class EngineDurationChanged extends EngineEvent {
  const EngineDurationChanged(super.loadToken, this.duration);
  final Duration? duration;
}

class EngineErrored extends EngineEvent {
  const EngineErrored(super.loadToken, this.failure);
  final EngineFailure failure;
}

/// The single music decoder (one instance per app process). Implemented by
/// the just_audio adapter; tests use a scriptable fake.
abstract interface class MusicEngine {
  Stream<EngineEvent> get events;

  /// Continuous position for display (bounded update rate).
  Stream<Duration> get positionStream;
  Duration get position;

  /// Token of the most recent [load]; events carry it.
  int get currentLoadToken;

  /// Loads one local source (no autoplay). Returns the decoder duration
  /// (`null` when unknown). Throws [EngineFailure]. A newer [load] or a
  /// [stop] interrupts it; the interrupted call throws
  /// [EngineInterrupted].
  Future<Duration?> load(Uri uri, {required int loadToken});

  /// Starts playback of the loaded source. The returned future completes
  /// only when playback later pauses/stops/completes (just_audio
  /// semantics) — never await it as a start acknowledgement.
  Future<void> play();
  Future<void> pause();

  /// Releases decoder resources; a later [load] + [play] works again.
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setVolume(double gain);
  Future<void> dispose();
}

class EngineInterrupted implements Exception {
  const EngineInterrupted();
}

/// Focus/interruption events from the audio session.
enum FocusEvent {
  /// Transient or permanent loss, duck request, call: pause.
  interruptionBegan,

  /// Focus came back. Never auto-resumes in Phase 6 (logged only).
  interruptionEnded,

  /// Headphones/Bluetooth output went away (becoming noisy): pause.
  becomingNoisy,
}

/// Who holds audio focus through the shared session (Phase 7). Music
/// requests full focus; a countdown cue outside music requests transient
/// (may-duck) focus for the warning window only.
enum FocusLease { music, cue }

/// Centralised audio session (one owner of focus requests).
abstract interface class AudioFocusPort {
  Stream<FocusEvent> get events;

  /// Configures the session (music) once; idempotent.
  Future<void> configure();

  /// Requests focus before playback for [lease]. `false` = denied (do not
  /// play). A cue lease is satisfied by an already held music lease.
  Future<bool> activate({FocusLease lease = FocusLease.music});

  /// Gives up [lease]. The session is deactivated only when no lease is
  /// left, so a cue never drops focus that music still needs (and vice
  /// versa). Idempotent.
  Future<void> release({FocusLease lease = FocusLease.music});
}

/// Commands arriving from the OS (notification, lock screen, headset).
enum SystemMediaCommand {
  play,
  pause,
  stop,
  next,
  previous,
  seek,
  dismissed,
  taskRemoved,
}

/// What the OS media session shows. Built from [PlayerState] only.
class SystemMediaState {
  const SystemMediaState({
    required this.active,
    this.trackId,
    this.title,
    this.artist,
    this.album,
    this.duration,
    this.processing = PlayerProcessing.idle,
    this.playing = false,
    this.position = Duration.zero,
    this.canSkipNext = false,
    this.canSkipPrevious = false,
    this.canSeek = false,
    this.canPlay = true,
    this.repeat = PlaybackRepeat.off,
    this.shuffle = false,
    this.errorMessage,
  });

  /// `false` = no media session content (service released).
  final bool active;
  final String? trackId;
  final String? title;
  final String? artist;
  final String? album;
  final Duration? duration;
  final PlayerProcessing processing;
  final bool playing;
  final Duration position;
  final bool canSkipNext;
  final bool canSkipPrevious;
  final bool canSeek;

  /// Whether a Play action is offered (false while a focus session blocks
  /// music: break, warning, timer pause, recovery, hold). The handler
  /// still enforces the policy for cached controls.
  final bool canPlay;
  final PlaybackRepeat repeat;
  final bool shuffle;
  final String? errorMessage;
}

typedef SystemCommandHandler = Future<void> Function(
  SystemMediaCommand command, {
  Duration? position,
});

/// OS media integration (audio_service). An adapter to the coordinator,
/// never a playback authority of its own.
abstract interface class SystemMediaPort {
  /// Initialises the OS bridge on first use. Returns `false` when it is
  /// unavailable (playback then still works in the foreground).
  Future<bool> ensureReady(SystemCommandHandler onCommand);

  /// Publishes state (no-op until ready).
  Future<void> publish(SystemMediaState state);
}
