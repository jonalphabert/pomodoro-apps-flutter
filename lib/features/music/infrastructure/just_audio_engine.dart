import 'dart:async';

import 'package:just_audio/just_audio.dart' as ja;

import '../domain/playback_state.dart';

/// The one music decoder (just_audio 0.10.6, ExoPlayer/Media3 on Android).
///
/// Configuration decisions (docs/MUSIC_PLAYER.md §6):
/// * `handleInterruptions: false` — the coordinator's audio-session adapter
///   is the single interruption owner and never auto-resumes (just_audio's
///   built-in handling would resume after a transient loss).
/// * `handleAudioSessionActivation: false` — focus is requested explicitly
///   by the coordinator so a denial is observable and play is not sent.
/// * `useProxyForRequestHeaders: false` — no local HTTP proxy is ever
///   started (only local `content://` sources, no headers).
/// * One source per load: queue order, shuffle, repeat and auto-advance are
///   decided in Dart, never by a native sequence.
class JustAudioEngine implements MusicEngine {
  JustAudioEngine()
    : _player = ja.AudioPlayer(
        handleInterruptions: false,
        handleAudioSessionActivation: false,
        useProxyForRequestHeaders: false,
      ) {
    _subs
      ..add(
        _player.playerStateStream.listen(
          (s) => _events.add(
            EngineStateChanged(
              _token,
              processing: _map(s.processingState),
              playing: s.playing,
            ),
          ),
          onError: _ignoreStreamError,
        ),
      )
      ..add(
        _player.durationStream.listen(
          (d) => _events.add(EngineDurationChanged(_token, d)),
          onError: _ignoreStreamError,
        ),
      )
      ..add(
        _player.errorStream.listen(
          (e) => _events.add(EngineErrored(_token, classify(e.code))),
          onError: _ignoreStreamError,
        ),
      );
  }

  final ja.AudioPlayer _player;
  final _events = StreamController<EngineEvent>.broadcast(sync: true);
  final _subs = <StreamSubscription<Object?>>[];
  int _token = 0;
  Stream<Duration>? _position;

  @override
  Stream<EngineEvent> get events => _events.stream;

  @override
  Stream<Duration> get positionStream => _position ??= _player
      .createPositionStream(
        minPeriod: const Duration(milliseconds: 200),
        maxPeriod: const Duration(milliseconds: 500),
      )
      .asBroadcastStream();

  @override
  Duration get position => _player.position;

  @override
  int get currentLoadToken => _token;

  @override
  Future<Duration?> load(Uri uri, {required int loadToken}) async {
    _token = loadToken;
    // just_audio keeps `playing` across source changes and would start
    // the new source by itself; a load must never autoplay.
    if (_player.playing) await _player.pause();
    try {
      return await _player.setAudioSource(
        ja.AudioSource.uri(uri),
        preload: true,
      );
    } on ja.PlayerInterruptedException {
      throw const EngineInterrupted();
    } on ja.PlayerException catch (e) {
      throw classify(e.code);
    }
  }

  @override
  Future<void> play() => _player.play().catchError((Object e) {
    if (e is ja.PlayerException) throw classify(e.code);
    throw const EngineFailure(EngineFailureKind.transient);
  });

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setVolume(double gain) => _player.setVolume(gain);

  @override
  Future<void> dispose() async {
    for (final s in _subs) {
      await s.cancel();
    }
    await _player.dispose();
    await _events.close();
  }

  /// Android reports `ExoPlaybackException.type` as the code: 0 = source
  /// (open/parse), 1 = renderer (decode). Both mean "this source could not
  /// be decoded" once the provider confirms it exists; anything else
  /// (unexpected, aborted) is transient and never marks a file corrupt.
  static EngineFailure classify(int code) => switch (code) {
    0 || 1 => EngineFailure(EngineFailureKind.decoder, code: code),
    _ => EngineFailure(EngineFailureKind.transient, code: code),
  };

  static EngineProcessing _map(ja.ProcessingState s) => switch (s) {
    ja.ProcessingState.idle => EngineProcessing.idle,
    ja.ProcessingState.loading => EngineProcessing.loading,
    ja.ProcessingState.buffering => EngineProcessing.buffering,
    ja.ProcessingState.ready => EngineProcessing.ready,
    ja.ProcessingState.completed => EngineProcessing.completed,
  };

  // Platform messages may contain URIs: never forwarded or logged.
  static void _ignoreStreamError(Object _) {}
}
