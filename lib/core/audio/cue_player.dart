/// Port of the one short countdown cue player (Phase 7,
/// docs/AUDIO_INTEGRATION.md §6). Pure Dart; the just_audio adapter lives
/// next to it, tests use a scriptable fake.
///
/// The cue player is not a music engine: it owns no playlist, publishes no
/// media session and never requests audio focus by itself (the
/// AudioCoordinator does, through the shared audio session).
library;

abstract interface class CuePlayer {
  /// Length of the bundled asset (strictly below 250 ms).
  Duration get cueDuration;

  /// Decodes the bundled asset once and keeps it ready. Idempotent while
  /// ready; after a failure the next call retries once. `true` = ready.
  Future<bool> preload();

  /// Starts one cue from the beginning at [gain] (0..1, app-relative).
  /// Completes when the start was dispatched, never when the cue ends.
  /// `false` = not ready or the platform refused.
  Future<bool> play(double gain);

  /// Stops any cue at once and rewinds. `true` = acknowledged.
  Future<bool> silence();

  /// Frees the decoder after a session; a later [preload] works again.
  Future<void> release();

  Future<void> dispose();
}
