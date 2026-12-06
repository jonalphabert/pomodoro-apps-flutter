import 'dart:async';

import 'package:audio_session/audio_session.dart';

import '../domain/playback_state.dart';

/// Central audio session (audio_session 0.2.4): the single owner of focus
/// requests, interruptions and "becoming noisy" (headphones unplugged /
/// Bluetooth output lost).
///
/// Policy (PRD §6, docs/MUSIC_PLAYER.md §6): music usage/content type,
/// `androidWillPauseWhenDucked: true` so a duck request is reported as a
/// pause (conservative MVP), no auto-resume when focus returns. No call
/// state, microphone or Bluetooth permission is needed or requested.
class AudioSessionFocus implements AudioFocusPort {
  final _events = StreamController<FocusEvent>.broadcast();
  final _subs = <StreamSubscription<Object?>>[];
  Future<AudioSession>? _session;

  @override
  Stream<FocusEvent> get events => _events.stream;

  @override
  Future<void> configure() => _session ??= _open();

  Future<AudioSession> _open() async {
    final session = await AudioSession.instance;
    await session.configure(
      const AudioSessionConfiguration.music().copyWith(
        androidWillPauseWhenDucked: true,
      ),
    );
    _subs
      ..add(
        session.interruptionEventStream.listen(
          (e) => _events.add(
            e.begin
                ? FocusEvent.interruptionBegan
                : FocusEvent.interruptionEnded,
          ),
        ),
      )
      ..add(
        session.becomingNoisyEventStream.listen(
          (_) => _events.add(FocusEvent.becomingNoisy),
        ),
      );
    return session;
  }

  @override
  Future<bool> activate() async {
    await configure();
    return (await _session!).setActive(true);
  }

  @override
  Future<void> release() async {
    final session = _session;
    if (session == null) return;
    await (await session).setActive(false);
  }
}
