import 'session_config.dart';

enum PhaseKind { focus, breakPhase }

/// One planned phase. [ordinal] is zero-based over the whole session
/// (0..2×cycles−1); UI cycle numbers are one-based ([cycleNumber]).
class PhaseInfo {
  const PhaseInfo._(this.ordinal, this.cycles, this.durationMs);

  factory PhaseInfo.of(SessionConfig config, int ordinal) {
    RangeError.checkValueInInterval(ordinal, 0, config.phaseCount - 1);
    return PhaseInfo._(ordinal, config.cycles, config.phaseDurationMs(ordinal));
  }

  final int ordinal;
  final int cycles;
  final int durationMs;

  PhaseKind get kind => ordinal.isEven ? PhaseKind.focus : PhaseKind.breakPhase;
  int get cycleIndex => ordinal ~/ 2;
  int get cycleNumber => cycleIndex + 1;
  bool get isFinal => ordinal == cycles * 2 - 1;
}

/// Durable status, identical to `active_session.status`. "Idle" is the
/// absence of a record; "recoverable" is a startup UI wrapper, not a status.
enum SessionStatus { running, paused, completed, cancelled }

/// Immutable session state; the in-memory twin of the `active_session` row.
///
/// Ordinal mapping (documented storage contract, docs/POMODORO_ENGINE.md):
/// * running / paused / cancelled: the current phase, 0..phaseCount−1;
/// * completed: exactly `phaseCount` (one past the final break).
///
/// Running keeps both deadlines: [deadlineMonotonicMs] is the live truth,
/// [deadlineUtcMs] the durable fallback. Completed keeps the final deadline
/// (the completion instant). Paused keeps only [pausedRemainingMs].
class SessionSnapshot {
  const SessionSnapshot({
    required this.sessionId,
    required this.status,
    required this.config,
    required this.phaseOrdinal,
    required this.revision,
    required this.startedAtUtcMs,
    required this.updatedAtUtcMs,
    this.deadlineMonotonicMs,
    this.deadlineUtcMs,
    this.bootToken,
    this.pausedRemainingMs,
    this.lastCueSecond,
  });

  final String sessionId;
  final SessionStatus status;
  final SessionConfig config;
  final int phaseOrdinal;
  final int? deadlineMonotonicMs;
  final int? deadlineUtcMs;
  final String? bootToken;
  final int? pausedRemainingMs;

  /// Lowest warning second (5..1) of the current phase already handled
  /// (emitted, or deliberately skipped). Reset only on a new phase.
  final int? lastCueSecond;

  /// Incremented on every durable state change except the cue marker.
  final int revision;
  final int startedAtUtcMs;
  final int updatedAtUtcMs;

  bool get isTerminal =>
      status == SessionStatus.completed || status == SessionStatus.cancelled;
  bool get isLive =>
      status == SessionStatus.running || status == SessionStatus.paused;

  /// Current phase; `null` once completed.
  PhaseInfo? get phase => phaseOrdinal < config.phaseCount
      ? PhaseInfo.of(config, phaseOrdinal)
      : null;

  /// Focus blocks fully finished: a focus is complete once its break began.
  int get completedFocusBlocks => status == SessionStatus.completed
      ? config.cycles
      : (phaseOrdinal + 1) ~/ 2;

  /// Invariant violations; empty when the snapshot is consistent.
  List<String> validate() {
    final n = config.phaseCount;
    return [
      ...config.validate(),
      if (sessionId.isEmpty) 'sessionId empty',
      if (revision < 0) 'revision negative',
      if (lastCueSecond != null && (lastCueSecond! < 1 || lastCueSecond! > 5))
        'lastCueSecond out of range',
      ...switch (status) {
        SessionStatus.running => [
          if (phaseOrdinal < 0 || phaseOrdinal >= n)
            'phaseOrdinal out of range',
          if (deadlineUtcMs == null) 'running without deadline',
          if (pausedRemainingMs != null) 'running with paused remainder',
        ],
        SessionStatus.paused => [
          if (phaseOrdinal < 0 || phaseOrdinal >= n)
            'phaseOrdinal out of range',
          if (pausedRemainingMs == null ||
              pausedRemainingMs! <= 0 ||
              (phaseOrdinal >= 0 &&
                  phaseOrdinal < n &&
                  pausedRemainingMs! > config.phaseDurationMs(phaseOrdinal)))
            'paused remainder invalid',
          if (deadlineUtcMs != null || deadlineMonotonicMs != null)
            'paused with deadline',
        ],
        SessionStatus.completed => [
          if (phaseOrdinal != n) 'completed ordinal must equal phaseCount',
          if (pausedRemainingMs != null) 'completed with paused remainder',
        ],
        SessionStatus.cancelled => [
          if (phaseOrdinal < 0 || phaseOrdinal >= n)
            'phaseOrdinal out of range',
        ],
      },
    ];
  }

  SessionSnapshot copyWith({
    SessionStatus? status,
    int? phaseOrdinal,
    int? Function()? deadlineMonotonicMs,
    int? Function()? deadlineUtcMs,
    String? Function()? bootToken,
    int? Function()? pausedRemainingMs,
    int? Function()? lastCueSecond,
    int? revision,
    int? updatedAtUtcMs,
  }) => SessionSnapshot(
    sessionId: sessionId,
    config: config,
    startedAtUtcMs: startedAtUtcMs,
    status: status ?? this.status,
    phaseOrdinal: phaseOrdinal ?? this.phaseOrdinal,
    deadlineMonotonicMs: deadlineMonotonicMs != null
        ? deadlineMonotonicMs()
        : this.deadlineMonotonicMs,
    deadlineUtcMs: deadlineUtcMs != null ? deadlineUtcMs() : this.deadlineUtcMs,
    bootToken: bootToken != null ? bootToken() : this.bootToken,
    pausedRemainingMs: pausedRemainingMs != null
        ? pausedRemainingMs()
        : this.pausedRemainingMs,
    lastCueSecond: lastCueSecond != null ? lastCueSecond() : this.lastCueSecond,
    revision: revision ?? this.revision,
    updatedAtUtcMs: updatedAtUtcMs ?? this.updatedAtUtcMs,
  );

  @override
  bool operator ==(Object other) =>
      other is SessionSnapshot &&
      other.sessionId == sessionId &&
      other.status == status &&
      other.config == config &&
      other.phaseOrdinal == phaseOrdinal &&
      other.deadlineMonotonicMs == deadlineMonotonicMs &&
      other.deadlineUtcMs == deadlineUtcMs &&
      other.bootToken == bootToken &&
      other.pausedRemainingMs == pausedRemainingMs &&
      other.lastCueSecond == lastCueSecond &&
      other.revision == revision &&
      other.startedAtUtcMs == startedAtUtcMs &&
      other.updatedAtUtcMs == updatedAtUtcMs;

  @override
  int get hashCode => Object.hash(
    sessionId,
    status,
    phaseOrdinal,
    deadlineMonotonicMs,
    deadlineUtcMs,
    bootToken,
    pausedRemainingMs,
    lastCueSecond,
    revision,
    startedAtUtcMs,
    updatedAtUtcMs,
  );

  @override
  String toString() =>
      'SessionSnapshot(${status.name}, ordinal=$phaseOrdinal, rev=$revision, '
      'cue=$lastCueSecond)';
}
