import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/music/application/music_player_controller.dart';
import '../features/pomodoro/application/session_coordinator.dart';
import '../features/pomodoro/application/session_state.dart';

/// Temporary Phase 6 phase-boundary safeguard (docs/MUSIC_PLAYER.md §8).
///
/// Standalone music must not play through a Pomodoro focus/break/warning
/// before Phase 7 arbitration exists. While a session is starting, active
/// (running or paused), awaiting recovery consent, or still being restored
/// at startup, the player is stopped and refuses playback-initiating
/// commands. Leaving that state only re-enables explicit Play; nothing is
/// restored automatically. Independent of timer phases and cue rules; the
/// timer never waits for audio.
bool sessionExcludesStandalone(SessionState s) =>
    s.starting ||
    s.kind == SessionViewKind.loading ||
    s.kind == SessionViewKind.active ||
    s.kind == SessionViewKind.recovery;

/// Kept alive by the app startup; listens to the public session state only
/// (no Pomodoro internals) and drives the player's exclusion gate.
final standaloneExclusionGuardProvider = Provider<void>((ref) {
  void apply(bool excluded) => unawaited(
    ref.read(musicPlayerProvider.notifier).setSessionExclusion(excluded),
  );
  ref.listen<bool>(
    sessionCoordinatorProvider.select(sessionExcludesStandalone),
    (_, excluded) => apply(excluded),
  );
  // Initial sync outside provider initialisation (a provider must not
  // modify another provider while it is being built).
  final initial = sessionExcludesStandalone(
    ref.read(sessionCoordinatorProvider),
  );
  scheduleMicrotask(() {
    if (ref.mounted) apply(initial);
  });
});
