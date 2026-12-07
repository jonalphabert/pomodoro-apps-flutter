import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/logging/app_logger.dart';
import '../../settings/application/settings_controller.dart';
import '../domain/media_library_port.dart';
import '../domain/playback_queue.dart';
import '../domain/playback_state.dart';
import '../domain/track.dart';
import '../domain/track_repository.dart';
import 'source_resolver.dart';

/// Outcome of a playback-initiating command, for UI feedback.
enum PlayCommandResult { accepted, blocked, empty, ignored }

/// The single authority over standalone music (docs/MUSIC_PLAYER.md §3).
///
/// Every intent — library, mini/full player, queue sheet, notification,
/// lock screen, headset, interruptions — goes through this class. It owns
/// the queue, shuffle/repeat, the one [MusicEngine] and the focus/OS
/// bridges; widgets only watch [PlayerState] and call commands.
///
/// Concurrency (docs/MUSIC_PLAYER.md §5):
/// * `_generation` is bumped by every command that supersedes pending work
///   (new entry, pause during load, stop, interruption, exclusion). Every
///   async continuation re-checks it before publishing state or touching
///   the engine, so a late resolve/load can never resurrect playback.
/// * Loads, play dispatch and seeks run on one native chain, in issue
///   order. Pause, stop and volume are urgent and bypass the chain.
/// * `engine.play()` is dispatched, never awaited (its future completes
///   only when playback stops); its errors are observed.
/// * Engine events carry a load token; events of a replaced source are
///   ignored, and each load handles completion and failure at most once.
class MusicPlayerController extends Notifier<PlayerState> {
  PlayerTimeouts get _t => ref.read(playerTimeoutsProvider);

  /// Bounded recovery: at most this many automatic skips in a row before
  /// playback stops with an actionable error (each entry is also tried at
  /// most once per traversal).
  static const maxConsecutiveSkips = 25;

  MusicEngine? _engineInstance;
  AudioFocusPort? _focusInstance;
  StreamSubscription<EngineEvent>? _engineSub;
  StreamSubscription<FocusEvent>? _focusSub;
  Future<bool>? _systemReady;

  int _generation = 0;
  int _revision = 0;
  int _loadToken = 0;

  /// (queue revision, entry id) currently loaded in the engine.
  (int, int)? _loaded;
  int? _completionHandledToken;
  int? _failureHandledToken;

  /// Entries that failed automatically in the current traversal.
  final Set<int> _failedInTraversal = {};
  int _consecutiveSkips = 0;

  Future<void> _nativeTail = Future<void>.value();
  Duration? _pendingSeek;
  int _gainVersion = 0;
  double _persistedGain = 0.8;

  // ------------------------------------------- Pomodoro ownership (Ph. 7)
  // The AudioCoordinator (lib/app/audio) is the policy authority; this
  // class stays the single owner of the engine and enforces its gate.

  /// Focus music may play. Closed by default and on every silence request;
  /// opened only by [focusPlay]. Checked again right before every native
  /// play dispatch, auto-advance and ghost-playback event.
  bool _focusGateOpen = false;

  /// App-local transient mute (silence-barrier fallback). Runtime only:
  /// never written to settings.music_gain.
  bool _muted = false;

  /// Where the current focus entry resumes after a destructive stop or a
  /// cold recovery (queue revision + entry identity guard it).
  ({int revision, int entryId, Duration at})? _resumePoint;

  /// Receives OS media commands while a session reserves the engine.
  SystemCommandHandler? _sessionCommands;

  /// System media actions the session currently permits (published only).
  bool _sessionAllowsPlay = false;
  bool _sessionAllowsNavigation = false;

  // Cached in build: late engine acks may log after the provider is gone.
  late AppLogger _log;
  TrackRepository get _tracks => ref.read(trackRepositoryProvider);
  SourceResolver get _resolver => ref.read(sourceResolverProvider);
  SystemMediaPort get _system => ref.read(systemMediaProvider);
  Random get _random => ref.read(playbackRandomProvider);

  /// Created on first real media use, never at app start.
  MusicEngine get _engine {
    final existing = _engineInstance;
    if (existing != null) return existing;
    final engine = ref.read(musicEngineProvider);
    _engineInstance = engine;
    _engineSub = engine.events.listen(_onEngineEvent);
    return engine;
  }

  AudioFocusPort get _focus {
    final existing = _focusInstance;
    if (existing != null) return existing;
    final focus = ref.read(audioFocusProvider);
    _focusInstance = focus;
    _focusSub = focus.events.listen(_onFocusEvent);
    return focus;
  }

  @override
  PlayerState build() {
    _log = ref.read(appLoggerProvider);
    ref.onDispose(() {
      _generation++;
      _engineSub?.cancel();
      _focusSub?.cancel();
      final engine = _engineInstance;
      _engineInstance = null;
      if (engine != null) unawaited(engine.dispose());
    });
    // Shared music gain (settings.music_gain). Restoring it never starts
    // playback.
    ref.listen(settingsControllerProvider, (_, next) {
      final value = next.value;
      if (value == null) return;
      final gain = PlaybackRules.validGain(value.musicGain) ?? 0.8;
      _persistedGain = gain;
      if (gain != state.gain) {
        state = state.copyWith(gain: gain);
        // A transient safety mute is never lifted by a settings change.
        if (!_muted) {
          _engineInstance?.setVolume(gain).catchError(_logVolumeError);
        }
      }
    });
    final initial = ref.read(settingsControllerProvider).value?.musicGain;
    final gain = initial == null
        ? 0.8
        : (PlaybackRules.validGain(initial) ?? 0.8);
    _persistedGain = gain;
    return PlayerState(gain: gain);
  }

  // ------------------------------------------------------------ queries

  /// Display position (engine events, bounded rate). Zero before the first
  /// load; never a second countdown clock.
  Stream<Duration> get positionStream =>
      _engineInstance?.positionStream ?? Stream<Duration>.value(Duration.zero);

  Duration get position => _engineInstance?.position ?? Duration.zero;

  // ----------------------------------------------------------- commands

  /// Replaces the queue with [trackIds] and plays from [startIndex].
  /// Explicit user intent; never called on scan/import/launch.
  PlayCommandResult playQueue(
    List<String> trackIds, {
    int startIndex = 0,
    String? sourceLabel,
  }) {
    if (state.blockedBySession) return _reject();
    final queue = PlaybackQueue.fromTrackIds(
      trackIds,
      revision: ++_revision,
      startIndex: startIndex,
      shuffle: state.shuffle,
      repeat: state.repeat,
      random: _random,
    );
    if (queue == null) return PlayCommandResult.empty;
    _resetBudget();
    _emit(
      state.copyWith(
        owner: PlaybackOwner.standalone,
        queue: () => queue,
        currentTrack: () => null,
        duration: () => null,
        issue: () => null,
        sourceLabel: () => sourceLabel,
      ),
    );
    _startCurrent(autoplay: true);
    return PlayCommandResult.accepted;
  }

  /// Songs list tap: an ordered snapshot of the displayed (searched,
  /// title-sorted) result, starting at [trackId]. One ID query, no
  /// metadata; later catalogue changes never rebuild this queue.
  Future<PlayCommandResult> playFromLibrary({
    required String trackId,
    String query = '',
  }) async {
    if (state.blockedBySession) return _reject();
    List<String> ids;
    try {
      ids = await _tracks.orderedIds(query: query);
    } catch (e) {
      _log.warning('player', 'library snapshot failed', e);
      ids = const [];
    }
    if (!ref.mounted) return PlayCommandResult.ignored;
    final index = ids.indexOf(trackId);
    return index < 0
        ? playQueue([trackId], sourceLabel: 'Songs')
        : playQueue(
            ids,
            startIndex: index,
            sourceLabel: query.trim().isEmpty ? 'Songs' : 'Search results',
          );
  }

  /// Playlist Play (first available song) or a playlist row
  /// ([startTrackId]). Playlist order from the repository, one query.
  Future<PlayCommandResult> playPlaylist(
    String playlistId, {
    String? startTrackId,
  }) async {
    if (state.blockedBySession) return _reject();
    final detail = await ref
        .read(playlistRepositoryProvider)
        .detail(playlistId);
    if (!ref.mounted || detail == null) return PlayCommandResult.ignored;
    final tracks = detail.tracks;
    final start = startTrackId == null
        ? tracks.indexWhere((t) => t.isAvailable)
        : tracks.indexWhere((t) => t.id == startTrackId);
    if (start < 0) return PlayCommandResult.empty;
    return playQueue(
      detail.trackIds,
      startIndex: start,
      sourceLabel: detail.playlist.name,
    );
  }

  /// Resume (or restart a completed item). Explicit intent required.
  PlayCommandResult play() {
    if (state.blockedBySession) return _reject();
    if (!state.hasQueue || !state.controlsEnabled) {
      return PlayCommandResult.ignored;
    }
    if (state.intent == PlaybackIntent.play && _isCurrentLoaded) {
      return PlayCommandResult.accepted;
    }
    final gen = ++_generation;
    _resetBudget();
    final retryAfterFailure =
        state.processing == PlayerProcessing.error ||
        state.issue?.kind == PlaybackIssueKind.allUnavailable;
    _emit(
      state.copyWith(
        intent: PlaybackIntent.play,
        issue: () => _keepIssue(retryAfterFailure),
      ),
    );
    if (!_isCurrentLoaded || retryAfterFailure) {
      _startCurrent(autoplay: true);
      return PlayCommandResult.accepted;
    }
    final completed = state.processing == PlayerProcessing.completed;
    _onNative(() async {
      if (gen != _generation) return;
      if (completed) {
        // Replay a finished item from the start (never via seek alone).
        await _engine.seek(Duration.zero);
        _completionHandledToken = null;
      }
      await _dispatchPlay(gen);
    });
    return PlayCommandResult.accepted;
  }

  /// Halts playback, keeps item and position. Urgent: bypasses the chain
  /// and invalidates a pending start.
  Future<void> pause() async {
    if (!state.hasQueue) return;
    _generation++;
    _emit(state.copyWith(intent: PlaybackIntent.pause));
    await _safeEngine((e) => e.pause());
  }

  PlayCommandResult togglePlayPause() {
    if (state.intent == PlaybackIntent.play) {
      unawaited(pause());
      return PlayCommandResult.accepted;
    }
    return play();
  }

  /// Invalidates pending work, stops the engine, releases focus and the
  /// media session, clears the queue (MVP). Another explicit Play works.
  /// Returns whether the stop was confirmed (else the engine was muted).
  Future<bool> stop() async {
    final gen = ++_generation;
    _focusGateOpen = false;
    _resumePoint = null;
    final hadEngine = _engineInstance != null;
    // Clear the queue first so nothing (UI, OS) can act on it while the
    // native stop is in flight.
    _loaded = null;
    _pendingSeek = null;
    _resetBudget();
    _emit(
      PlayerState(
        gain: state.gain,
        shuffle: state.shuffle,
        repeat: state.repeat,
        blockedBySession: state.blockedBySession,
        issue: state.issue?.kind == PlaybackIssueKind.stopUnconfirmed
            ? state.issue
            : null,
      ),
    );
    final stopped = !hadEngine || await _stopEngineConfirmed();
    if (!ref.mounted) return stopped;
    _emit(state.copyWith(issue: () => stopped ? null : _stopUnconfirmedIssue));
    // A newer command may already own focus again (e.g. the next session
    // started while this stop was in flight): never abandon its focus.
    if (gen == _generation) await _releaseFocus();
    return stopped;
  }

  PlayCommandResult next() {
    if (state.blockedBySession) return _reject();
    return _next();
  }

  PlayCommandResult _next() {
    final queue = state.queue;
    if (queue == null || !_controlsUsable) {
      return PlayCommandResult.ignored;
    }
    final step = queue.next(automatic: false);
    if (step is! StepTo) return PlayCommandResult.ignored;
    return _jumpTo(queue, step.position);
  }

  PlayCommandResult previous() {
    if (state.blockedBySession) return _reject();
    return _previous();
  }

  PlayCommandResult _previous() {
    final queue = state.queue;
    if (queue == null || !_controlsUsable) {
      return PlayCommandResult.ignored;
    }
    final prev = queue.previousPosition();
    if (PlaybackRules.previousRestarts(position) || prev == null) {
      if (!_isCurrentLoaded) return _jumpTo(queue, queue.position);
      _seekTo(Duration.zero);
      return PlayCommandResult.accepted;
    }
    return _jumpTo(queue, prev);
  }

  /// Queue sheet selection by stable entry identity of a given revision.
  PlayCommandResult selectEntry(int revision, int entryId) {
    if (state.blockedBySession) return _reject();
    final queue = state.queue;
    if (queue == null || queue.revision != revision) {
      return PlayCommandResult.ignored;
    }
    final p = queue.positionOf(entryId);
    if (p == null) return PlayCommandResult.ignored;
    // Selecting a song in the queue is an explicit request to hear it.
    _emit(state.copyWith(intent: PlaybackIntent.play));
    return _jumpTo(queue, p);
  }

  /// Clamped seek; disabled when the duration is unknown. Never starts
  /// playback from paused/completed. Latest seek wins.
  PlayCommandResult seek(Duration target) {
    if (state.blockedBySession) return _reject();
    return _seek(target);
  }

  PlayCommandResult _seek(Duration target) {
    if (!state.canSeek || !_isCurrentLoaded) return PlayCommandResult.ignored;
    final clamped = PlaybackRules.clampSeek(target, state.duration);
    if (clamped == null) return PlayCommandResult.ignored;
    _seekTo(clamped);
    return PlayCommandResult.accepted;
  }

  void setShuffle(bool on) {
    // The focus queue order is fixed by the session snapshot.
    if (state.owner == PlaybackOwner.pomodoro) return;
    final queue = state.queue;
    _emit(
      state.copyWith(
        shuffle: on,
        queue: queue == null ? null : () => queue.withShuffle(on, _random),
      ),
    );
  }

  void setRepeat(PlaybackRepeat mode) {
    if (state.owner == PlaybackOwner.pomodoro) return; // focus = repeat-all
    final queue = state.queue;
    _emit(
      state.copyWith(
        repeat: mode,
        queue: queue == null ? null : () => queue.withRepeat(mode),
      ),
    );
  }

  void cycleRepeat() => setRepeat(state.repeat.next);

  /// Live slider preview: applies to the engine only (no DB write).
  void previewGain(double value) {
    final gain = PlaybackRules.validGain(value);
    if (gain == null) return;
    _emit(state.copyWith(gain: gain));
    if (_muted) return; // applied when the transient mute is lifted
    _engineInstance?.setVolume(gain).catchError(_logVolumeError);
  }

  /// Persists a committed slider value (on release). The latest commit
  /// wins; a failed save restores the last persisted value and says so.
  Future<bool> commitGain(double value) async {
    final gain = PlaybackRules.validGain(value);
    if (gain == null) return false;
    final version = ++_gainVersion;
    previewGain(gain);
    try {
      await ref
          .read(settingsControllerProvider.notifier)
          .change((s) => s.copyWith(musicGain: gain));
      return true;
    } catch (e) {
      _log.warning('player', 'music volume not saved', e);
      if (version == _gainVersion && ref.mounted) {
        previewGain(_persistedGain);
        _emit(
          state.copyWith(
            issue: () => const PlaybackIssue(
              PlaybackIssueKind.gainNotSaved,
              'Music volume couldn’t be saved. The previous level was restored.',
            ),
          ),
        );
      }
      return false;
    }
  }

  void dismissIssue() {
    if (state.issue == null) return;
    if (state.issue!.kind == PlaybackIssueKind.stopUnconfirmed) return;
    _emit(state.copyWith(issue: () => null));
  }

  // ------------------------------------- Pomodoro session (Phase 7)
  // Called only by the app-level AudioCoordinator
  // (docs/AUDIO_INTEGRATION.md §4–§8). Standalone commands stay rejected
  // while a session reserves the engine; the focus commands below bypass
  // that rejection but obey the focus gate.

  /// Receives OS media commands (notification, lock screen, headset) while
  /// a session reserves the engine, so they go through the same policy as
  /// the active-screen buttons.
  // ignore: use_setters_to_change_properties
  void setSessionCommandHandler(SystemCommandHandler? handler) =>
      _sessionCommands = handler;

  /// Reserves the engine for a starting/recovering/active session: blocks
  /// standalone commands immediately, invalidates all pending standalone
  /// work, then stops it with a bounded wait. Returns whether silence is
  /// confirmed (otherwise the engine was muted and `stopUnconfirmed` is
  /// set). Never restores standalone playback later.
  Future<bool> reserveForSession() async {
    if (state.blockedBySession) {
      return state.issue?.kind != PlaybackIssueKind.stopUnconfirmed;
    }
    _generation++;
    _focusGateOpen = false;
    _sessionAllowsPlay = false;
    _sessionAllowsNavigation = false;
    _emit(state.copyWith(blockedBySession: true));
    if (_engineInstance == null && !state.hasQueue) return true;
    return stop();
  }

  /// Ends the session's ownership: closes the gate, stops (bounded),
  /// clears the focus queue and lifts the standalone block. Nothing is
  /// restored; a fresh explicit standalone action is required. Returns
  /// whether silence was confirmed.
  Future<bool> releaseSession() async {
    _focusGateOpen = false;
    _sessionAllowsPlay = false;
    _sessionAllowsNavigation = false;
    var ok = await stop();
    if (!ok) ok = await _stopEngineConfirmed(); // one bounded retry
    if (!ref.mounted) return ok;
    if (ok && _engineInstance != null) {
      _muted = false;
      await _safeEngine((e) => e.setVolume(state.gain));
    } else if (ok) {
      _muted = false;
    }
    _emit(
      state.copyWith(
        blockedBySession: false,
        issue: ok ? () => null : () => _stopUnconfirmedIssue,
      ),
    );
    return ok;
  }

  /// Installs the session's immutable focus queue ([order] = effective
  /// order from the session config). Loads and plays nothing: music starts
  /// only through [focusPlay]. [resumeAt] restores a recovered checkpoint
  /// for the entry at [startIndex].
  void loadFocusQueue(
    List<String> order, {
    int startIndex = 0,
    Duration resumeAt = Duration.zero,
    String? label,
  }) {
    _generation++;
    _focusGateOpen = false;
    _loaded = null;
    _pendingSeek = null;
    _resetBudget();
    final queue = PlaybackQueue.fromTrackIds(
      order,
      revision: ++_revision,
      startIndex: startIndex,
      shuffle: false,
      repeat: PlaybackRepeat.all,
      random: _random,
    );
    _resumePoint = queue == null || resumeAt <= Duration.zero
        ? null
        : (
            revision: queue.revision,
            entryId: queue.current.entryId,
            at: resumeAt,
          );
    _emit(
      state.copyWith(
        owner: PlaybackOwner.pomodoro,
        queue: () => queue,
        currentTrack: () => null,
        duration: () => null,
        processing: PlayerProcessing.idle,
        observedPlaying: false,
        intent: PlaybackIntent.pause,
        // An unconfirmed handoff stop stays visible and keeps play blocked.
        issue: () => state.issue?.kind == PlaybackIssueKind.stopUnconfirmed
            ? state.issue
            : null,
        sourceLabel: () => label,
      ),
    );
  }

  /// Opens the focus gate and plays (or resumes) the current focus entry
  /// from its preserved position. A previous failure is retried with a
  /// fresh skip budget. Rejected while silence is unconfirmed.
  PlayCommandResult focusPlay() {
    if (state.owner != PlaybackOwner.pomodoro || !state.hasQueue) {
      return PlayCommandResult.ignored;
    }
    if (state.issue?.kind == PlaybackIssueKind.stopUnconfirmed) {
      return PlayCommandResult.blocked;
    }
    _focusGateOpen = true;
    final retry =
        state.processing == PlayerProcessing.error ||
        state.issue?.kind == PlaybackIssueKind.allUnavailable ||
        state.issue?.kind == PlaybackIssueKind.permissionOff;
    if (!retry &&
        !_muted &&
        state.intent == PlaybackIntent.play &&
        _isCurrentLoaded) {
      return PlayCommandResult.accepted;
    }
    final gen = ++_generation;
    if (retry) _resetBudget();
    _emit(
      state.copyWith(
        intent: PlaybackIntent.play,
        issue: () => _keepIssue(retry),
      ),
    );
    if (!_isCurrentLoaded || retry) {
      _startCurrent(autoplay: true);
      return PlayCommandResult.accepted;
    }
    final completed = state.processing == PlayerProcessing.completed;
    _onNative(() async {
      if (gen != _generation || !_focusGateOpen) return;
      if (_muted) {
        // Lift the transient mute only now, with authorisation re-checked
        // and the engine still paused.
        await _engine.setVolume(state.gain);
        if (gen != _generation || !_focusGateOpen) return;
        _muted = false;
      }
      if (completed) {
        await _engine.seek(Duration.zero);
        _completionHandledToken = null;
      }
      await _dispatchPlay(gen);
    });
    return PlayCommandResult.accepted;
  }

  /// Closes the focus gate and pauses at once (urgent: bypasses the native
  /// chain and invalidates pending loads, resumes and auto-advance). The
  /// future completes when the engine acknowledged the pause; callers bound
  /// it and fall back to [forceMute]. Position and queue are preserved.
  Future<bool> focusSilence() async {
    _focusGateOpen = false;
    if (state.hasQueue && state.owner == PlaybackOwner.pomodoro) {
      _generation++;
      if (state.intent != PlaybackIntent.pause) {
        _emit(state.copyWith(intent: PlaybackIntent.pause));
      }
    }
    final engine = _engineInstance;
    if (engine == null) return true; // no decoder exists: nothing audible
    try {
      await engine.pause().timeout(_t.stop);
    } catch (e) {
      _log.warning('player', 'pause not confirmed', e);
      return false;
    }
    _capturePosition();
    return true;
  }

  /// Silence-barrier fallback: app-local mute of the music engine (never
  /// the persisted gain, never system volume). Lifted by [focusPlay] or
  /// [releaseSession]. Returns whether the engine acknowledged it.
  Future<bool> forceMute() async {
    final engine = _engineInstance;
    if (engine == null) return true;
    _muted = true;
    try {
      await engine.setVolume(0).timeout(_t.stop);
      return true;
    } catch (e) {
      _log.warning('player', 'mute not confirmed', e);
      return false;
    }
  }

  /// Seek / next / previous for the focus queue, already authorised by the
  /// session policy. Keeps the current intent: a held or paused queue moves
  /// without starting playback.
  PlayCommandResult focusNavigate(
    SystemMediaCommand command, {
    Duration? position,
  }) {
    if (state.owner != PlaybackOwner.pomodoro) return PlayCommandResult.ignored;
    _resumePoint = null;
    return switch (command) {
      SystemMediaCommand.next => _next(),
      SystemMediaCommand.previous => _previous(),
      SystemMediaCommand.seek when position != null => _seek(position),
      _ => PlayCommandResult.ignored,
    };
  }

  /// Which system media actions the session currently permits. Published
  /// to the OS session; the handler still enforces the policy because
  /// cached system controls can send commands anyway.
  void setSessionControls({required bool play, required bool navigation}) {
    if (play == _sessionAllowsPlay && navigation == _sessionAllowsNavigation) {
      return;
    }
    _sessionAllowsPlay = play;
    _sessionAllowsNavigation = navigation;
    unawaited(_publishSystem());
  }

  /// Focus checkpoint for persistence: entry index in the effective order,
  /// its track and the best known position (engine position when loaded,
  /// else the preserved resume point).
  ({int entry, String trackId, Duration position})? get focusCheckpoint {
    final queue = state.queue;
    if (state.owner != PlaybackOwner.pomodoro || queue == null) return null;
    final rp = _resumePoint;
    final Duration at;
    if (_isCurrentLoaded) {
      at = position;
    } else if (rp != null &&
        rp.revision == queue.revision &&
        rp.entryId == queue.current.entryId) {
      at = rp.at;
    } else {
      at = Duration.zero;
    }
    return (
      entry: queue.position,
      trackId: queue.current.trackId,
      position: at,
    );
  }

  void _capturePosition() {
    final queue = state.queue;
    if (queue == null || !_isCurrentLoaded) return;
    _resumePoint = (
      revision: queue.revision,
      entryId: queue.current.entryId,
      at: position,
    );
  }

  // ------------------------------------------------- system commands

  Future<void> _onSystemCommand(
    SystemMediaCommand command, {
    Duration? position,
  }) async {
    if (state.blockedBySession || state.owner == PlaybackOwner.pomodoro) {
      final handler = _sessionCommands;
      if (handler != null) {
        await handler(command, position: position);
      } else if (command == SystemMediaCommand.pause ||
          command == SystemMediaCommand.stop ||
          command == SystemMediaCommand.dismissed) {
        // Fail closed: silence is always allowed, nothing initiates sound.
        await focusSilence();
      }
      return;
    }
    switch (command) {
      case SystemMediaCommand.play:
        play();
      case SystemMediaCommand.pause:
        await pause();
      case SystemMediaCommand.stop:
      case SystemMediaCommand.dismissed:
        await stop();
      case SystemMediaCommand.next:
        next();
      case SystemMediaCommand.previous:
        previous();
      case SystemMediaCommand.seek:
        if (position != null) seek(position);
      case SystemMediaCommand.taskRemoved:
        // Swiped from recents: keep valid audible playback; otherwise
        // release the service instead of idling in the background.
        if (!state.isAudible) await stop();
    }
  }

  // ---------------------------------------------------------- internals

  /// Controls work unless a stop is unconfirmed (the session block is
  /// checked by the public standalone commands, not here).
  bool get _controlsUsable =>
      state.issue?.kind != PlaybackIssueKind.stopUnconfirmed;

  /// Whether a native play may be dispatched right now: the focus owner
  /// needs an open gate; standalone needs no session reservation.
  bool get _mayPlay => state.owner == PlaybackOwner.pomodoro
      ? _focusGateOpen
      : !state.blockedBySession;

  bool get _isCurrentLoaded {
    final queue = state.queue;
    final loaded = _loaded;
    return queue != null &&
        loaded != null &&
        loaded.$1 == queue.revision &&
        loaded.$2 == queue.current.entryId;
  }

  PlayCommandResult _reject() {
    _emit(
      state.copyWith(
        issue: () => const PlaybackIssue(
          PlaybackIssueKind.blockedBySession,
          'Music is paused while a focus session is active.',
        ),
      ),
    );
    return PlayCommandResult.blocked;
  }

  PlaybackIssue? _keepIssue(bool clearFailure) {
    final issue = state.issue;
    if (issue == null) return null;
    if (issue.kind == PlaybackIssueKind.stopUnconfirmed) return issue;
    return clearFailure ||
            issue.kind == PlaybackIssueKind.interrupted ||
            issue.kind == PlaybackIssueKind.focusDenied ||
            issue.kind == PlaybackIssueKind.blockedBySession
        ? null
        : issue;
  }

  PlayCommandResult _jumpTo(PlaybackQueue queue, int position) {
    _resetBudget();
    _emit(
      state.copyWith(
        queue: () => queue.withPosition(position),
        issue: () => _keepIssue(true),
      ),
    );
    // Paused manual skip keeps the paused intent.
    _startCurrent(autoplay: state.intent == PlaybackIntent.play);
    return PlayCommandResult.accepted;
  }

  void _resetBudget() {
    _failedInTraversal.clear();
    _consecutiveSkips = 0;
  }

  void _seekTo(Duration target) {
    _pendingSeek = target;
    _onNative(() async {
      final pending = _pendingSeek;
      if (pending == null) return; // coalesced into a later seek
      _pendingSeek = null;
      await _engine.seek(pending);
      if (state.processing == PlayerProcessing.completed) {
        // Seeking a finished item must not resume it by itself.
        _completionHandledToken = null;
        if (state.intent != PlaybackIntent.play) {
          await _safeEngine((e) => e.pause());
        }
      }
    });
  }

  /// Begins resolving + loading the current entry. Long work runs outside
  /// any lock; every continuation re-checks the generation.
  void _startCurrent({required bool autoplay}) {
    final queue = state.queue;
    if (queue == null) return;
    final gen = ++_generation;
    _loaded = null;
    _pendingSeek = null;
    _emit(
      state.copyWith(
        processing: PlayerProcessing.loading,
        observedPlaying: false,
        intent: autoplay ? PlaybackIntent.play : PlaybackIntent.pause,
      ),
    );
    unawaited(_runStart(gen, queue.revision, queue.current, autoplay));
  }

  Future<void> _runStart(
    int gen,
    int revision,
    QueueEntry entry,
    bool autoplay,
  ) async {
    Track? track;
    try {
      track = await _tracks.byId(entry.trackId);
    } catch (e) {
      _log.warning('player', 'track metadata unavailable', e);
    }
    if (gen != _generation) return;
    _emit(
      state.copyWith(
        currentTrack: () => track,
        duration: () => track?.durationMs == null
            ? null
            : PlaybackRules.normaliseDuration(
                Duration(milliseconds: track!.durationMs!),
              ),
      ),
    );

    final Uri uri;
    try {
      final source = await _resolver.resolve(entry.trackId).timeout(_t.resolve);
      if (gen != _generation) return;
      final parsed = Uri.tryParse(source.uri);
      // Only authorised local content URIs reach the decoder; never a
      // remote URL or a guessed file path.
      if (parsed == null || parsed.scheme != 'content') {
        throw const MediaFailure(MediaFailureKind.unsupported);
      }
      uri = parsed;
    } on MediaFailure catch (f) {
      if (gen != _generation) return;
      _onSourceFailure(gen, entry, f.kind);
      return;
    } on TimeoutException {
      if (gen != _generation) return;
      _onSourceFailure(gen, entry, MediaFailureKind.busy);
      return;
    } catch (e) {
      if (gen != _generation) return;
      _log.warning('player', 'source resolution failed', e);
      _onSourceFailure(gen, entry, MediaFailureKind.unexpected);
      return;
    }

    final token = ++_loadToken;
    _onNative(() async {
      if (gen != _generation) return;
      final engine = _engine;
      try {
        // A transient safety mute survives loads (the engine may not have
        // confirmed its pause); only focusPlay/releaseSession lift it.
        await engine.setVolume(_muted ? 0 : state.gain);
        final decoded = await engine
            .load(uri, loadToken: token)
            .timeout(_t.load);
        if (gen != _generation) return;
        _loaded = (revision, entry.entryId);
        _completionHandledToken = null;
        final duration = PlaybackRules.normaliseDuration(decoded);
        final rp = _resumePoint;
        if (rp != null &&
            rp.revision == revision &&
            rp.entryId == entry.entryId) {
          _resumePoint = null;
          final at = PlaybackRules.clampSeek(rp.at, duration) ?? rp.at;
          if (at > Duration.zero) await engine.seek(at);
          if (gen != _generation) return;
        }
        _emit(
          state.copyWith(
            duration: duration == null ? null : () => duration,
            processing: PlayerProcessing.ready,
          ),
        );
        if (autoplay && state.intent == PlaybackIntent.play) {
          await _dispatchPlay(gen);
        }
      } on EngineInterrupted {
        return; // superseded by a newer load or a stop
      } on EngineFailure catch (f) {
        if (gen != _generation) return;
        await _onEngineFailure(gen, token, entry, f);
      } on TimeoutException {
        if (gen != _generation) return;
        await _safeEngine((e) => e.stop());
        await _onEngineFailure(
          gen,
          token,
          entry,
          const EngineFailure(EngineFailureKind.transient),
        );
      }
    });
  }

  /// Focus first (after the OS bridge is up so a foreground media service
  /// can exist), then dispatch play without awaiting its completion.
  Future<void> _dispatchPlay(int gen) async {
    if (!_mayPlay) return;
    await _ensureSystem();
    if (gen != _generation || !_mayPlay) return;
    await _publishSystem(startingPlayback: true);
    bool granted;
    try {
      await _focus.configure();
      granted = await _focus.activate().timeout(
        _t.focus,
        onTimeout: () => false,
      );
    } catch (e) {
      _log.warning('player', 'audio focus request failed', e);
      granted = false;
    }
    if (gen != _generation || !_mayPlay) return;
    if (!granted) {
      _emit(
        state.copyWith(
          intent: PlaybackIntent.pause,
          issue: () => const PlaybackIssue(
            PlaybackIssueKind.focusDenied,
            'Another app or a call is using audio. Try again when it’s free.',
          ),
        ),
      );
      return;
    }
    final token = _loadToken;
    final entry = state.queue?.current;
    unawaited(
      _engine.play().catchError((Object e) async {
        if (gen != _generation || entry == null) return;
        final failure = e is EngineFailure
            ? e
            : const EngineFailure(EngineFailureKind.transient);
        await _onEngineFailure(gen, token, entry, failure);
      }),
    );
  }

  void _onEngineEvent(EngineEvent event) {
    if (event.loadToken != _loadToken || !_isCurrentLoaded) return;
    switch (event) {
      case EngineStateChanged(:final processing, :final playing):
        final mapped = switch (processing) {
          EngineProcessing.idle => PlayerProcessing.idle,
          EngineProcessing.loading => PlayerProcessing.loading,
          EngineProcessing.buffering => PlayerProcessing.buffering,
          EngineProcessing.ready => PlayerProcessing.ready,
          EngineProcessing.completed => PlayerProcessing.completed,
        };
        if (playing && (state.intent != PlaybackIntent.play || !_mayPlay)) {
          // Ghost playback guard: the user (or the session gate) does not
          // want audio.
          unawaited(_safeEngine((e) => e.pause()));
        }
        if (mapped == PlayerProcessing.ready && playing) {
          // Demonstrably playable progress: reset the recovery budget.
          _resetBudget();
        }
        _emit(state.copyWith(processing: mapped, observedPlaying: playing));
        if (mapped == PlayerProcessing.completed &&
            _completionHandledToken != event.loadToken) {
          _completionHandledToken = event.loadToken;
          _onNaturalEnd();
        }
      case EngineDurationChanged(:final duration):
        final d = PlaybackRules.normaliseDuration(duration);
        if (d != null && d != state.duration) {
          _emit(state.copyWith(duration: () => d));
        }
      case EngineErrored(:final failure):
        final entry = state.queue?.current;
        if (entry == null) return;
        unawaited(
          _onEngineFailure(_generation, event.loadToken, entry, failure),
        );
    }
  }

  void _onNaturalEnd() {
    final queue = state.queue;
    if (queue == null) return;
    if (state.owner == PlaybackOwner.pomodoro && !_focusGateOpen) {
      // Gate closed (warning, break, pause, hold): advance the focus
      // position only. Nothing is loaded or started until focusPlay.
      final step = queue.next(automatic: true);
      _generation++;
      _loaded = null;
      _resumePoint = null;
      _emit(
        state.copyWith(
          queue: step is StepTo
              ? () => queue.withPosition(step.position)
              : null,
          processing: PlayerProcessing.idle,
          observedPlaying: false,
        ),
      );
      return;
    }
    final step = queue.next(automatic: true);
    switch (step) {
      case StepTo(:final position) when position == queue.position:
        // Repeat-one / single-entry repeat-all: same item from the start.
        final gen = _generation;
        _onNative(() async {
          if (gen != _generation) return;
          await _engine.seek(Duration.zero);
          _completionHandledToken = null;
          if (state.intent == PlaybackIntent.play) await _dispatchPlay(gen);
        });
      case StepTo(:final position):
        _emit(state.copyWith(queue: () => queue.withPosition(position)));
        _startCurrent(autoplay: state.intent == PlaybackIntent.play);
      case StepEnd():
        // Retain the item at its end; Play restarts it explicitly.
        _generation++;
        _emit(
          state.copyWith(
            intent: PlaybackIntent.pause,
            processing: PlayerProcessing.completed,
            observedPlaying: false,
          ),
        );
        unawaited(_safeEngine((e) => e.pause()));
    }
  }

  Future<void> _onEngineFailure(
    int gen,
    int token,
    QueueEntry entry,
    EngineFailure failure,
  ) async {
    if (gen != _generation || _failureHandledToken == token) return;
    _failureHandledToken = token;
    _log.warning('player', 'playback failed (${failure.kind.name})');
    var kind = MediaFailureKind.unavailable;
    if (failure.kind == EngineFailureKind.decoder) {
      // Re-check the source to separate "gone/revoked" from "unreadable".
      try {
        await _resolver.resolve(entry.trackId).timeout(_t.resolve);
        // The provider says the file is there and readable: the decoder
        // rejected it. Persist corrupt (a later scan clears it only if the
        // file changed).
        await _tracks.setAvailability({
          entry.trackId: TrackAvailability.corrupt,
        });
        kind = MediaFailureKind.corrupt;
      } on MediaFailure catch (f) {
        kind = f.kind;
      } catch (e) {
        _log.warning('player', 'source re-check failed', e);
      }
    }
    if (gen != _generation) return;
    _loaded = null;
    _onSourceFailure(gen, entry, kind);
  }

  /// Bounded skip after a failed entry (T17).
  void _onSourceFailure(int gen, QueueEntry entry, MediaFailureKind kind) {
    final queue = state.queue;
    if (gen != _generation || queue == null) return;
    if (kind == MediaFailureKind.denied) {
      // Media permission is off for the whole library: stop, do not walk
      // the queue and do not mark anything missing.
      unawaited(
        _haltWithIssue(
          const PlaybackIssue(
            PlaybackIssueKind.permissionOff,
            'Music access is off. Allow access in Settings, then try again.',
          ),
        ),
      );
      return;
    }
    _failedInTraversal.add(entry.entryId);
    _consecutiveSkips++;
    final skipped = PlaybackIssue(
      PlaybackIssueKind.skipped,
      'Skipped a song that couldn’t be played (${_reason(kind)}).',
    );
    final nextPosition = _nextEligible(queue);
    if (nextPosition == null || _consecutiveSkips >= maxConsecutiveSkips) {
      unawaited(
        _haltWithIssue(
          const PlaybackIssue(
            PlaybackIssueKind.allUnavailable,
            'None of the remaining songs could be played. Rescan the library '
            'or re-import the files, then try again.',
          ),
        ),
      );
      return;
    }
    _emit(
      state.copyWith(
        queue: () => queue.withPosition(nextPosition),
        issue: () => skipped,
      ),
    );
    _startCurrent(autoplay: state.intent == PlaybackIntent.play);
  }

  /// Next entry not yet failed in this traversal. Error skipping ignores
  /// repeat-one (no trap) and wraps only with repeat-all.
  int? _nextEligible(PlaybackQueue queue) {
    final n = queue.length;
    for (var step = 1; step < n; step++) {
      final raw = queue.position + step;
      if (raw >= n && queue.repeat != PlaybackRepeat.all) return null;
      final p = raw % n;
      if (!_failedInTraversal.contains(queue.entryAt(p).entryId)) return p;
    }
    return null;
  }

  Future<void> _haltWithIssue(PlaybackIssue issue) async {
    _generation++;
    _loaded = null;
    _emit(
      state.copyWith(
        intent: PlaybackIntent.pause,
        processing: PlayerProcessing.error,
        observedPlaying: false,
        issue: () => issue,
      ),
    );
    if (_engineInstance != null) await _stopEngineConfirmed();
    await _releaseFocus();
    await _publishSystem();
  }

  void _onFocusEvent(FocusEvent event) {
    if (state.owner == PlaybackOwner.pomodoro) {
      // The session policy (AudioCoordinator) records the hold and shows
      // the status; the engine owner only silences at once.
      if (event != FocusEvent.interruptionEnded) unawaited(focusSilence());
      return;
    }
    switch (event) {
      case FocusEvent.interruptionBegan:
      case FocusEvent.becomingNoisy:
        if (state.intent != PlaybackIntent.play) return;
        _generation++;
        _emit(
          state.copyWith(
            intent: PlaybackIntent.pause,
            issue: () => PlaybackIssue(
              PlaybackIssueKind.interrupted,
              event == FocusEvent.becomingNoisy
                  ? 'Headphones disconnected. Music paused.'
                  : 'Paused for another app or a call. Press play to resume.',
            ),
          ),
        );
        unawaited(_safeEngine((e) => e.pause()));
      case FocusEvent.interruptionEnded:
        // Conservative MVP policy: never auto-resume.
        break;
    }
  }

  static String _reason(MediaFailureKind kind) => switch (kind) {
    MediaFailureKind.missing => 'file not found',
    MediaFailureKind.revoked => 'access was removed',
    MediaFailureKind.corrupt => 'file can’t be read',
    MediaFailureKind.unsupported => 'unsupported source',
    MediaFailureKind.unavailable => 'storage not available',
    MediaFailureKind.busy => 'took too long to open',
    MediaFailureKind.denied => 'music access is off',
    MediaFailureKind.unexpected => 'unexpected error',
  };

  static const _stopUnconfirmedIssue = PlaybackIssue(
    PlaybackIssueKind.stopUnconfirmed,
    'Music didn’t stop as expected, so it was muted. Controls are off until '
    'it stops.',
  );

  /// Stops with a bounded wait; on timeout mutes as a fallback (never
  /// waits indefinitely on a stuck decoder).
  Future<bool> _stopEngineConfirmed() async {
    final engine = _engineInstance;
    if (engine == null) return true;
    try {
      await engine.stop().timeout(_t.stop);
      return true;
    } catch (e) {
      _log.warning('player', 'engine stop not confirmed', e);
      try {
        await engine.setVolume(0).timeout(_t.stop);
      } catch (_) {}
      return false;
    }
  }

  Future<void> _safeEngine(Future<void> Function(MusicEngine e) op) async {
    final engine = _engineInstance;
    if (engine == null) return;
    try {
      await op(engine).timeout(_t.stop);
    } catch (e) {
      _log.warning('player', 'engine command failed', e);
    }
  }

  Future<void> _releaseFocus() async {
    final focus = _focusInstance;
    if (focus == null) return;
    try {
      await focus.release().timeout(_t.focus);
    } catch (e) {
      _log.warning('player', 'audio focus release failed', e);
    }
  }

  void _onNative(Future<void> Function() op) {
    final run = _nativeTail.then((_) => op());
    _nativeTail = run.then<void>(
      (_) {},
      onError: (Object e) {
        _log.warning('player', 'native operation failed', e);
      },
    );
  }

  void _logVolumeError(Object e) =>
      _log.warning('player', 'volume change failed', e);

  Future<void> _ensureSystem() async {
    final ready = _systemReady ??= _system
        .ensureReady(_onSystemCommand)
        .timeout(_t.system, onTimeout: () => false)
        .catchError((Object e) {
          _log.warning('player', 'system media controls unavailable', e);
          return false;
        });
    await ready;
  }

  void _emit(PlayerState next) {
    if (!ref.mounted) return;
    state = next;
    unawaited(_publishSystem());
  }

  Future<void> _publishSystem({bool startingPlayback = false}) async {
    final ready = _systemReady;
    if (ready == null || !await ready || !ref.mounted) return;
    final s = state;
    final track = s.currentTrack;
    final active = s.hasQueue && s.processing != PlayerProcessing.error;
    final session = s.owner == PlaybackOwner.pomodoro;
    try {
      await _system.publish(
        SystemMediaState(
          active: active || (s.hasQueue && startingPlayback),
          trackId: track?.id,
          title: track?.title,
          artist: track?.artist,
          album: track?.album,
          duration: s.duration,
          processing: startingPlayback && !s.isAudible
              ? PlayerProcessing.loading
              : s.processing,
          playing:
              startingPlayback ||
              (s.observedPlaying && s.processing != PlayerProcessing.completed),
          position: position,
          canSkipNext: session
              ? _sessionAllowsNavigation && (s.queue?.canSkipNext ?? false)
              : s.canSkipNext,
          canSkipPrevious: session
              ? _sessionAllowsNavigation && s.hasQueue
              : s.canSkipPrevious,
          canSeek: session ? _sessionAllowsNavigation && s.canSeek : s.canSeek,
          canPlay: !session || _sessionAllowsPlay,
          repeat: s.repeat,
          shuffle: s.shuffle,
          errorMessage: s.processing == PlayerProcessing.error
              ? s.issue?.message
              : null,
        ),
      );
    } catch (e) {
      _log.warning('player', 'system media publish failed', e);
    }
  }
}

/// Bounded waits of the coordinator (never arbitrary sleeps). Tests inject
/// short values.
class PlayerTimeouts {
  const PlayerTimeouts({
    this.resolve = const Duration(seconds: 5),
    this.load = const Duration(seconds: 15),
    this.stop = const Duration(seconds: 2),
    this.focus = const Duration(seconds: 3),
    this.system = const Duration(seconds: 3),
  });

  final Duration resolve;
  final Duration load;
  final Duration stop;
  final Duration focus;
  final Duration system;
}

final playerTimeoutsProvider = Provider<PlayerTimeouts>(
  (ref) => const PlayerTimeouts(),
);

final musicPlayerProvider =
    NotifierProvider<MusicPlayerController, PlayerState>(
      MusicPlayerController.new,
    );

/// Display position for the full/mini player. Rebuilds only its listeners.
final playerPositionProvider = StreamProvider.autoDispose<Duration>((ref) {
  // Re-subscribe when a queue appears (the engine is created lazily).
  ref.watch(musicPlayerProvider.select((s) => s.queue?.revision));
  return ref.read(musicPlayerProvider.notifier).positionStream;
});

/// Display metadata for one queue row, loaded only for rows the lazy queue
/// list actually builds (bounded by the viewport, never the whole queue).
final queueTrackProvider = FutureProvider.autoDispose.family<Track?, String>(
  (ref, trackId) => ref.read(trackRepositoryProvider).byId(trackId),
);
