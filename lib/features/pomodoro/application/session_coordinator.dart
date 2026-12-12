import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/clock/clock.dart';
import '../../../core/error/app_failure.dart';
import '../../../core/logging/app_logger.dart';
import '../domain/session_config.dart';
import '../domain/session_recovery.dart';
import '../domain/session_repository.dart';
import '../domain/session_snapshot.dart';
import '../domain/timer_engine.dart';
import 'cue_sink.dart';
import 'session_state.dart';

enum StartOutcome { started, alreadyActive, rejected, failed }

enum StopOutcome { cancelled, completedInstead, ignored, failed }

/// The single app-scoped owner of the Pomodoro session (Architecture.md §2–3,
/// docs/POMODORO_ENGINE.md §6).
///
/// * Every command and tick runs through one serial queue, so a boundary
///   and a command can never interleave. Each step first reconciles time,
///   so a phase that already ended cannot be paused or stopped retroactively.
/// * At most one scheduled tick and one queued tick exist (coalescing).
///   Callbacks are invalidated by handle identity; persisted writes are
///   guarded by `(sessionId, revision)`.
/// * Durable first: state visible to the user (Start, Pause, End, phase
///   change) and cue events are emitted only after the write committed.
///   A failed checkpoint keeps projecting time from the last saved state,
///   suppresses cues and offers Retry; it never claims success.
class SessionCoordinator extends Notifier<SessionState> {
  late SessionClock _clock;
  late TickScheduler _scheduler;
  late SessionRepository _repo;
  late CueSink _cues;
  late String Function() _newId;
  late AppLogger _log;

  Future<void> _tail = Future<void>.value();
  ScheduledTick? _tick;
  bool _tickQueued = false;
  bool _disposed = false;
  Future<void>? _restore;

  /// Last snapshot known to be durable for the current session.
  SessionSnapshot? _committed;

  /// Monotonic start of a session started by this process (exact summary).
  ({String sessionId, int monotonicMs})? _startedHere;

  @override
  SessionState build() {
    _clock = ref.read(sessionClockProvider);
    _scheduler = ref.read(tickSchedulerProvider);
    _repo = ref.read(sessionRepositoryProvider);
    _cues = ref.read(cueSinkProvider);
    _newId = ref.read(sessionIdGeneratorProvider);
    _log = ref.read(appLoggerProvider);
    ref.onDispose(() {
      _disposed = true;
      _cancelTick();
    });
    return SessionState.loading;
  }

  // ---------------------------------------------------------------- commands

  /// Loads and classifies a stored session once per app process.
  Future<void> restore() => _restore ??= _enqueue(_doRestore);

  /// "Try again" after the stored session could not be read at all.
  Future<void> retryRestore() => _enqueue(() async {
    if (state.issue?.kind != SessionIssueKind.loadFailed) return;
    await _doRestore();
  });

  /// Idempotent: while a session exists, further Starts are no-ops.
  Future<StartOutcome> start(SessionConfig config) => _enqueue(() async {
    if (state.hasSession) return StartOutcome.alreadyActive;
    if (state.kind == SessionViewKind.loading || state.cleanupBlocked) {
      return StartOutcome.rejected;
    }
    if (config.validate().isNotEmpty) return StartOutcome.rejected;
    _emit(state.copyWith(starting: true, issue: () => null));
    final now = _clock.now();
    final snap = TimerEngine.start(
      sessionId: _newId(),
      config: config,
      now: now,
      bootToken: _clock.bootToken,
    );
    try {
      await _insertClearingStaleTerminal(snap);
    } on SessionAlreadyExists {
      // A record we do not own appeared: surface it instead of replacing it.
      _emit(state.copyWith(starting: false));
      await _doRestore();
      return StartOutcome.failed;
    } catch (e) {
      _log.warning('session', 'start not saved', e);
      _emit(
        SessionState.idle.copyWith(
          issue: () => SessionIssue(
            SessionIssueKind.startFailed,
            _failureText('The session could not be started', e),
          ),
        ),
      );
      return StartOutcome.failed;
    }
    _committed = snap;
    _startedHere = (sessionId: snap.sessionId, monotonicMs: now.monotonicMs);
    // Reconcile again after the (possibly slow) write; deadlines unchanged.
    _emitView(SessionViewKind.active, snap);
    _scheduleNext();
    return StartOutcome.started;
  });

  Future<bool> pause() => _enqueue(() async {
    final view = state.snapshot;
    if (state.kind != SessionViewKind.active ||
        view?.status != SessionStatus.running) {
      return false;
    }
    final now = _clock.now();
    final r = TimerEngine.reconcile(view!, now, mode: ReconcileMode.silent);
    if (r.snapshot.status == SessionStatus.completed) {
      await _complete(r.snapshot);
      return false;
    }
    final paused = TimerEngine.pause(r.snapshot, now);
    if (!await _write(paused, failure: 'Couldn’t pause. Try again.')) {
      _emitView(SessionViewKind.active, r.snapshot);
      return false;
    }
    _cancelTick();
    _emitView(SessionViewKind.active, paused);
    return true;
  });

  Future<bool> resume() => _enqueue(() async {
    final view = state.snapshot;
    if (state.kind != SessionViewKind.active ||
        view?.status != SessionStatus.paused) {
      return false;
    }
    final now = _clock.now();
    final resumed = TimerEngine.resume(view!, now, bootToken: _clock.bootToken);
    if (!await _write(resumed, failure: 'Couldn’t resume. Try again.')) {
      return false;
    }
    _emitView(SessionViewKind.active, resumed);
    _scheduleNext();
    return true;
  });

  /// Confirmed Stop / End session. Does not pause first.
  Future<StopOutcome> stop() => _enqueue(() async {
    final view = state.snapshot;
    if (state.kind != SessionViewKind.active || view == null || !view.isLive) {
      return StopOutcome.ignored;
    }
    return _cancel(view);
  });

  Future<void> acknowledgeCompletion() => _enqueue(() async {
    if (state.kind != SessionViewKind.completed) return;
    await _clearAndGoIdle(state.snapshot!.sessionId, keepOnError: true);
  });

  /// Recovery "Resume": only now may effects (later: sound, DND, music)
  /// start. A paused session stays paused.
  Future<bool> resumeRecovered() => _enqueue(() async {
    final view = state.snapshot;
    final a = state.recovery;
    if (state.kind != SessionViewKind.recovery ||
        a?.kind != RecoveryKind.resumable ||
        view == null) {
      return false;
    }
    if (view.status == SessionStatus.paused) {
      _emitView(SessionViewKind.active, view, recovery: () => null);
      return true;
    }
    final now = _clock.now();
    final r = TimerEngine.reconcile(view, now, mode: ReconcileMode.catchUp);
    if (r.snapshot.status == SessionStatus.completed) {
      await _complete(r.snapshot);
      return false;
    }
    final owned = r.snapshot.copyWith(
      bootToken: () => _clock.bootToken,
      revision: _committed!.revision + 1,
      updatedAtUtcMs: now.wallMs,
    );
    if (!await _write(owned, failure: 'Couldn’t resume. Try again.')) {
      return false;
    }
    _emitView(SessionViewKind.active, owned, recovery: () => null);
    _scheduleNext();
    return true;
  });

  /// Recovery "End session" (also the only choice for invalid records).
  Future<void> endRecovered() => _enqueue(() async {
    final a = state.recovery;
    if (state.kind != SessionViewKind.recovery || a == null) return;
    final view = state.snapshot;
    if (a.kind == RecoveryKind.invalid || view == null) {
      await _clearAndGoIdle(a.sessionId, keepOnError: true);
      return;
    }
    await _cancel(view);
  });

  /// App returned to the foreground: re-anchor the clock and catch up
  /// without replaying cues. Safe to call repeatedly.
  Future<void> onAppResumed() => _enqueue(() async {
    await _clock.resync();
    final view = state.snapshot;
    if (view == null || view.status != SessionStatus.running) return;
    if (state.kind != SessionViewKind.active &&
        state.kind != SessionViewKind.recovery) {
      return;
    }
    await _reconcileAndCheckpoint(ReconcileMode.catchUp);
  });

  /// Retry after [SessionIssueKind.saveFailed].
  Future<bool> retrySave() => _enqueue(() async {
    final view = state.snapshot;
    if (!state.unsaved || view == null || _committed == null) return false;
    try {
      await _repo.update(view, expectedRevision: _committed!.revision);
    } catch (e) {
      _log.warning('session', 'retry save failed', e);
      return false;
    }
    _committed = view;
    _emit(state.copyWith(unsaved: false, issue: () => null));
    return true;
  });

  void dismissIssue() {
    if (state.issue != null && !state.unsaved) {
      _emit(state.copyWith(issue: () => null));
    }
  }

  // ------------------------------------------------------------- internals

  Future<T> _enqueue<T>(Future<T> Function() op) {
    final run = _tail.then((_) {
      if (_disposed) throw StateError('session coordinator disposed');
      return op();
    });
    // A failed step never poisons the queue; the caller still sees it.
    _tail = run.then<void>(
      (_) {},
      onError: (Object e, StackTrace st) {
        if (!_disposed) _log.error('session', 'command failed', e, st);
      },
    );
    return run;
  }

  Future<void> _doRestore() async {
    await _clock.resync();
    final StoredSession stored;
    try {
      stored = await _repo.load();
    } catch (e) {
      _log.warning('session', 'load failed', e);
      _emit(
        SessionState(
          kind: SessionViewKind.recovery,
          recovery: const RecoveryAssessment.invalid(
            diagnostic: 'The saved session could not be read.',
          ),
          issue: SessionIssue(
            SessionIssueKind.loadFailed,
            _failureText('The saved session could not be read', e),
          ),
        ),
      );
      return;
    }
    switch (stored) {
      case NoStoredSession():
        _emit(SessionState.idle);
      case InvalidStoredSession(:final reason, :final sessionId):
        _log.warning('session', 'invalid stored session: $reason');
        _emit(
          SessionState(
            kind: SessionViewKind.recovery,
            recovery: RecoveryAssessment.invalid(
              diagnostic: reason,
              sessionId: sessionId,
            ),
          ),
        );
      case ValidStoredSession(:final snapshot):
        await _classify(snapshot);
    }
  }

  Future<void> _classify(SessionSnapshot stored) async {
    _committed = stored;
    _startedHere = null;
    final a = SessionRecovery.assess(
      stored,
      now: _clock.now(),
      currentBootToken: _clock.bootToken,
    );
    switch (a.kind) {
      case RecoveryKind.completed:
        await _complete(a.snapshot!);
      case RecoveryKind.cancelled:
        await _clearAndGoIdle(stored.sessionId, keepOnError: false);
      case RecoveryKind.invalid:
        _emit(SessionState(kind: SessionViewKind.recovery, recovery: a));
      case RecoveryKind.resumable:
        _emitView(SessionViewKind.recovery, a.snapshot!, recovery: () => a);
        _scheduleNext();
    }
  }

  Future<StopOutcome> _cancel(SessionSnapshot view) async {
    final now = _clock.now();
    final r = TimerEngine.reconcile(view, now, mode: ReconcileMode.silent);
    if (r.snapshot.status == SessionStatus.completed) {
      await _complete(r.snapshot);
      return StopOutcome.completedInstead;
    }
    final cancelled = TimerEngine.cancel(r.snapshot, now);
    if (!await _write(
      cancelled,
      failure: 'Couldn’t end the session. Try again.',
    )) {
      return StopOutcome.failed;
    }
    _cancelTick();
    await _clearAndGoIdle(cancelled.sessionId, keepOnError: false);
    return StopOutcome.cancelled;
  }

  Future<void> _onTick() async {
    final view = state.snapshot;
    if (view == null || view.status != SessionStatus.running) return;
    final mode = state.kind == SessionViewKind.recovery
        ? ReconcileMode.catchUp
        : ReconcileMode.live;
    await _reconcileAndCheckpoint(mode);
  }

  Future<void> _reconcileAndCheckpoint(ReconcileMode mode) async {
    final view = state.snapshot!;
    final now = _clock.now();
    final r = TimerEngine.reconcile(view, now, mode: mode);
    if (r.snapshot.status == SessionStatus.completed) {
      await _complete(r.snapshot);
      return;
    }
    if (!r.changed || state.kind == SessionViewKind.recovery) {
      // Recovery projects in memory only until the user decides.
      _emitView(state.kind, r.snapshot);
      _scheduleNext();
      return;
    }
    if (state.unsaved) {
      // Degraded: keep time honest on screen, but no undurable cue and no
      // automatic retry loop. Retry or the next command writes again.
      _emitView(state.kind, r.snapshot);
      _scheduleNext();
      return;
    }
    try {
      await _repo.update(r.snapshot, expectedRevision: _committed!.revision);
      _committed = r.snapshot;
    } catch (e) {
      _log.warning('session', 'checkpoint not saved', e);
      _emitView(state.kind, r.snapshot);
      _emit(
        state.copyWith(
          unsaved: true,
          issue: () => const SessionIssue(
            SessionIssueKind.saveFailed,
            'Progress couldn’t be saved. The timer keeps running; sounds '
            'are paused until it is saved.',
          ),
        ),
      );
      _scheduleNext();
      return;
    }
    _emitView(state.kind, r.snapshot);
    if (r.cue != null) _dispatchCue(r.cue!, r.snapshot);
    _scheduleNext();
  }

  Future<void> _complete(SessionSnapshot completed) async {
    _cancelTick();
    var unsaved = false;
    if (_committed?.status != SessionStatus.completed) {
      try {
        await _repo.update(completed, expectedRevision: _committed!.revision);
        _committed = completed;
      } catch (e) {
        // Still a fact derived from time; cold start would reach the same
        // result from the last saved state.
        _log.warning('session', 'completion not saved', e);
        unsaved = true;
      }
    }
    final started = _startedHere;
    _emit(
      SessionState(
        kind: SessionViewKind.completed,
        snapshot: completed,
        summary: CompletionSummary.of(
          completed,
          startMonotonicMs: started?.sessionId == completed.sessionId
              ? started!.monotonicMs
              : null,
        ),
        unsaved: unsaved,
        issue: unsaved
            ? const SessionIssue(
                SessionIssueKind.saveFailed,
                'The result couldn’t be saved yet.',
              )
            : null,
      ),
    );
  }

  /// Phase 8: after an effect owner (DND) resolved its obligation, clears
  /// the retained terminal record and lifts [SessionState.cleanupBlocked].
  /// Never touches a live (running/paused) record. Returns whether the
  /// block is gone.
  Future<bool> retryCleanupClear() => _enqueue(() async {
    if (!state.cleanupBlocked) return true;
    final StoredSession stored;
    try {
      stored = await _repo.load();
    } catch (e) {
      _log.warning('session', 'retry clear: load failed', e);
      return false;
    }
    switch (stored) {
      case NoStoredSession():
        _emit(SessionState.idle);
        return true;
      case ValidStoredSession(:final snapshot)
          when snapshot.status == SessionStatus.running ||
              snapshot.status == SessionStatus.paused:
        return false;
      case ValidStoredSession(:final snapshot):
        await _clearAndGoIdle(snapshot.sessionId, keepOnError: true);
      case InvalidStoredSession(:final sessionId):
        await _clearAndGoIdle(sessionId, keepOnError: true);
    }
    return !state.cleanupBlocked;
  });

  Future<void> _clearAndGoIdle(
    String? sessionId, {
    required bool keepOnError,
  }) async {
    final ClearOutcome outcome;
    try {
      outcome = await _repo.clear(sessionId);
    } catch (e) {
      _log.warning('session', 'clear failed', e);
      if (keepOnError) {
        _emit(
          state.copyWith(
            issue: () => SessionIssue(
              SessionIssueKind.commandFailed,
              _failureText('Couldn’t finish up', e),
            ),
          ),
        );
        return;
      }
      // The terminal record stays; the next Start clears it first.
      _resetSession();
      _emit(SessionState.idle);
      return;
    }
    _resetSession();
    _emit(
      outcome == ClearOutcome.cleanupPending
          ? SessionState.idle.copyWith(cleanupBlocked: true)
          : SessionState.idle,
    );
  }

  /// Start after a cancelled/unacknowledged record could not be cleared:
  /// clear it (never a live one) and insert once more.
  Future<void> _insertClearingStaleTerminal(SessionSnapshot snap) async {
    try {
      await _repo.insert(snap);
    } on SessionAlreadyExists {
      final stored = await _repo.load();
      if (stored is ValidStoredSession &&
          stored.snapshot.status == SessionStatus.cancelled &&
          await _repo.clear(stored.snapshot.sessionId) ==
              ClearOutcome.cleared) {
        await _repo.insert(snap);
        return;
      }
      rethrow;
    }
  }

  /// Persists a command result against the last durable revision.
  Future<bool> _write(SessionSnapshot next, {required String failure}) async {
    try {
      await _repo.update(next, expectedRevision: _committed!.revision);
    } catch (e) {
      _log.warning('session', 'command not saved', e);
      _emit(
        state.copyWith(
          issue: () => SessionIssue(SessionIssueKind.commandFailed, failure),
        ),
      );
      return false;
    }
    _committed = next;
    _emit(state.copyWith(unsaved: false, issue: () => null));
    return true;
  }

  void _dispatchCue(CueToken token, SessionSnapshot committed) {
    final phase = committed.phase;
    final shown = TimerEngine.displaySeconds(
      TimerEngine.remainingMs(committed, _clock.now().monotonicMs),
    );
    if (phase == null ||
        committed.phaseOrdinal != token.phaseOrdinal ||
        shown != token.secondsRemaining) {
      // The write took longer than the second it was for: a late cue would
      // overlap the next one. At most once beats late.
      _log.debug('cue', 'late cue dropped');
      return;
    }
    try {
      _cues.dispatch(
        CueEvent(
          token: token,
          revision: committed.revision,
          phaseKind: phase.kind,
          isFinalPhase: phase.isFinal,
          audible: committed.config.cueEnabled,
        ),
      );
    } catch (e) {
      _log.warning('cue', 'cue sink failed', e);
    }
  }

  void _scheduleNext() {
    _cancelTick();
    final view = state.snapshot;
    if (_disposed || view == null || view.status != SessionStatus.running) {
      return;
    }
    if (state.kind != SessionViewKind.active &&
        state.kind != SessionViewKind.recovery) {
      return;
    }
    final wait = TimerEngine.msUntilNextDisplayChange(
      view,
      _clock.now().monotonicMs,
    );
    late final ScheduledTick handle;
    handle = _scheduler.schedule(Duration(milliseconds: wait), () {
      if (_disposed || !identical(_tick, handle)) return; // stale callback
      _tick = null;
      if (_tickQueued) return; // coalesce
      _tickQueued = true;
      unawaited(
        _enqueue(() async {
          _tickQueued = false;
          await _onTick();
        }),
      );
    });
    _tick = handle;
  }

  void _cancelTick() {
    _tick?.cancel();
    _tick = null;
  }

  void _resetSession() {
    _cancelTick();
    _committed = null;
    _startedHere = null;
  }

  void _emitView(
    SessionViewKind kind,
    SessionSnapshot snap, {
    RecoveryAssessment? Function()? recovery,
  }) {
    final rem = TimerEngine.remainingMs(snap, _clock.now().monotonicMs);
    _emit(
      state.copyWith(
        kind: kind,
        snapshot: () => snap,
        remainingMs: rem,
        recovery: recovery,
        starting: false,
      ),
    );
  }

  void _emit(SessionState next) {
    if (!_disposed) state = next;
  }

  static String _failureText(String prefix, Object e) {
    final f = AppFailure.from(e, fallback: FailureKind.database);
    return '$prefix. ${f.userMessage}';
  }
}

final sessionCoordinatorProvider =
    NotifierProvider<SessionCoordinator, SessionState>(SessionCoordinator.new);
