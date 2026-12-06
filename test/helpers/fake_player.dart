import 'dart:async';

import 'package:focusflow/features/music/domain/playback_state.dart';

/// Scriptable [MusicEngine]: loads and `play()` futures are controlled by
/// the test (no real sleeps, never waits a whole track). Records every
/// native call in order so tests can assert ordering and absence of ghost
/// playback.
class FakeMusicEngine implements MusicEngine {
  final calls = <String>[];
  final _events = StreamController<EngineEvent>.broadcast(sync: true);
  // ignore: close_sinks (test double; lives for one test)
  final _position = StreamController<Duration>.broadcast(sync: true);

  /// When set, the next `load` waits for it (to model slow decoders).
  Completer<void>? loadGate;

  /// Per-URI scripted load failures.
  final loadFailures = <String, EngineFailure>{};

  /// Duration returned by `load` (null = unknown).
  Duration? nextDuration = const Duration(minutes: 3);

  /// `stop()` never completes when true (stuck decoder).
  bool stopHangs = false;

  bool playing = false;
  double volume = 1;
  int token = 0;
  Uri? loadedUri;
  final playFutures = <Completer<void>>[];
  final loadedUris = <Uri>[];
  int disposeCount = 0;

  @override
  Duration position = Duration.zero;

  @override
  Stream<EngineEvent> get events => _events.stream;

  @override
  Stream<Duration> get positionStream => _position.stream;

  @override
  int get currentLoadToken => token;

  void emitState(EngineProcessing p, {bool? isPlaying}) => _events.add(
    EngineStateChanged(token, processing: p, playing: isPlaying ?? playing),
  );

  void emitError(EngineFailure f, {int? forToken}) =>
      _events.add(EngineErrored(forToken ?? token, f));

  void emitDuration(Duration? d) =>
      _events.add(EngineDurationChanged(token, d));

  /// Natural end of the current source (playing flag stays true, like
  /// just_audio).
  void complete() => emitState(EngineProcessing.completed);

  @override
  Future<Duration?> load(Uri uri, {required int loadToken}) async {
    token = loadToken;
    if (playing) await pause();
    calls.add('load:${uri.pathSegments.last}');
    final gate = loadGate;
    if (gate != null) {
      loadGate = null;
      await gate.future;
      if (token != loadToken) throw const EngineInterrupted();
    }
    final failure = loadFailures[uri.toString()];
    if (failure != null) throw failure;
    loadedUri = uri;
    loadedUris.add(uri);
    position = Duration.zero;
    emitState(EngineProcessing.ready, isPlaying: false);
    return nextDuration;
  }

  @override
  Future<void> play() {
    calls.add('play');
    playing = true;
    emitState(EngineProcessing.ready, isPlaying: true);
    final c = Completer<void>();
    playFutures.add(c);
    // Like just_audio: completes only when playback later stops/pauses.
    return c.future;
  }

  void _settlePlay() {
    for (final c in playFutures) {
      if (!c.isCompleted) c.complete();
    }
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    playing = false;
    _settlePlay();
    emitState(EngineProcessing.ready, isPlaying: false);
  }

  @override
  Future<void> stop() {
    calls.add('stop');
    playing = false;
    _settlePlay();
    if (stopHangs) return Completer<void>().future;
    loadedUri = null;
    return Future<void>.value();
  }

  @override
  Future<void> seek(Duration p) async {
    calls.add('seek:${p.inMilliseconds}');
    position = p;
  }

  @override
  Future<void> setVolume(double gain) async {
    volume = gain;
  }

  @override
  Future<void> dispose() async {
    disposeCount++;
  }

  int get playCount => calls.where((c) => c == 'play').length;
}

class FakeAudioFocus implements AudioFocusPort {
  final _events = StreamController<FocusEvent>.broadcast(sync: true);
  bool grant = true;
  int activations = 0;
  int releases = 0;
  int configures = 0;

  void emit(FocusEvent e) => _events.add(e);

  @override
  Stream<FocusEvent> get events => _events.stream;

  @override
  Future<void> configure() async => configures++;

  @override
  Future<bool> activate() async {
    activations++;
    return grant;
  }

  @override
  Future<void> release() async => releases++;
}

class FakeSystemMedia implements SystemMediaPort {
  SystemCommandHandler? handler;
  final published = <SystemMediaState>[];
  bool available = true;
  int initCount = 0;

  SystemMediaState? get last => published.isEmpty ? null : published.last;

  Future<void> send(SystemMediaCommand c, {Duration? position}) =>
      handler!(c, position: position);

  @override
  Future<bool> ensureReady(SystemCommandHandler onCommand) async {
    initCount++;
    handler = onCommand;
    return available;
  }

  @override
  Future<void> publish(SystemMediaState state) async => published.add(state);
}
