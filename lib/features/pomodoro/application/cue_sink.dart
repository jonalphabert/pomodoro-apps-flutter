import '../../../core/logging/app_logger.dart';
import '../domain/timer_engine.dart';

/// Receives committed, eligible cue events (event-level contract, PRD §5).
/// Phase 7's AudioCoordinator implements this; Phase 4 ships only a
/// logging sink, so no sound is played and AC03 is met at event level only.
abstract interface class CueSink {
  /// Called synchronously after the cue marker was persisted. Must not
  /// throw or block; drop the event if `event.revision` is stale.
  void dispatch(CueEvent event);
}

class LoggingCueSink implements CueSink {
  const LoggingCueSink(this._logger);
  final AppLogger _logger;

  @override
  void dispatch(CueEvent event) => _logger.debug(
    'cue',
    'cue ${event.token.secondsRemaining}s phase=${event.token.phaseOrdinal} '
        'audible=${event.audible}',
  );
}

/// Forwards committed cue events to the sink attached at runtime (the
/// app-level AudioCoordinator), so the session coordinator never depends
/// on the audio layer and there is no provider cycle. Without a target the
/// fallback (logging) receives the event: visual warning only.
class CueRelay implements CueSink {
  CueRelay(this._fallback);

  final CueSink _fallback;

  /// Attached by the audio coordinator; `null` when none exists.
  CueSink? target;

  @override
  void dispatch(CueEvent event) => (target ?? _fallback).dispatch(event);
}
