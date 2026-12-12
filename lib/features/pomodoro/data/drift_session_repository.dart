import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/error/app_failure.dart';
import '../domain/session_config.dart';
import '../domain/session_repository.dart';
import '../domain/session_snapshot.dart';

/// `active_session` singleton persistence (Database_local.md §2, §5).
///
/// * Plain INSERT (never INSERT OR REPLACE): a second Start can neither
///   replace a live session nor orphan its `session_effects` row.
/// * Updates are optimistic on `(session_id, revision)` so a stale writer
///   can never overwrite a newer state.
/// * Clearing refuses while a `session_effects` row carries a cleanup
///   obligation; Phase 4 creates none and never deletes one.
class DriftSessionRepository
    implements
        SessionRepository,
        PlaybackSnapshotRepository,
        DndEffectsRepository {
  DriftSessionRepository(this._db);

  final AppDatabase _db;

  @override
  Future<StoredSession> load() => _guard(() async {
    final row = await (_db.select(
      _db.activeSession,
    )..where((t) => t.singletonId.equals(1))).getSingleOrNull();
    if (row == null) return const NoStoredSession();
    final SessionSnapshot snapshot;
    try {
      snapshot = _toDomain(row);
    } on FormatException catch (e) {
      return InvalidStoredSession(reason: e.message, sessionId: row.sessionId);
    }
    final problems = snapshot.validate();
    if (problems.isNotEmpty) {
      return InvalidStoredSession(
        reason: problems.join('; '),
        sessionId: row.sessionId,
      );
    }
    return ValidStoredSession(snapshot);
  });

  @override
  Future<void> insert(SessionSnapshot s) => _guard(() async {
    _checkValid(s);
    await _db.transaction(() async {
      final existing = await (_db.selectOnly(
        _db.activeSession,
      )..addColumns([_db.activeSession.singletonId])).get();
      if (existing.isNotEmpty) throw const SessionAlreadyExists();
      await _db.into(_db.activeSession).insert(_toRow(s));
    });
  });

  @override
  Future<void> update(SessionSnapshot s, {required int expectedRevision}) =>
      _guard(() async {
        _checkValid(s);
        await _db.transaction(() async {
          final updated =
              await (_db.update(_db.activeSession)..where(
                    (t) =>
                        t.singletonId.equals(1) &
                        t.sessionId.equals(s.sessionId) &
                        t.revision.equals(expectedRevision),
                  ))
                  .write(_toRow(s));
          if (updated != 1) throw SessionRevisionConflict(expectedRevision);
        });
      });

  @override
  Future<ClearOutcome> clear(String? sessionId) => _guard(() async {
    return _db.transaction(() async {
      final row = await (_db.select(
        _db.activeSession,
      )..where((t) => t.singletonId.equals(1))).getSingleOrNull();
      if (row == null || (sessionId != null && row.sessionId != sessionId)) {
        return ClearOutcome.notFound;
      }
      final effects = await (_db.select(
        _db.sessionEffects,
      )..where((t) => t.sessionId.equals(row.sessionId))).getSingleOrNull();
      if (effects != null) {
        final obligation =
            effects.dndCleanupPending == 1 ||
            effects.reminderCleanupPending == 1 ||
            effects.dndRuleId != null;
        if (obligation) return ClearOutcome.cleanupPending;
        // Nothing left to clean up: the effects row may go with the session.
        await (_db.delete(
          _db.sessionEffects,
        )..where((t) => t.sessionId.equals(row.sessionId))).go();
      }
      await (_db.delete(
        _db.activeSession,
      )..where((t) => t.singletonId.equals(1))).go();
      return ClearOutcome.cleared;
    });
  });

  // ------------------------------------------------ DND obligation

  @override
  Future<bool> markDndPending(String sessionId, {required int nowMs}) =>
      _guard(() async {
        return _db.transaction(() async {
          final live =
              await (_db.select(_db.activeSession)..where(
                    (t) =>
                        t.singletonId.equals(1) &
                        t.sessionId.equals(sessionId) &
                        t.status.isIn(const ['running', 'paused']),
                  ))
                  .getSingleOrNull();
          if (live == null) return false;
          final existing = await (_db.select(
            _db.sessionEffects,
          )..where((t) => t.sessionId.equals(sessionId))).getSingleOrNull();
          if (existing == null) {
            await _db
                .into(_db.sessionEffects)
                .insert(
                  SessionEffectsCompanion.insert(
                    sessionId: Value(sessionId),
                    dndCleanupPending: const Value(1),
                    updatedAtMs: nowMs,
                  ),
                );
          } else {
            // Only the DND marker: playback snapshot and reminder untouched.
            await (_db.update(
              _db.sessionEffects,
            )..where((t) => t.sessionId.equals(sessionId))).write(
              SessionEffectsCompanion(
                dndCleanupPending: const Value(1),
                updatedAtMs: Value(nowMs),
              ),
            );
          }
          return true;
        });
      });

  @override
  Future<bool> recordDndRuleId(
    String sessionId,
    String ruleId, {
    required int nowMs,
  }) => _guard(() async {
    if (ruleId.isEmpty || ruleId.length > 256) {
      throw ArgumentError.value(ruleId.length, 'ruleId length');
    }
    final n =
        await (_db.update(_db.sessionEffects)..where(
              (t) =>
                  t.sessionId.equals(sessionId) & t.dndCleanupPending.equals(1),
            ))
            .write(
              SessionEffectsCompanion(
                dndRuleId: Value(ruleId),
                updatedAtMs: Value(nowMs),
              ),
            );
    return n == 1;
  });

  @override
  Future<void> clearDndObligation(String sessionId, {required int nowMs}) =>
      _guard(() async {
        await (_db.update(
          _db.sessionEffects,
        )..where((t) => t.sessionId.equals(sessionId))).write(
          SessionEffectsCompanion(
            dndCleanupPending: const Value(0),
            dndRuleId: const Value(null),
            updatedAtMs: Value(nowMs),
          ),
        );
      });

  @override
  Future<List<DndObligation>> pendingDndObligations() => _guard(() async {
    final rows =
        await (_db.select(_db.sessionEffects)..where(
              (t) => t.dndCleanupPending.equals(1) | t.dndRuleId.isNotNull(),
            ))
            .get();
    return [
      for (final r in rows)
        if (r.sessionId case final id?)
          DndObligation(sessionId: id, ruleId: r.dndRuleId),
    ];
  });

  // ------------------------------------------------ playback snapshot

  @override
  Future<String?> readPlaybackSnapshot(String sessionId) => _guard(() async {
    final row = await (_db.select(
      _db.sessionEffects,
    )..where((t) => t.sessionId.equals(sessionId))).getSingleOrNull();
    return row?.playbackSnapshotJson;
  });

  @override
  Future<bool> writePlaybackSnapshot(
    String sessionId,
    String json, {
    required int seq,
    required int nowMs,
  }) => _guard(() async {
    return _db.transaction(() async {
      final live =
          await (_db.select(_db.activeSession)..where(
                (t) =>
                    t.singletonId.equals(1) &
                    t.sessionId.equals(sessionId) &
                    t.status.isIn(const ['running', 'paused']),
              ))
              .getSingleOrNull();
      if (live == null) return false;
      final existing = await (_db.select(
        _db.sessionEffects,
      )..where((t) => t.sessionId.equals(sessionId))).getSingleOrNull();
      final storedSeq = _seqOf(existing?.playbackSnapshotJson);
      if (storedSeq != null && storedSeq > seq) return false;
      if (existing == null) {
        await _db
            .into(_db.sessionEffects)
            .insert(
              SessionEffectsCompanion.insert(
                sessionId: Value(sessionId),
                playbackSnapshotJson: Value(json),
                updatedAtMs: nowMs,
              ),
            );
      } else {
        // Only the snapshot columns: DND/reminder obligations untouched.
        await (_db.update(
          _db.sessionEffects,
        )..where((t) => t.sessionId.equals(sessionId))).write(
          SessionEffectsCompanion(
            playbackSnapshotJson: Value(json),
            updatedAtMs: Value(nowMs),
          ),
        );
      }
      return true;
    });
  });

  @override
  Future<void> clearPlaybackSnapshot(String sessionId, {required int nowMs}) =>
      _guard(() async {
        await (_db.update(
          _db.sessionEffects,
        )..where((t) => t.sessionId.equals(sessionId))).write(
          SessionEffectsCompanion(
            playbackSnapshotJson: const Value(null),
            updatedAtMs: Value(nowMs),
          ),
        );
      });

  /// `seq` of a stored snapshot, or `null` when absent/unreadable (an
  /// unreadable one may be replaced by a valid write).
  static int? _seqOf(String? json) {
    if (json == null) return null;
    try {
      final raw = jsonDecode(json);
      final seq = raw is Map<String, Object?> ? raw['seq'] : null;
      return seq is int ? seq : null;
    } on FormatException {
      return null;
    }
  }

  static void _checkValid(SessionSnapshot s) {
    final problems = s.validate();
    if (problems.isNotEmpty) {
      throw AppFailure(
        FailureKind.validation,
        debugDetail: 'session snapshot: ${problems.join('; ')}',
      );
    }
  }

  static Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on SessionAlreadyExists {
      rethrow;
    } on SessionRevisionConflict {
      rethrow;
    } on AppFailure {
      rethrow;
    } catch (e) {
      throw AppFailure.from(e, fallback: FailureKind.database);
    }
  }

  static ActiveSessionCompanion _toRow(SessionSnapshot s) =>
      ActiveSessionCompanion(
        singletonId: const Value(1),
        sessionId: Value(s.sessionId),
        status: Value(s.status.name),
        configJson: Value(s.config.encode()),
        configVersion: const Value(SessionConfig.currentVersion),
        phaseOrdinal: Value(s.phaseOrdinal),
        deadlineUtcMs: Value(s.deadlineUtcMs),
        deadlineMonotonicMs: Value(s.deadlineMonotonicMs),
        bootToken: Value(s.bootToken),
        pausedRemainingMs: Value(s.pausedRemainingMs),
        lastCueSecond: Value(s.lastCueSecond),
        revision: Value(s.revision),
        startedAtMs: Value(s.startedAtUtcMs),
        updatedAtMs: Value(s.updatedAtUtcMs),
      );

  static SessionSnapshot _toDomain(ActiveSessionRow r) {
    final status = SessionStatus.values
        .where((v) => v.name == r.status)
        .firstOrNull;
    if (status == null) throw FormatException('status ${r.status}');
    return SessionSnapshot(
      sessionId: r.sessionId,
      status: status,
      config: SessionConfig.decode(
        r.configJson,
        columnVersion: r.configVersion,
      ),
      phaseOrdinal: r.phaseOrdinal,
      deadlineUtcMs: r.deadlineUtcMs,
      deadlineMonotonicMs: r.deadlineMonotonicMs,
      bootToken: r.bootToken,
      pausedRemainingMs: r.pausedRemainingMs,
      lastCueSecond: r.lastCueSecond,
      revision: r.revision,
      startedAtUtcMs: r.startedAtMs,
      updatedAtUtcMs: r.updatedAtMs,
    );
  }
}
