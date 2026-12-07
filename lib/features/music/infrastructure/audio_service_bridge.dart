import 'dart:async';

import 'package:audio_service/audio_service.dart';

import '../domain/playback_queue.dart';
import '../domain/playback_state.dart' as domain;

/// OS media session, notification and lock-screen/headset controls via
/// audio_service 0.18.19. An adapter only: it publishes coordinator state
/// and forwards OS commands; it owns no player and makes no decisions.
///
/// Initialised lazily on the first explicit Play (never at app start).
/// Android config (docs/MUSIC_PLAYER.md §7):
/// * `androidStopForegroundOnPause: true` — no indefinitely paused
///   foreground service.
/// * `androidResumeOnClick: false` — the session has no media-button
///   receiver once inactive, so a Bluetooth/headset button cannot cold-start
///   the app or resume a dead queue.
/// * Notification channel "Music playback"; tap opens the app.
class AudioServiceBridge implements domain.SystemMediaPort {
  _FocusFlowAudioHandler? _handler;
  Future<bool>? _init;

  @override
  Future<bool> ensureReady(domain.SystemCommandHandler onCommand) =>
      _init ??= _start(onCommand);

  Future<bool> _start(domain.SystemCommandHandler onCommand) async {
    try {
      _handler = await AudioService.init(
        builder: () => _FocusFlowAudioHandler(onCommand),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'dev.focusflow.focusflow.music',
          androidNotificationChannelName: 'Music playback',
          androidNotificationChannelDescription:
              'Controls for music you are playing in FocusFlow',
          androidStopForegroundOnPause: true,
          androidNotificationOngoing: false,
          androidResumeOnClick: false,
        ),
      );
      return true;
    } catch (_) {
      // Playback still works in the foreground without OS controls.
      return false;
    }
  }

  @override
  Future<void> publish(domain.SystemMediaState state) async =>
      _handler?.apply(state);
}

class _FocusFlowAudioHandler extends BaseAudioHandler {
  _FocusFlowAudioHandler(this._onCommand);

  final domain.SystemCommandHandler _onCommand;
  MediaItem? _lastItem;

  void apply(domain.SystemMediaState s) {
    if (!s.active) {
      _lastItem = null;
      mediaItem.add(null);
      // idle removes the notification and lets the service stop.
      playbackState.add(PlaybackState());
      return;
    }
    final item = MediaItem(
      // Stable app identity, never the content URI.
      id: 'track:${s.trackId ?? 'unknown'}',
      title: s.title ?? 'Untitled track',
      artist: s.artist ?? 'Unknown artist',
      album: s.album,
      duration: s.duration,
    );
    if (!_sameItem(item, _lastItem)) {
      _lastItem = item;
      mediaItem.add(item);
    }
    // While a focus session blocks music (break, warning, pause, hold) no
    // Play action is offered; the coordinator still rejects a cached one.
    final showToggle = s.playing || s.canPlay;
    final controls = <MediaControl>[
      if (s.canSkipPrevious) MediaControl.skipToPrevious,
      if (showToggle) s.playing ? MediaControl.pause : MediaControl.play,
      if (s.canSkipNext) MediaControl.skipToNext,
      MediaControl.stop,
    ];
    final toggleIndex = s.canSkipPrevious ? 1 : 0;
    final nextIndex = toggleIndex + (showToggle ? 1 : 0);
    playbackState.add(
      PlaybackState(
        controls: controls,
        systemActions: {if (s.canSeek) MediaAction.seek},
        androidCompactActionIndices: [
          if (s.canSkipPrevious) 0,
          if (showToggle) toggleIndex,
          if (s.canSkipNext) nextIndex,
        ],
        processingState: switch (s.processing) {
          domain.PlayerProcessing.idle => AudioProcessingState.idle,
          domain.PlayerProcessing.loading => AudioProcessingState.loading,
          domain.PlayerProcessing.buffering => AudioProcessingState.buffering,
          domain.PlayerProcessing.ready => AudioProcessingState.ready,
          domain.PlayerProcessing.completed => AudioProcessingState.completed,
          domain.PlayerProcessing.error => AudioProcessingState.error,
        },
        playing: s.playing,
        updatePosition: s.position,
        repeatMode: switch (s.repeat) {
          PlaybackRepeat.off => AudioServiceRepeatMode.none,
          PlaybackRepeat.all => AudioServiceRepeatMode.all,
          PlaybackRepeat.one => AudioServiceRepeatMode.one,
        },
        shuffleMode: s.shuffle
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
        errorCode: s.processing == domain.PlayerProcessing.error ? 1 : null,
        errorMessage: s.errorMessage,
      ),
    );
  }

  static bool _sameItem(MediaItem a, MediaItem? b) =>
      b != null &&
      a.id == b.id &&
      a.title == b.title &&
      a.artist == b.artist &&
      a.album == b.album &&
      a.duration == b.duration;

  @override
  Future<void> play() => _onCommand(domain.SystemMediaCommand.play);

  @override
  Future<void> pause() => _onCommand(domain.SystemMediaCommand.pause);

  @override
  Future<void> stop() => _onCommand(domain.SystemMediaCommand.stop);

  @override
  Future<void> skipToNext() => _onCommand(domain.SystemMediaCommand.next);

  @override
  Future<void> skipToPrevious() =>
      _onCommand(domain.SystemMediaCommand.previous);

  @override
  Future<void> seek(Duration position) =>
      _onCommand(domain.SystemMediaCommand.seek, position: position);

  @override
  Future<void> onNotificationDeleted() =>
      _onCommand(domain.SystemMediaCommand.dismissed);

  @override
  Future<void> onTaskRemoved() =>
      _onCommand(domain.SystemMediaCommand.taskRemoved);
}
