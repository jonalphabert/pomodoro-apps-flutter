import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/core/logging/app_logger.dart';
import 'package:focusflow/features/pomodoro/application/cue_sink.dart';
import 'package:focusflow/features/pomodoro/application/session_coordinator.dart';
import 'package:focusflow/features/pomodoro/application/session_state.dart';
import 'package:focusflow/features/pomodoro/data/drift_session_repository.dart';
import 'package:focusflow/features/pomodoro/domain/pomodoro_config.dart';
import 'package:focusflow/features/pomodoro/domain/session_config.dart';
import 'package:focusflow/features/pomodoro/domain/session_repository.dart';
import 'package:focusflow/features/pomodoro/domain/session_snapshot.dart';
import 'package:focusflow/features/pomodoro/domain/timer_engine.dart';

import 'fake_clock.dart';

const minuteMs = 60 * 1000;

SessionConfig testConfig({
  int focusMin = 25,
  int breakMin = 5,
  int cycles = 2,
  bool cueEnabled = true,
}) => SessionConfig(
  preset: SessionPreset.custom,
  focusSeconds: focusMin * 60,
  breakSeconds: breakMin * 60,
  cycles: cycles,
  cueEnabled: cueEnabled,
);

class RecordingCueSink implements CueSink {
  final events = <CueEvent>[];
  List<int> get seconds => [for (final e in events) e.token.secondsRemaining];

  @override
  void dispatch(CueEvent event) => events.add(event);
}

/// Wraps the real repository so tests can inject failures and hold writes
/// open (controlled futures) to explore interleavings.
class ControlledRepository implements SessionRepository {
  ControlledRepository(this.inner);

  final SessionRepository inner;
  int failInserts = 0;
  int failUpdates = 0;
  int failClears = 0;
  bool failLoad = false;
  Completer<void>? gate;
  int inserts = 0;
  int updates = 0;

  Future<void> _wait() async {
    final g = gate;
    if (g != null) await g.future;
  }

  @override
  Future<StoredSession> load() async {
    if (failLoad) throw StateError('load failed');
    return inner.load();
  }

  @override
  Future<void> insert(SessionSnapshot snapshot) async {
    await _wait();
    inserts++;
    if (failInserts > 0) {
      failInserts--;
      throw StateError('insert failed');
    }
    return inner.insert(snapshot);
  }

  @override
  Future<void> update(
    SessionSnapshot snapshot, {
    required int expectedRevision,
  }) async {
    await _wait();
    updates++;
    if (failUpdates > 0) {
      failUpdates--;
      throw StateError('update failed');
    }
    return inner.update(snapshot, expectedRevision: expectedRevision);
  }

  @override
  Future<ClearOutcome> clear(String? sessionId) async {
    await _wait();
    if (failClears > 0) {
      failClears--;
      throw StateError('clear failed');
    }
    return inner.clear(sessionId);
  }
}

/// Minimal in-memory implementation of the port (same contract as the
/// Drift one) for widget tests that do not use a database. Completes via
/// microtasks only, so it is safe inside `testWidgets`.
class InMemorySessionRepository implements SessionRepository {
  SessionSnapshot? stored;

  @override
  Future<StoredSession> load() async =>
      stored == null ? const NoStoredSession() : ValidStoredSession(stored!);

  @override
  Future<void> insert(SessionSnapshot snapshot) async {
    if (stored != null) throw const SessionAlreadyExists();
    stored = snapshot;
  }

  @override
  Future<void> update(
    SessionSnapshot snapshot, {
    required int expectedRevision,
  }) async {
    final s = stored;
    if (s == null ||
        s.sessionId != snapshot.sessionId ||
        s.revision != expectedRevision) {
      throw SessionRevisionConflict(expectedRevision);
    }
    stored = snapshot;
  }

  @override
  Future<ClearOutcome> clear(String? sessionId) async {
    final s = stored;
    if (s == null || (sessionId != null && s.sessionId != sessionId)) {
      return ClearOutcome.notFound;
    }
    stored = null;
    return ClearOutcome.cleared;
  }
}

/// One app process: its own container, clock state and scheduler, sharing
/// [db] with later "processes" to model a cold restart.
class SessionHarness {
  SessionHarness({
    required this.db,
    FakeSessionClock? clock,
    Future<void> Function() settle = flushAsync,
    List<Override> extra = const [],

    /// `false` keeps the production [CueRelay] so an AudioCoordinator in
    /// [extra] receives the committed cue events (Phase 7 tests).
    bool recordCues = true,
  }) : clock = clock ?? FakeSessionClock() {
    scheduler = FakeScheduler(this.clock, settle: settle);
    repo = ControlledRepository(DriftSessionRepository(db));
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        appLoggerProvider.overrideWithValue(
          AppLogger(sink: (level, tag, message) => logs.add('$tag $message')),
        ),
        sessionClockProvider.overrideWithValue(this.clock),
        tickSchedulerProvider.overrideWithValue(scheduler),
        sessionRepositoryProvider.overrideWithValue(repo),
        if (recordCues) cueSinkProvider.overrideWithValue(cues),
        sessionIdGeneratorProvider.overrideWithValue(() => 'session-${++_ids}'),
        ...extra,
      ],
      retry: (_, _) => null,
    );
    // Keep the coordinator alive like the app does (router listens).
    _sub = container.listen<SessionState>(
      sessionCoordinatorProvider,
      (_, next) => states.add(next),
    );
  }

  final AppDatabase db;
  final FakeSessionClock clock;
  late final FakeScheduler scheduler;
  late final ControlledRepository repo;
  late final ProviderContainer container;
  late final ProviderSubscription<SessionState> _sub;
  final cues = RecordingCueSink();
  final logs = <String>[];
  final states = <SessionState>[];
  static int _ids = 0;

  SessionCoordinator get coordinator =>
      container.read(sessionCoordinatorProvider.notifier);
  SessionState get state => container.read(sessionCoordinatorProvider);

  int get remainingMs => state.snapshot == null
      ? 0
      : TimerEngine.remainingMs(state.snapshot!, clock.monotonicMs);

  Future<void> restore() async {
    await coordinator.restore();
    await scheduler.settle();
  }

  Future<StartOutcome> start([SessionConfig? config]) async {
    final r = await coordinator.start(config ?? testConfig());
    await scheduler.settle();
    return r;
  }

  Future<SessionRow?> row() => (db.select(db.activeSession)).getSingleOrNull();

  /// Simulates process death: the container goes away, the DB stays.
  void kill() {
    _sub.close();
    container.dispose();
  }
}

typedef SessionRow = ActiveSessionRow;

/// Inserts a raw `active_session` row (for corrupt / legacy fixtures).
Future<void> insertRawSession(
  AppDatabase db, {
  String sessionId = 'legacy-1',
  String status = 'cancelled',
  String configJson = '{}',
  int configVersion = SessionConfig.currentVersion,
  int phaseOrdinal = 0,
  int? deadlineUtcMs,
  int? pausedRemainingMs,
}) => db
    .into(db.activeSession)
    .insert(
      ActiveSessionCompanion.insert(
        singletonId: const Value(1),
        sessionId: sessionId,
        status: status,
        configJson: configJson,
        configVersion: Value(configVersion),
        phaseOrdinal: phaseOrdinal,
        deadlineUtcMs: Value(deadlineUtcMs),
        pausedRemainingMs: Value(pausedRemainingMs),
        revision: 0,
        startedAtMs: 1,
        updatedAtMs: 1,
      ),
    );
