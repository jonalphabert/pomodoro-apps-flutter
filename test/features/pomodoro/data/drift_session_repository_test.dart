import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/clock/clock.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/core/error/app_failure.dart';
import 'package:focusflow/features/pomodoro/data/drift_session_repository.dart';
import 'package:focusflow/features/pomodoro/domain/session_config.dart';
import 'package:focusflow/features/pomodoro/domain/session_repository.dart';
import 'package:focusflow/features/pomodoro/domain/session_snapshot.dart';
import 'package:focusflow/features/pomodoro/domain/timer_engine.dart';

import '../../../helpers/session_harness.dart';
import '../../../helpers/test_database.dart';

SessionSnapshot started(String id, {SessionConfig? config}) =>
    TimerEngine.start(
      sessionId: id,
      config: config ?? testConfig(),
      now: const ClockSample(monotonicMs: 1000, wallMs: 1767225600000),
      bootToken: 'boot-1',
    );

void main() {
  late AppDatabase db;
  late DriftSessionRepository repo;

  setUp(() {
    db = memoryDatabase();
    repo = DriftSessionRepository(db);
  });
  tearDown(() => db.close());

  test('empty → NoStoredSession', () async {
    expect(await repo.load(), isA<NoStoredSession>());
  });

  test('insert/load round-trips every column', () async {
    final s = started('a');
    await repo.insert(s);
    final loaded = await repo.load() as ValidStoredSession;
    expect(loaded.snapshot, s);
    final row = await db.select(db.activeSession).getSingle();
    expect(row.singletonId, 1);
    expect(row.status, 'running');
    expect(row.configVersion, SessionConfig.currentVersion);
    expect(row.deadlineMonotonicMs, s.deadlineMonotonicMs);
    expect(row.bootToken, 'boot-1');
    expect(row.lastCueSecond, isNull);
  });

  test(
    'T03/T28 second insert is refused, the first session is intact',
    () async {
      final a = started('a');
      await repo.insert(a);
      await expectLater(
        repo.insert(started('b')),
        throwsA(isA<SessionAlreadyExists>()),
      );
      expect((await repo.load() as ValidStoredSession).snapshot.sessionId, 'a');
    },
  );

  test('T03 concurrent inserts commit exactly one session', () async {
    final results = await Future.wait([
      repo.insert(started('a')).then((_) => 'ok', onError: (Object e) => '$e'),
      repo.insert(started('b')).then((_) => 'ok', onError: (Object e) => '$e'),
    ]);
    expect(results.where((r) => r == 'ok'), hasLength(1));
    expect(await db.select(db.activeSession).get(), hasLength(1));
  });

  test('update is optimistic on session id and revision', () async {
    final a = started('a');
    await repo.insert(a);
    final paused = TimerEngine.pause(
      a,
      const ClockSample(monotonicMs: 2000, wallMs: 1767225601000),
    );
    await repo.update(paused, expectedRevision: 0);
    expect((await repo.load() as ValidStoredSession).snapshot, paused);
    // Stale writer (still thinks revision 0) is rejected.
    await expectLater(
      repo.update(paused, expectedRevision: 0),
      throwsA(isA<SessionRevisionConflict>()),
    );
    // Another session ID never overwrites this one.
    final other = started('b').copyWith(revision: 1);
    await expectLater(
      repo.update(other, expectedRevision: 1),
      throwsA(isA<SessionRevisionConflict>()),
    );
  });

  test('invalid snapshots are rejected before SQL', () async {
    final bad = started('a').copyWith(phaseOrdinal: 99);
    await expectLater(
      repo.insert(bad),
      throwsA(
        isA<AppFailure>().having((f) => f.kind, 'kind', FailureKind.validation),
      ),
    );
    expect(await db.select(db.activeSession).get(), isEmpty);
  });

  test(
    'schema CHECKs still guard raw writes (running needs a deadline)',
    () async {
      await expectLater(
        insertRawSession(
          db,
          status: 'running',
          configJson: testConfig().encode(),
        ),
        throwsA(anything),
      );
    },
  );

  group('T28 invalid stored rows are reported, not guessed', () {
    test('corrupt JSON', () async {
      await insertRawSession(db, sessionId: 'x', configJson: '{broken');
      final r = await repo.load();
      expect(r, isA<InvalidStoredSession>());
      expect((r as InvalidStoredSession).sessionId, 'x');
      expect(
        await db.select(db.activeSession).get(),
        hasLength(1),
        reason: 'data preserved',
      );
    });

    test('unsupported config_version', () async {
      await insertRawSession(
        db,
        configJson: testConfig().encode(),
        configVersion: 7,
      );
      expect(await repo.load(), isA<InvalidStoredSession>());
    });

    test('broken invariants (ordinal beyond plan)', () async {
      await insertRawSession(
        db,
        configJson: testConfig().encode(),
        phaseOrdinal: 9,
      );
      final r = await repo.load() as InvalidStoredSession;
      expect(r.reason, contains('phaseOrdinal'));
    });
  });

  group('clear and cleanup obligations', () {
    Future<void> effects(
      String id, {
      int dnd = 0,
      int reminder = 0,
      String? rule,
    }) => db
        .into(db.sessionEffects)
        .insert(
          SessionEffectsCompanion.insert(
            sessionId: Value(id),
            dndRuleId: Value(rule),
            dndCleanupPending: Value(dnd),
            reminderCleanupPending: Value(reminder),
            updatedAtMs: 1,
          ),
        );

    test('clears a terminal record', () async {
      final a = started('a');
      await repo.insert(a);
      expect(await repo.clear('a'), ClearOutcome.cleared);
      expect(await repo.load(), isA<NoStoredSession>());
      expect(await repo.clear('a'), ClearOutcome.notFound);
    });

    test('does not clear another session id', () async {
      await repo.insert(started('a'));
      expect(await repo.clear('b'), ClearOutcome.notFound);
      expect(await repo.load(), isA<ValidStoredSession>());
    });

    test('pending DND / reminder cleanup preserves both rows', () async {
      for (final (dnd, reminder, rule) in [
        (1, 0, null),
        (0, 1, null),
        (0, 0, 'rule-1'),
      ]) {
        await insertRawSession(
          db,
          sessionId: 'old',
          configJson: testConfig().encode(),
        );
        await effects('old', dnd: dnd, reminder: reminder, rule: rule);
        expect(await repo.clear('old'), ClearOutcome.cleanupPending);
        expect(await db.select(db.activeSession).get(), hasLength(1));
        expect(await db.select(db.sessionEffects).get(), hasLength(1));
        await db.delete(db.sessionEffects).go();
        await db.delete(db.activeSession).go();
      }
    });

    test(
      'an effects row without obligations is removed with the session',
      () async {
        await insertRawSession(
          db,
          sessionId: 'old',
          configJson: testConfig().encode(),
        );
        await effects('old');
        expect(await repo.clear('old'), ClearOutcome.cleared);
        expect(await db.select(db.sessionEffects).get(), isEmpty);
        expect(await db.select(db.activeSession).get(), isEmpty);
      },
    );

    test('clear(null) removes an unreadable singleton', () async {
      await insertRawSession(db, configJson: 'garbage');
      expect(await repo.clear(null), ClearOutcome.cleared);
    });
  });

  test('persists across reopen of a file database', () async {
    final t = tempFileDatabase();
    addTearDown(() => t.dir.deleteSync(recursive: true));
    final first = t.open();
    await DriftSessionRepository(first).insert(started('a'));
    await first.close();
    final second = t.open();
    addTearDown(second.close);
    final r = await DriftSessionRepository(second).load();
    expect((r as ValidStoredSession).snapshot.sessionId, 'a');
  });

  test('settings and playlists are untouched by session writes', () async {
    final before = await db.select(db.settings).getSingle();
    await repo.insert(started('a'));
    await repo.clear('a');
    expect(await db.select(db.settings).getSingle(), before);
  });

  group('Phase 7 playback snapshot (session_effects)', () {
    String json(int seq) => '{"v":1,"seq":$seq}';

    test('upserts only for the live stored session', () async {
      expect(
        await repo.writePlaybackSnapshot('a', json(1), seq: 1, nowMs: 5),
        isFalse,
        reason: 'no session row: FK owner missing',
      );
      await repo.insert(started('a'));
      expect(
        await repo.writePlaybackSnapshot('a', json(1), seq: 1, nowMs: 5),
        isTrue,
      );
      expect(await repo.readPlaybackSnapshot('a'), json(1));
      expect(
        await repo.writePlaybackSnapshot('a', json(2), seq: 2, nowMs: 6),
        isTrue,
      );
      expect(await repo.readPlaybackSnapshot('a'), json(2));
      expect(
        await repo.writePlaybackSnapshot('b', json(3), seq: 3, nowMs: 7),
        isFalse,
        reason: 'another session id',
      );
    });

    test('an older seq never overwrites a newer checkpoint', () async {
      await repo.insert(started('a'));
      await repo.writePlaybackSnapshot('a', json(5), seq: 5, nowMs: 5);
      expect(
        await repo.writePlaybackSnapshot('a', json(4), seq: 4, nowMs: 6),
        isFalse,
      );
      expect(await repo.readPlaybackSnapshot('a'), json(5));
    });

    test('terminal sessions are never resurrected by a late write', () async {
      final s = started('a');
      await repo.insert(s);
      final cancelled = TimerEngine.cancel(
        s,
        const ClockSample(monotonicMs: 2000, wallMs: 1767225601000),
      );
      await repo.update(cancelled, expectedRevision: s.revision);
      expect(
        await repo.writePlaybackSnapshot('a', json(1), seq: 1, nowMs: 5),
        isFalse,
      );
      expect(await repo.readPlaybackSnapshot('a'), isNull);
    });

    test('keeps DND/reminder obligations; clear sets only NULL', () async {
      await repo.insert(started('a'));
      await db
          .into(db.sessionEffects)
          .insert(
            SessionEffectsCompanion.insert(
              sessionId: const Value('a'),
              dndRuleId: const Value('rule-1'),
              reminderCleanupPending: const Value(1),
              updatedAtMs: 1,
            ),
          );
      await repo.writePlaybackSnapshot('a', json(1), seq: 1, nowMs: 5);
      var row = await db.select(db.sessionEffects).getSingle();
      expect(row.dndRuleId, 'rule-1');
      expect(row.reminderCleanupPending, 1);
      expect(row.playbackSnapshotJson, json(1));
      await repo.clearPlaybackSnapshot('a', nowMs: 9);
      row = await db.select(db.sessionEffects).getSingle();
      expect(row.playbackSnapshotJson, isNull);
      expect(row.dndRuleId, 'rule-1', reason: 'obligation preserved');
      expect(await repo.clear('a'), ClearOutcome.cleanupPending);
    });

    test('an obligation-free snapshot row goes with the session', () async {
      await repo.insert(started('a'));
      await repo.writePlaybackSnapshot('a', json(1), seq: 1, nowMs: 5);
      expect(await repo.clear('a'), ClearOutcome.cleared);
      expect(await db.select(db.sessionEffects).get(), isEmpty);
      // Clearing a missing snapshot row is harmless.
      await repo.clearPlaybackSnapshot('a', nowMs: 10);
    });

    test('unreadable stored snapshot may be replaced', () async {
      await repo.insert(started('a'));
      await db
          .into(db.sessionEffects)
          .insert(
            SessionEffectsCompanion.insert(
              sessionId: const Value('a'),
              playbackSnapshotJson: const Value('garbage'),
              updatedAtMs: 1,
            ),
          );
      expect(
        await repo.writePlaybackSnapshot('a', json(1), seq: 1, nowMs: 5),
        isTrue,
      );
    });
  });

  group('Phase 8 DND obligation (session_effects)', () {
    Future<SessionEffectRow?> effects(String id) => (db.select(
      db.sessionEffects,
    )..where((t) => t.sessionId.equals(id))).getSingleOrNull();

    test(
      'intent only for the live stored session; never for a terminal one',
      () async {
        expect(await repo.markDndPending('a', nowMs: 1), isFalse);
        final s = started('a');
        await repo.insert(s);
        expect(await repo.markDndPending('a', nowMs: 2), isTrue);
        expect((await effects('a'))!.dndCleanupPending, 1);
        final cancelled = TimerEngine.cancel(
          s,
          const ClockSample(monotonicMs: 2000, wallMs: 1767225601000),
        );
        await repo.update(cancelled, expectedRevision: s.revision);
        await repo.clearDndObligation('a', nowMs: 3);
        expect(await repo.markDndPending('a', nowMs: 4), isFalse);
      },
    );

    test('preserves the playback snapshot and the reminder marker', () async {
      await repo.insert(started('a'));
      await repo.writePlaybackSnapshot(
        'a',
        '{"v":1,"seq":1}',
        seq: 1,
        nowMs: 1,
      );
      await (db.update(
        db.sessionEffects,
      )..where((t) => t.sessionId.equals('a'))).write(
        const SessionEffectsCompanion(reminderCleanupPending: Value(1)),
      );
      await repo.markDndPending('a', nowMs: 2);
      expect(await repo.recordDndRuleId('a', 'rule-9', nowMs: 3), isTrue);
      await repo.clearDndObligation('a', nowMs: 4);
      final e = (await effects('a'))!;
      expect(e.playbackSnapshotJson, '{"v":1,"seq":1}');
      expect(e.reminderCleanupPending, 1);
      expect(e.dndCleanupPending, 0);
      expect(e.dndRuleId, isNull);
    });

    test('rule id is recorded only while the obligation is pending (also '
        'after the session ended) and is length-checked', () async {
      final s = started('a');
      await repo.insert(s);
      expect(await repo.recordDndRuleId('a', 'r', nowMs: 1), isFalse);
      await repo.markDndPending('a', nowMs: 2);
      await repo.update(
        TimerEngine.cancel(
          s,
          const ClockSample(monotonicMs: 2000, wallMs: 1767225601000),
        ),
        expectedRevision: s.revision,
      );
      expect(await repo.recordDndRuleId('a', 'r', nowMs: 3), isTrue);
      await expectLater(
        repo.recordDndRuleId('a', 'x' * 257, nowMs: 4),
        throwsA(anything),
      );
    });

    test('pending obligation blocks clearing the session; resolving it lets '
        'the terminal record go (with its effects row)', () async {
      final s = started('a');
      await repo.insert(s);
      await repo.markDndPending('a', nowMs: 1);
      await repo.recordDndRuleId('a', 'rule-1', nowMs: 2);
      expect(await repo.pendingDndObligations(), [
        isA<DndObligation>()
            .having((o) => o.sessionId, 'sessionId', 'a')
            .having((o) => o.ruleId, 'ruleId', 'rule-1'),
      ]);
      await repo.update(
        TimerEngine.cancel(
          s,
          const ClockSample(monotonicMs: 2000, wallMs: 1767225601000),
        ),
        expectedRevision: s.revision,
      );
      expect(await repo.clear('a'), ClearOutcome.cleanupPending);
      await repo.clearDndObligation('a', nowMs: 3);
      expect(await repo.pendingDndObligations(), isEmpty);
      expect(await repo.clear('a'), ClearOutcome.cleared);
      expect(await effects('a'), isNull);
    });
  });
}
