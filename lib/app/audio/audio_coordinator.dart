import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/audio/audio_policy.dart';
import '../../core/audio/cue_player.dart';
import '../../core/audio/focus_queue.dart';
import '../../core/clock/clock.dart';
import '../../core/logging/app_logger.dart';
import '../../features/music/application/music_player_controller.dart';
import '../../features/music/domain/playback_state.dart';
import '../../features/pomodoro/application/cue_sink.dart';
import '../../features/pomodoro/application/session_coordinator.dart';
import '../../features/pomodoro/application/session_state.dart';
import '../../features/pomodoro/domain/session_config.dart';
import '../../features/pomodoro/domain/session_snapshot.dart';
import '../../features/pomodoro/domain/timer_engine.dart';
import '../providers.dart';
import 'focus_audio_state.dart';

/// The single app-scoped audio arbitration authority (Phase 7,
/// docs/AUDIO_INTEGRATION.md).
///
/// * Observes **committed** session state (never a widget timer) and the
///   music owner's observed state, derives the desired effects through the
///   pure [AudioPolicy] and gates every audio command. It plays nothing
///   itself: music commands go to the one [MusicPlayerController] (engine
///   owner), cues to the one [CuePlayer].
/// * Ingress: session-state changes, cue events (via [CueRelay]), music
///   observations, audio-focus events, OS media commands and the two
///   active-screen actions. All are handled on the UI isolate, one at a
///   time; short decisions are synchronous.
/// * Urgent work (closing the music gate, cue cancellation) runs at once;
///   ownership changes (reserve, queue install, gate open, release) run on
///   one short serial chain so a slow stop of the previous session can
///   never undo the next one. Nothing on that chain awaits a play future.
/// * Every async continuation re-checks the session identity and the gate
///   epoch; a stale one only compensates for itself.
/// * Timer accuracy never depends on this class: the session coordinator
///   neither awaits nor knows about it.
class AudioCoordinator extends Notifier<FocusAudioState> implements CueSink {
  /// Bounded waits (never arbitrary sleeps). The music pause must be
  /// acknowledged within [silenceBudget] or the app-local mute fallback
  /// is tried for [muteBudget]; otherwise the cue is suppressed.
  static const silenceBudget = Duration(milliseconds: 150);
  static const muteBudget = Duration(milliseconds: 100);
  static const cueFocusBudget = Duration(milliseconds: 300);
  static const cueDispatchBudget = Duration(milliseconds: 150);
  static const cueSilenceBudget = Duration(milliseconds: 200);
  static const preloadBudget = Duration(seconds: 3);
  static const snapshotReadBudget = Duration(seconds: 2);

  late AppLogger _log;
  late SessionClock _clock;
  late AudioFocusPort _focus;
  StreamSubscription<FocusEvent>? _focusSub;
  CueRelay? _relay;

  // ------------------------------------------------------------ session
  _AudioView? _view;
  AudioDecision? _decision;
  String? _sessionId;
  SessionConfig? _config;
  List<String> _order = const [];
  bool _reserved = false;
  bool _restoring = false;
  Future<void> _ownerTail = Future<void>.value();

  // ------------------------------------------------------------- intent
  bool _userHold = false;
  bool _systemHold = false;
  String? _systemReason;
  bool _retryPending = false;

  // ------------------------------------------------------------- safety
  bool _interrupted = false;
  int? _noisyOrdinal;
  bool _silenceUnconfirmed = false;

  // -------------------------------------------------------- music gate
  int _epoch = 0;
  bool? _gateApplied;
  Future<bool>? _silence;

  // ---------------------------------------------------------------- cue
  CuePlayer? _cueInstance;
  bool _cueReady = false;
  Future<bool>? _cueLease;
  final _cueSeen = <CueToken>{};
  CueIssue? _cueIssue;

  // --------------------------------------------------------- checkpoint
  int _snapSeq = 0;
  Future<void> _snapTail = Future<void>.value();
  bool _checkpointUnsaved = false;
  int? _lastEntry;

  MusicPlayerController get _music => ref.read(musicPlayerProvider.notifier);
  PlayerState get _player => ref.read(musicPlayerProvider);
  CuePlayer get _cue {
    final existing = _cueInstance;
    if (existing != null) return existing;
    final created = ref.read(cuePlayerProvider);
    _cueInstance = created;
    return created;
  }

  @override
  FocusAudioState build() {
    _log = ref.read(appLoggerProvider);
    _clock = ref.read(sessionClockProvider);
    final sink = ref.read(cueSinkProvider);
    if (sink is CueRelay) {
      sink.target = this;
      _relay = sink;
    }
    _music.setSessionCommandHandler(_onSystemCommand);
    _focus = ref.read(audioFocusProvider);
    _focusSub = _focus.events.listen(_onFocusEvent);
    ref.onDispose(() {
      _epoch++;
      if (identical(_relay?.target, this)) _relay?.target = null;
      _focusSub?.cancel();
    });
    ref.listen<_AudioView>(
      sessionCoordinatorProvider.select(_AudioView.of),
      (_, next) => _onView(next),
    );
    ref.listen<_MusicObs>(
      musicPlayerProvider.select(_MusicObs.of),
      (_, next) => _onMusic(next),
    );
    // Initial sync outside provider initialisation (a provider must not
    // modify another one while it is being built).
    scheduleMicrotask(() {
      if (ref.mounted) {
        _onView(_AudioView.of(ref.read(sessionCoordinatorProvider)));
      }
    });
    return const FocusAudioState();
  }

  // ------------------------------------------------- active-screen actions

  /// "Pause music": sticky user hold until an explicit Resume music.
  bool pauseMusic() {
    final d = _decision;
    if (d == null || !d.canPauseMusic) return false;
    _userHold = true;
    _apply();
    return true;
  }

  /// "Resume music": clears user/system holds (or retries after a
  /// failure) only during eligible running focus. Timer Resume never does
  /// this. No deferred autoplay is queued in a blocked window.
  bool resumeMusic() {
    final d = _decision;
    if (d == null || !d.canResumeMusic) return false;
    _userHold = false;
    _systemHold = false;
    _systemReason = null;
    if (_isUnavailable(_player)) _retryPending = true;
    _apply();
    _checkpoint();
    return true;
  }

  // --------------------------------------------------------- cue ingress

  /// Committed, durable cue event (marker already persisted). Synchronous;
  /// never throws, never blocks the session coordinator.
  @override
  void dispatch(CueEvent event) {
    try {
      // Observe the very state that produced this event first, so the
      // music gate is closed before any cue work starts.
      _onView(_AudioView.of(ref.read(sessionCoordinatorProvider)));
      final v = _view;
      if (v == null ||
          event.token.sessionId != v.sessionId ||
          event.token.phaseOrdinal != v.ordinal ||
          event.revision != v.revision) {
        _log.debug('cue', 'stale cue dropped');
        return;
      }
      if (!_cueSeen.add(event.token)) {
        _log.debug('cue', 'duplicate cue dropped');
        return;
      }
      unawaited(_playCue(event));
    } catch (e) {
      _log.warning('cue', 'cue handling failed', e);
    }
  }

  // ----------------------------------------------------- session ingress

  void _onView(_AudioView next) {
    if (next == _view) return;
    final prev = _view;
    _view = next;
    final window = next.window;

    final reserve =
        window != AudioWindow.none && window != AudioWindow.terminal;
    if (reserve && !_reserved) {
      _reserved = true;
      _owner(() async {
        final ok = await _music.reserveForSession();
        if (!ok) _markSilenceUnconfirmed('handoff stop not confirmed');
      });
    }

    final live = next.kind == SessionViewKind.active && next.sessionId != null;
    if (live && next.sessionId != _sessionId) {
      if (_sessionId != null) _endSession(); // replaced without a terminal view
      _reserved = true;
      final recovered =
          prev != null &&
          prev.kind == SessionViewKind.recovery &&
          prev.sessionId == next.sessionId;
      _beginSession(next, recovered: recovered);
    } else if (!reserve && (_sessionId != null || _reserved)) {
      _endSession();
    }

    final leftCueWindow = _isCueWindow(prev?.window) && !_isCueWindow(window);
    if (prev?.ordinal != next.ordinal || prev?.sessionId != next.sessionId) {
      _cueSeen.clear();
      if (_noisyOrdinal != next.ordinal) _noisyOrdinal = null;
    }
    // Pause, phase change or terminal: no cue may outlive its window.
    if (leftCueWindow && _cueInstance != null) unawaited(_silenceCue());
    _apply();
  }

  void _beginSession(_AudioView v, {required bool recovered}) {
    final id = v.sessionId!;
    final config = v.config!;
    _sessionId = id;
    _config = config;
    _order = focusPlaybackOrder(
      config.trackIds,
      shuffle: config.shuffle,
      seed: config.shuffleSeed,
    );
    _userHold = false;
    _systemHold = false;
    _systemReason = null;
    _retryPending = false;
    _interrupted = false;
    _noisyOrdinal = null;
    _silenceUnconfirmed = false;
    _cueIssue = null;
    _cueSeen.clear();
    _snapSeq = 0;
    _checkpointUnsaved = false;
    _lastEntry = null;
    _gateApplied = null;
    _silence = null;
    _epoch++;
    unawaited(_prepareCue(id));
    if (_order.isEmpty) return; // timer-only: cues only
    if (recovered) {
      _restoring = true;
      _owner(() => _restore(id));
    } else {
      _owner(() async {
        if (_sessionId != id) return;
        _lastEntry = 0;
        _music.loadFocusQueue(_order, label: 'Focus music');
        _checkpoint();
      });
    }
  }

  /// Cold recovery after consent: read the checkpoint, validate it against
  /// the immutable config, restore position and holds. An absent/invalid
  /// checkpoint keeps music held until an explicit Resume music.
  Future<void> _restore(String id) async {
    String? json;
    try {
      json = await ref
          .read(playbackSnapshotRepositoryProvider)
          .readPlaybackSnapshot(id)
          .timeout(snapshotReadBudget);
    } catch (e) {
      _log.warning('audio', 'playback checkpoint not read', e);
    }
    if (!ref.mounted || _sessionId != id) return;
    FocusPlaybackSnapshot? snap;
    if (json != null) {
      try {
        snap = FocusPlaybackSnapshot.decode(json, sessionId: id, order: _order);
      } on FormatException catch (e) {
        _log.warning('audio', 'playback checkpoint rejected: ${e.message}');
      }
    }
    if (snap == null) {
      _userHold = true; // ambiguous: no autonomous music
      _lastEntry = 0;
      _music.loadFocusQueue(_order, label: 'Focus music');
    } else {
      _userHold = snap.userHold;
      _systemHold = snap.systemHold;
      if (_systemHold) _systemReason = 'Paused earlier for another app.';
      _snapSeq = snap.seq;
      _lastEntry = snap.entry;
      _music.loadFocusQueue(
        _order,
        startIndex: snap.entry,
        resumeAt: Duration(milliseconds: snap.positionMs),
        label: 'Focus music',
      );
    }
    _restoring = false;
    _apply();
  }

  /// Terminal (completed, stopped, ended, start failed, recovery ended):
  /// close every gate at once, then release ownership on the chain.
  void _endSession() {
    final id = _sessionId;
    _sessionId = null;
    _config = null;
    _order = const [];
    _reserved = false;
    _restoring = false;
    _userHold = false;
    _systemHold = false;
    _retryPending = false;
    _epoch++;
    _gateApplied = false;
    _silence = null;
    _cueSeen.clear();
    final hadCue = _cueInstance != null;
    if (hadCue) unawaited(_silenceCue());
    _releaseCueLease();
    _owner(() async {
      final ok = await _music.releaseSession();
      if (!ok) _log.warning('audio', 'cleanup stop not confirmed (muted)');
      if (hadCue) {
        try {
          await _cue.release().timeout(cueSilenceBudget);
        } catch (e) {
          _log.warning('cue', 'cue release failed', e);
        }
      }
      if (id != null) {
        try {
          await ref
              .read(playbackSnapshotRepositoryProvider)
              .clearPlaybackSnapshot(
                id,
                nowMs: ref.read(wallClockMsProvider)(),
              );
        } catch (e) {
          _log.debug('audio', 'checkpoint clear skipped');
        }
      }
    });
  }

  // ------------------------------------------------------------- policy

  void _apply() {
    final v = _view;
    if (v == null || !ref.mounted) return;
    final p = _player;
    final hasQueue = _sessionId != null && _order.isNotEmpty;
    final d = AudioPolicy.decide(
      AudioPolicyInput(
        window: v.window,
        isFinalPhase: v.isFinal,
        hasFocusQueue: hasQueue,
        musicUnavailable: hasQueue && !_retryPending && _isUnavailable(p),
        restoring: _restoring,
        userHold: _userHold,
        systemHold: _systemHold,
        silenceUnconfirmed: _silenceUnconfirmed,
        cueSafetyHold: _cueHold,
      ),
    );
    _decision = d;
    if (hasQueue) {
      if (d.musicGateOpen && _gateApplied != true) {
        _gateApplied = true;
        _openGate();
      } else if (!d.musicGateOpen && _gateApplied != false) {
        _gateApplied = false;
        _closeGate();
      }
    }
    if (_reserved) {
      // OS Play never initiates focus music (PRD §6): no Play action.
      _music.setSessionControls(play: false, navigation: d.navigationAllowed);
    }
    if (d.cueWindow) {
      unawaited(_ensureCueLease());
    } else {
      _releaseCueLease();
    }
    state = _present(d, p);
  }

  void _openGate() {
    final epoch = ++_epoch;
    final id = _sessionId;
    _silence = null;
    _owner(() async {
      if (epoch != _epoch || id != _sessionId) return;
      // A previous cue must be inaudible before music returns (A03).
      if (_cueInstance != null && !await _silenceCue()) {
        if (epoch != _epoch) return;
        _cueIssue = CueIssue.silenceUnconfirmed;
        _log.warning('cue', 'cue not confirmed silent; music held');
        return;
      }
      if (epoch != _epoch || id != _sessionId) return;
      _retryPending = false;
      final r = _music.focusPlay();
      if (r == PlayCommandResult.blocked) {
        _markSilenceUnconfirmed('music blocked (stop unconfirmed)');
      }
    });
  }

  void _closeGate() {
    _epoch++;
    final id = _sessionId;
    final silence = _music.focusSilence();
    _silence = silence;
    unawaited(
      silence.then((ok) {
        if (ok && id == _sessionId) _checkpoint();
      }),
    );
  }

  static bool _isCueWindow(AudioWindow? w) =>
      w == AudioWindow.focusWarning || w == AudioWindow.breakWarning;

  bool get _cueHold =>
      _interrupted ||
      (_noisyOrdinal != null && _noisyOrdinal == _view?.ordinal);

  void _markSilenceUnconfirmed(String why) {
    _log.warning('audio', why);
    if (!ref.mounted) return;
    _silenceUnconfirmed = true;
    _apply();
  }

  static bool _isUnavailable(PlayerState p) =>
      p.owner == PlaybackOwner.pomodoro &&
      (p.issue?.kind == PlaybackIssueKind.allUnavailable ||
          p.issue?.kind == PlaybackIssueKind.permissionOff);

  // ----------------------------------------------------------------- cue

  Future<void> _prepareCue(String id) async {
    _cueReady = false;
    bool ok;
    try {
      ok = await _cue.preload().timeout(preloadBudget, onTimeout: () => false);
    } catch (e) {
      _log.warning('cue', 'cue preload failed', e);
      ok = false;
    }
    if (!ref.mounted || _sessionId != id) return;
    _cueReady = ok;
    if (!ok) {
      _cueIssue = CueIssue.assetUnavailable;
      _apply();
    }
  }

  Future<void> _playCue(CueEvent e) async {
    final gain = _config?.cueGain ?? 1;
    var verdict = _cueVerdict(e, gain, silenceConfirmed: true);
    if (verdict != CueVerdict.play) return _cueSkipped(e, verdict);
    if (!_cueReady) return _cueSkipped(e, null, CueIssue.assetUnavailable);

    final silent = await _musicSilence();
    if (!ref.mounted) return;
    final leased = await _ensureCueLease();
    if (!leased) {
      if (_isCurrent(e)) _cueSkipped(e, null, CueIssue.blockedBySystem);
      return;
    }
    verdict = _cueVerdict(e, gain, silenceConfirmed: silent);
    if (verdict != CueVerdict.play) return _cueSkipped(e, verdict);

    final started = await _cue
        .play(gain)
        .timeout(cueDispatchBudget, onTimeout: () => false)
        .catchError((Object _) => false);
    if (!_isCurrent(e)) {
      // Stopped or moved on while dispatching: compensate this cue only.
      if (started) unawaited(_silenceCue());
      return;
    }
    if (!started) return _cueSkipped(e, null, CueIssue.assetUnavailable);
    if (_cueIssue != null) {
      _cueIssue = null;
      _apply();
    }
    final snap = ref.read(sessionCoordinatorProvider).snapshot;
    if (snap != null) {
      final rem = TimerEngine.remainingMs(snap, _clock.now().monotonicMs);
      final late = e.token.secondsRemaining * 1000 - rem;
      _log.debug('cue', 'cue ${e.token.secondsRemaining}s late=${late}ms');
    }
  }

  CueVerdict _cueVerdict(
    CueEvent e,
    double gain, {
    required bool silenceConfirmed,
  }) {
    final snap = ref.read(sessionCoordinatorProvider).snapshot;
    final rem = snap == null
        ? 0
        : TimerEngine.remainingMs(snap, _clock.now().monotonicMs);
    return AudioPolicy.cueVerdict(
      current: _isCurrent(e),
      remainingMs: rem,
      seconds: e.token.secondsRemaining,
      cueMs: _cue.cueDuration.inMilliseconds,
      audible: e.audible,
      gain: gain,
      safetyHold: _cueHold,
      silenceConfirmed: silenceConfirmed,
    );
  }

  bool _isCurrent(CueEvent e) {
    if (!ref.mounted) return false;
    final s = ref.read(sessionCoordinatorProvider);
    final snap = s.snapshot;
    return s.kind == SessionViewKind.active &&
        snap != null &&
        snap.status == SessionStatus.running &&
        snap.sessionId == e.token.sessionId &&
        snap.phaseOrdinal == e.token.phaseOrdinal &&
        snap.revision == e.revision &&
        e.token.sessionId == _sessionId;
  }

  void _cueSkipped(CueEvent e, CueVerdict? verdict, [CueIssue? issue]) {
    _log.debug(
      'cue',
      'cue ${e.token.secondsRemaining}s skipped (${verdict?.name ?? issue?.name})',
    );
    final mapped =
        issue ??
        switch (verdict) {
          CueVerdict.unsafe => CueIssue.blockedBySystem,
          CueVerdict.noSilence => CueIssue.silenceUnconfirmed,
          _ => null,
        };
    if (mapped != null && mapped != _cueIssue && _isCurrent(e)) {
      _cueIssue = mapped;
      _apply();
    }
  }

  /// Silence barrier for one cue: the current music pause must be
  /// acknowledged within [silenceBudget]; otherwise the app-local mute is
  /// tried for [muteBudget]. Never waits on the timer, never pauses it.
  Future<bool> _musicSilence() async {
    final engineSilence =
        _silence ?? (_gateApplied == true ? null : _music.focusSilence());
    if (engineSilence == null) return false; // gate open: cannot be silent
    var ok = await engineSilence.timeout(silenceBudget, onTimeout: () => false);
    if (!ok) {
      ok = await _music.forceMute().timeout(muteBudget, onTimeout: () => false);
      if (!ok) {
        _markSilenceUnconfirmed('music silence not confirmed; cue suppressed');
      } else {
        _log.warning('audio', 'music pause slow; muted for the cue');
      }
    }
    return ok;
  }

  Future<bool> _silenceCue() async {
    final cue = _cueInstance;
    if (cue == null) return true;
    try {
      return await cue.silence().timeout(
        cueSilenceBudget,
        onTimeout: () => false,
      );
    } catch (e) {
      _log.warning('cue', 'cue silence failed', e);
      return false;
    }
  }

  Future<bool> _ensureCueLease() => _cueLease ??= _focus
      .activate(lease: FocusLease.cue)
      .timeout(cueFocusBudget, onTimeout: () => false)
      .catchError((Object e) {
        _log.warning('cue', 'cue focus request failed', e);
        return false;
      })
      .then((ok) {
        if (!ok) _cueLease = null; // the next eligible second may ask again
        return ok;
      });

  void _releaseCueLease() {
    final lease = _cueLease;
    if (lease == null) return;
    _cueLease = null;
    unawaited(
      lease.then((granted) async {
        if (!granted || _cueLease != null) return;
        try {
          await _focus.release(lease: FocusLease.cue);
        } catch (e) {
          _log.warning('cue', 'cue focus release failed', e);
        }
      }),
    );
  }

  // ------------------------------------------------- OS and music input

  void _onFocusEvent(FocusEvent e) {
    if (!_reserved || !ref.mounted) return;
    final hasQueue = _sessionId != null && _order.isNotEmpty;
    switch (e) {
      case FocusEvent.interruptionBegan:
        _interrupted = true;
        if (hasQueue) {
          _systemHold = true;
          _systemReason = 'Paused for a call or another app.';
        }
      case FocusEvent.becomingNoisy:
        _noisyOrdinal = _view?.ordinal;
        if (hasQueue) {
          _systemHold = true;
          _systemReason = 'Headphones disconnected.';
        }
      case FocusEvent.interruptionEnded:
        // Cues may sound again; music stays held (no auto-resume).
        _interrupted = false;
        _apply();
        return;
    }
    unawaited(_silenceCue());
    _apply();
    _checkpoint();
  }

  /// OS media commands while a session reserves the engine (notification,
  /// lock screen, headset, Bluetooth). No external control can start music
  /// or end the timer.
  Future<void> _onSystemCommand(
    SystemMediaCommand command, {
    Duration? position,
  }) async {
    final hasQueue = _sessionId != null && _order.isNotEmpty;
    switch (command) {
      case SystemMediaCommand.pause:
      case SystemMediaCommand.stop:
      case SystemMediaCommand.dismissed:
        // Stop is "stop music", never "stop the session" (A06).
        if (hasQueue && !_userHold) {
          _userHold = true;
          _apply();
          _checkpoint();
        } else {
          await _music.focusSilence();
        }
      case SystemMediaCommand.play:
        _log.debug('audio', 'system play rejected during session');
      case SystemMediaCommand.next:
      case SystemMediaCommand.previous:
      case SystemMediaCommand.seek:
        if (_decision?.navigationAllowed ?? false) {
          _music.focusNavigate(command, position: position);
        } else {
          _log.debug('audio', 'system ${command.name} rejected');
        }
      case SystemMediaCommand.taskRemoved:
        break; // timer and reservation stay; nothing audible to keep
    }
  }

  void _onMusic(_MusicObs o) {
    if (_sessionId == null || o.owner != PlaybackOwner.pomodoro) {
      if (_view != null) _apply();
      return;
    }
    if (o.focusDenied && !_systemHold) {
      _systemHold = true;
      _systemReason = 'Another app or a call is using audio.';
    }
    if (o.entry != null && o.entry != _lastEntry) {
      _lastEntry = o.entry;
      _checkpoint();
    }
    _apply();
  }

  // ---------------------------------------------------------- checkpoint

  /// Persists a focus checkpoint at meaningful actions only (queue ready,
  /// gate closed, hold change, track change). Serialised; a newer `seq`
  /// always wins; never written once the session ended.
  void _checkpoint() {
    final id = _sessionId;
    if (id == null || _order.isEmpty || _restoring) return;
    final cp = _music.focusCheckpoint;
    if (cp == null) return;
    final snap = FocusPlaybackSnapshot(
      sessionId: id,
      entry: cp.entry,
      trackId: cp.trackId,
      positionMs: cp.position.inMilliseconds.clamp(
        0,
        FocusPlaybackSnapshot.maxPositionMs,
      ),
      userHold: _userHold,
      systemHold: _systemHold,
      seq: ++_snapSeq,
      atMs: ref.read(wallClockMsProvider)(),
    );
    _snapTail = _snapTail.then((_) async {
      if (!ref.mounted || _sessionId != id) return;
      bool ok;
      try {
        ok = await ref
            .read(playbackSnapshotRepositoryProvider)
            .writePlaybackSnapshot(
              id,
              snap.encode(),
              seq: snap.seq,
              nowMs: snap.atMs,
            );
      } catch (e) {
        _log.warning('audio', 'playback checkpoint not saved', e);
        ok = false;
      }
      if (!ref.mounted || _sessionId != id) return;
      if (ok == _checkpointUnsaved) {
        _checkpointUnsaved = !ok;
        _apply();
      }
    });
  }

  // ------------------------------------------------------------ helpers

  void _owner(Future<void> Function() op) {
    _ownerTail = _ownerTail.then((_) => op()).catchError((Object e) {
      _log.warning('audio', 'ownership step failed', e);
    });
  }

  FocusAudioState _present(AudioDecision d, PlayerState p) {
    final status = switch (d.block) {
      MusicBlock.noSession || MusicBlock.terminal => FocusMusicStatus.hidden,
      MusicBlock.starting || MusicBlock.restoring => FocusMusicStatus.starting,
      MusicBlock.timerOnly => FocusMusicStatus.timerOnly,
      MusicBlock.recovery => FocusMusicStatus.recoveryPending,
      MusicBlock.timerPaused => FocusMusicStatus.pausedWithTimer,
      MusicBlock.warning => FocusMusicStatus.pausedForCue,
      MusicBlock.breakPhase => FocusMusicStatus.pausedForBreak,
      MusicBlock.finalBreak => FocusMusicStatus.finished,
      MusicBlock.userHold => FocusMusicStatus.pausedByUser,
      MusicBlock.systemHold => FocusMusicStatus.pausedBySystem,
      MusicBlock.unavailable => FocusMusicStatus.unavailable,
      MusicBlock.silenceUnconfirmed => FocusMusicStatus.degraded,
      MusicBlock.none =>
        p.isAudible ? FocusMusicStatus.playing : FocusMusicStatus.loading,
    };
    final owned = p.owner == PlaybackOwner.pomodoro;
    return FocusAudioState(
      status: status,
      trackTitle: owned ? p.currentTrack?.title : null,
      canPauseMusic: d.canPauseMusic,
      canResumeMusic: d.canResumeMusic && !_retryPending,
      systemReason: status == FocusMusicStatus.pausedBySystem
          ? _systemReason
          : null,
      unavailableReason: status == FocusMusicStatus.unavailable
          ? (p.issue?.kind == PlaybackIssueKind.permissionOff
                ? 'Music access is off.'
                : 'No song in this playlist can be played.')
          : null,
      cueIssue: _sessionId == null ? null : _cueIssue,
      checkpointUnsaved: _checkpointUnsaved,
    );
  }
}

/// The slice of committed session state audio depends on. Equal values do
/// not wake the coordinator (it changes on warning entry, phase change,
/// pause/resume, start and terminal, not every second).
class _AudioView {
  const _AudioView({
    required this.kind,
    required this.starting,
    this.sessionId,
    this.status,
    this.ordinal,
    this.phaseKind,
    this.isFinal = false,
    this.warning = false,
    this.revision = -1,
    this.config,
  });

  factory _AudioView.of(SessionState s) {
    final snap = s.snapshot;
    final phase = s.phase;
    return _AudioView(
      kind: s.kind,
      starting: s.starting,
      sessionId: snap?.sessionId,
      status: snap?.status,
      ordinal: snap?.phaseOrdinal,
      phaseKind: phase?.kind,
      isFinal: phase?.isFinal ?? false,
      warning: s.isWarning,
      revision: snap?.revision ?? -1,
      config: snap?.config,
    );
  }

  final SessionViewKind kind;
  final bool starting;
  final String? sessionId;
  final SessionStatus? status;
  final int? ordinal;
  final PhaseKind? phaseKind;
  final bool isFinal;
  final bool warning;
  final int revision;
  final SessionConfig? config;

  AudioWindow get window {
    if (starting || kind == SessionViewKind.loading) {
      return AudioWindow.reserved;
    }
    switch (kind) {
      case SessionViewKind.idle:
      case SessionViewKind.loading:
        return AudioWindow.none;
      case SessionViewKind.recovery:
        return AudioWindow.recovery;
      case SessionViewKind.completed:
        return AudioWindow.terminal;
      case SessionViewKind.active:
        if (status == SessionStatus.paused) return AudioWindow.paused;
        if (status != SessionStatus.running) return AudioWindow.terminal;
        if (phaseKind == PhaseKind.focus) {
          return warning ? AudioWindow.focusWarning : AudioWindow.focus;
        }
        return warning ? AudioWindow.breakWarning : AudioWindow.breakPhase;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is _AudioView &&
      other.kind == kind &&
      other.starting == starting &&
      other.sessionId == sessionId &&
      other.status == status &&
      other.ordinal == ordinal &&
      other.phaseKind == phaseKind &&
      other.isFinal == isFinal &&
      other.warning == warning &&
      other.revision == revision &&
      other.config == config;

  @override
  int get hashCode => Object.hash(
    kind,
    starting,
    sessionId,
    status,
    ordinal,
    phaseKind,
    isFinal,
    warning,
    revision,
    config,
  );
}

/// The slice of music owner state the coordinator reacts to.
class _MusicObs {
  const _MusicObs({
    required this.owner,
    required this.audible,
    required this.processing,
    required this.issue,
    this.entry,
    this.title,
  });

  factory _MusicObs.of(PlayerState p) => _MusicObs(
    owner: p.owner,
    audible: p.isAudible,
    processing: p.processing,
    issue: p.issue?.kind,
    entry: p.queue?.position,
    title: p.currentTrack?.title,
  );

  final PlaybackOwner owner;
  final bool audible;
  final PlayerProcessing processing;
  final PlaybackIssueKind? issue;
  final int? entry;
  final String? title;

  bool get focusDenied => issue == PlaybackIssueKind.focusDenied;

  @override
  bool operator ==(Object other) =>
      other is _MusicObs &&
      other.owner == owner &&
      other.audible == audible &&
      other.processing == processing &&
      other.issue == issue &&
      other.entry == entry &&
      other.title == title;

  @override
  int get hashCode =>
      Object.hash(owner, audible, processing, issue, entry, title);
}

final audioCoordinatorProvider =
    NotifierProvider<AudioCoordinator, FocusAudioState>(AudioCoordinator.new);
