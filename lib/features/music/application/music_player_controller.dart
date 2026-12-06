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

  AppLogger get _log => ref.read(appLoggerProvider);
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
        _engineInstance?.setVolume(gain).catchError(_logVolumeError);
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
  Future<void> stop() async {
    _generation++;
    final hadEngine = _engineInstance != null;
    final stopped = !hadEngine || await _stopEngineConfirmed();
    _loaded = null;
    _pendingSeek = null;
    _resetBudget();
    _emit(
      PlayerState(
        gain: state.gain,
        shuffle: state.shuffle,
        repeat: state.repeat,
        blockedBySession: state.blockedBySession,
        issue: stopped ? null : _stopUnconfirmedIssue,
      ),
    );
    await _releaseFocus();
  }

  PlayCommandResult next() {
    if (state.blockedBySession) return _reject();
    final queue = state.queue;
    if (queue == null || !state.controlsEnabled) {
      return PlayCommandResult.ignored;
    }
    final step = queue.next(automatic: false);
    if (step is! StepTo) return PlayCommandResult.ignored;
    return _jumpTo(queue, step.position);
  }

  PlayCommandResult previous() {
    if (state.blockedBySession) return _reject();
    final queue = state.queue;
    if (queue == null || !state.controlsEnabled) {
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
    if (!state.canSeek || !_isCurrentLoaded) return PlayCommandResult.ignored;
    final clamped = PlaybackRules.clampSeek(target, state.duration);
    if (clamped == null) return PlayCommandResult.ignored;
    _seekTo(clamped);
    return PlayCommandResult.accepted;
  }

  void setShuffle(bool on) {
    final queue = state.queue;
    _emit(
      state.copyWith(
        shuffle: on,
        queue: queue == null ? null : () => queue.withShuffle(on, _random),
      ),
    );
  }

  void setRepeat(PlaybackRepeat mode) {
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

  // ------------------------------------------- temporary session guard

  /// Phase 6 safety gate (docs/MUSIC_PLAYER.md §8): while a Pomodoro
  /// session is starting, active or awaiting recovery consent, standalone
  /// music is stopped and playback-initiating commands are rejected. It
  /// never restores playback afterwards. Phase 7 replaces this.
  Future<void> setSessionExclusion(bool excluded) async {
    if (excluded == state.blockedBySession) return;
    if (!excluded) {
      final unresolved = state.issue?.kind == PlaybackIssueKind.stopUnconfirmed;
      _emit(state.copyWith(blockedBySession: false));
      if (unresolved) {
        final ok = await _stopEngineConfirmed();
        if (ok) {
          await _safeEngine((e) => e.setVolume(state.gain));
          _emit(state.copyWith(issue: () => null));
        }
      }
      return;
    }
    _generation++;
    final hadAudio = state.hasQueue;
    _emit(state.copyWith(blockedBySession: true));
    if (_engineInstance == null) {
      if (hadAudio) await stop();
      return;
    }
    await stop();
  }

  // ------------------------------------------------- system commands

  Future<void> _onSystemCommand(
    SystemMediaCommand command, {
    Duration? position,
  }) async {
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
        await engine.setVolume(state.gain);
        final decoded = await engine
            .load(uri, loadToken: token)
            .timeout(_t.load);
        if (gen != _generation) return;
        _loaded = (revision, entry.entryId);
        _completionHandledToken = null;
        final duration = PlaybackRules.normaliseDuration(decoded);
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
    await _ensureSystem();
    if (gen != _generation) return;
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
    if (gen != _generation) return;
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
        if (playing && state.intent != PlaybackIntent.play) {
          // Ghost playback guard: the user does not want audio.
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
          canSkipNext: s.canSkipNext,
          canSkipPrevious: s.canSkipPrevious,
          canSeek: s.canSeek,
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
