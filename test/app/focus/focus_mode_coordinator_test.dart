import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/focus/focus_mode_coordinator.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/core/platform/dnd_port.dart';
import 'package:focusflow/features/pomodoro/application/session_coordinator.dart';
import 'package:focusflow/features/pomodoro/application/session_state.dart';
import 'package:focusflow/features/pomodoro/data/drift_session_repository.dart';
import 'package:focusflow/features/pomodoro/domain/pomodoro_config.dart';
import 'package:focusflow/features/pomodoro/domain/session_config.dart';
import 'package:focusflow/features/pomodoro/domain/session_repository.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/fake_focus.dart';
import '../../helpers/session_harness.dart';
import '../../helpers/test_database.dart';

/// Phase 8 native focus effects (docs/NATIVE_FOCUS_MODE.md): T22/T23 DND
/// ownership and cleanup, T26 keep-awake, T13/T30 recovery without effects,
/// with fake adapters and real in-memory Drift. Device behaviour is not
/// covered here.

/// Wraps the real repository with failure injection for the DND columns.
class _FlakyEffects implements DndEffectsRepository {
  _FlakyEffects(this.inner);
  final DndEffectsRepository inner;
  bool failMark = false;
  bool failRecord = false;
  int failClear = 0;

  @override
  Future<bool> markDndPending(String sessionId, {required int nowMs}) {
    if (failMark) throw StateError('disk full');
    return inner.markDndPending(sessionId, nowMs: nowMs);
  }

  @override
  Future<bool> recordDndRuleId(
    String sessionId,
    String ruleId, {
    required int nowMs,
  }) {
    if (failRecord) throw StateError('disk full');
    return inner.recordDndRuleId(sessionId, ruleId, nowMs: nowMs);
  }

  @override
  Future<void> clearDndObligation(String sessionId, {required int nowMs}) {
    if (failClear > 0) {
      failClear--;
      throw StateError('disk full');
    }
    return inner.clearDndObligation(sessionId, nowMs: nowMs);
  }

  @override
  Future<List<DndObligation>> pendingDndObligations() =>
      inner.pendingDndObligations();
}

class _Rig {
  _Rig(this.db, {FakeDndPort? dnd, List<Override> extra = const []})
    : dnd = dnd ?? FakeDndPort() {
    effects = _FlakyEffects(DriftSessionRepository(db));
    h = SessionHarness(
      db: db,
      settle: () => flushAsync(80),
      extra: [
        dndPortProvider.overrideWithValue(this.dnd),
        keepAwakePortProvider.overrideWithValue(awake),
        dndEffectsRepositoryProvider.overrideWithValue(effects),
        ...extra,
      ],
    );
    _sub = h.container.listen<FocusModeState>(focusModeProvider, (_, _) {});
  }

  final AppDatabase db;
  final FakeDndPort dnd;
  final awake = FakeKeepAwake();
  late final _FlakyEffects effects;
  late final SessionHarness h;
  late final ProviderSubscription<FocusModeState> _sub;

  FocusModeCoordinator get focus =>
      h.container.read(focusModeProvider.notifier);
  FocusModeState get fm => h.container.read(focusModeProvider);
  SessionState get session => h.state;

  Future<void> settle() => flushAsync(120);

  Future<void> boot() async {
    await h.restore();
    await settle();
  }

  Future<StartOutcome> start({bool dnd = true, bool awake = true}) async {
    final r = await h.coordinator.start(
      SessionConfig(
        preset: SessionPreset.custom,
        focusSeconds: 60,
        breakSeconds: 60,
        cycles: 2,
        dndIntent: dnd,
        keepAwakeIntent: awake,
      ),
    );
    await settle();
    return r;
  }

  Future<void> stop() async {
    await h.coordinator.stop();
    await settle();
  }

  Future<List<SessionEffectRow>> effectRows() =>
      db.select(db.sessionEffects).get();

  void kill() {
    _sub.close();
    h.kill();
  }
}

void main() {
  late AppDatabase db;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<_Rig> rig({FakeDndPort? dnd}) async {
    final r = _Rig(db, dnd: dnd);
    await r.boot();
    addTearDown(() {
      try {
        r.kill();
      } catch (_) {}
    });
    return r;
  }

  group('T22 DND opt-in and owned rule', () {
    test('DND off (default intent): no rule, no native mutation', () async {
      final r = await rig();
      await r.start(dnd: false);
      expect(r.dnd.count('ensureRule'), 0);
      expect(r.dnd.count('activate'), 0);
      expect(r.fm.dnd, DndStatus.off);
      expect(await r.effectRows(), isEmpty);
    });

    test(
      'intent persisted before the rule exists; id before activation; one '
      'activation across focus → break → pause; Stop removes only ours',
      () async {
        final r = await rig();
        // Prove ordering: when ensureRule runs, the marker is already durable.
        r.dnd.gates['ensureRule'] = Completer<void>();
        final created = r.start();
        await r.settle();
        final markedAtCreate =
            (await r.effectRows()).single.dndCleanupPending == 1;
        r.dnd.gates.remove('ensureRule')!.complete();
        await created;
        await r.settle();
        expect(markedAtCreate, isTrue);
        final row = (await r.effectRows()).single;
        expect(row.dndRuleId, 'rule-1');
        expect(
          r.dnd.calls.indexWhere((c) => c.startsWith('activate')),
          greaterThan(
            r.dnd.calls.indexWhere((c) => c.startsWith('ensureRule')),
          ),
        );
        expect(r.fm.dnd, DndStatus.active);

        await r.h.scheduler.advance(61000); // → break
        await r.h.coordinator.pause();
        await r.h.coordinator.resume();
        r.focus.onLifecycle(AppLifecycleState.paused);
        r.focus.onLifecycle(AppLifecycleState.resumed);
        await r.settle();
        expect(r.dnd.count('activate'), 1, reason: 'never reasserted');
        expect(r.dnd.rules.length, 1);

        await r.stop();
        expect(r.dnd.rules, isEmpty);
        expect(r.dnd.unrelated, {'user-bedtime', 'other-app-rule'});
        expect(r.fm.dnd, DndStatus.off);
        expect(await r.h.row(), isNull, reason: 'terminal record cleared');
        expect(await r.effectRows(), isEmpty);
        expect(r.session.cleanupBlocked, isFalse);
        expect(await r.start(), StartOutcome.started, reason: 'not blocked');
      },
    );

    test(
      'API 29–34: activation is "requested", never claimed active',
      () async {
        final r = await rig(
          dnd: FakeDndPort(
            cap: const DndCapability(
              mode: DndMode.automaticRule,
              accessGranted: true,
              sdk: 31,
            ),
          )..activateReports = DndRuleStatus.requested,
        );
        await r.start();
        expect(r.fm.dnd, DndStatus.requested);
      },
    );

    test(
      'no access / manual-only / unsupported: timer runs, nothing native',
      () async {
        for (final (cap, status) in [
          (
            const DndCapability(mode: DndMode.automaticRule, sdk: 34),
            DndStatus.needsAccess,
          ),
          (
            const DndCapability(mode: DndMode.manualOnly, sdk: 28),
            DndStatus.manualOnly,
          ),
          (DndCapability.unsupported, DndStatus.unsupported),
        ]) {
          final r = _Rig(memoryDatabase(), dnd: FakeDndPort(cap: cap));
          await r.boot();
          expect(await r.start(), StartOutcome.started);
          expect(r.fm.dnd, status);
          expect(r.dnd.count('ensureRule'), 0);
          expect(r.dnd.count('openAccessSettings'), 0, reason: 'never forced');
          await r.h.scheduler.advance(5000);
          expect(r.h.remainingMs, 55000, reason: 'timer unaffected');
          r.kill();
          await r.db.close();
        }
      },
    );
  });

  group('T22 user override and revocation', () {
    test(
      'user snooze / disable / delete: never reactivated this session',
      () async {
        for (final s in [
          DndRuleStatus.snoozed,
          DndRuleStatus.disabled,
          DndRuleStatus.removed,
        ]) {
          final r = _Rig(memoryDatabase());
          await r.boot();
          await r.start();
          r.dnd.emit(DndRuleStatusChanged('rule-1', s));
          await r.settle();
          expect(r.fm.dnd, DndStatus.userOverride);
          await r.h.scheduler.advance(61000);
          await r.h.coordinator.pause();
          await r.h.coordinator.resume();
          r.focus.onLifecycle(AppLifecycleState.paused);
          r.focus.onLifecycle(AppLifecycleState.resumed);
          await r.settle();
          expect(r.dnd.count('activate'), 1);
          expect(r.fm.dnd, DndStatus.userOverride);
          r.kill();
          await r.db.close();
        }
      },
    );

    test('events for a rule that is not ours are ignored', () async {
      final r = await rig();
      await r.start();
      r.dnd.emit(
        const DndRuleStatusChanged('user-bedtime', DndRuleStatus.disabled),
      );
      await r.settle();
      expect(r.fm.dnd, DndStatus.active);
    });

    test('T23 revoked mid-session: timer continues; cleanup kept pending and '
        'Start blocked until access returns, then resolved', () async {
      final r = await rig();
      await r.start();
      r.dnd.cap = const DndCapability(mode: DndMode.automaticRule, sdk: 35);
      r.dnd.emit(const DndAccessChanged(false));
      await r.settle();
      expect(r.fm.dnd, DndStatus.revoked);
      await r.h.scheduler.advance(10000);
      expect(r.h.remainingMs, 50000);

      await r.stop();
      expect(r.fm.dnd, DndStatus.cleanupFailed);
      expect(r.fm.cleanupFailure, DndFailureKind.accessDenied);
      expect((await r.effectRows()).single.dndCleanupPending, 1);
      expect(await r.h.row(), isNotNull, reason: 'terminal record retained');
      expect(r.session.cleanupBlocked, isTrue);
      expect(await r.start(), StartOutcome.rejected);

      r.dnd.cap = const DndCapability(
        mode: DndMode.automaticRule,
        accessGranted: true,
        sdk: 35,
        statusObservable: true,
      );
      r.dnd.emit(const DndAccessChanged(true));
      await r.settle();
      expect(r.dnd.rules, isEmpty);
      expect(await r.effectRows(), isEmpty);
      expect(await r.h.row(), isNull);
      expect(r.session.cleanupBlocked, isFalse);
      expect(r.fm.dnd, DndStatus.off);
      expect(r.fm.cleanupFailure, isNull);
    });
  });

  group('T23 crash windows and stale effects', () {
    test('intent not saved: no native effect at all, timer runs', () async {
      final r = await rig();
      r.effects.failMark = true;
      await r.start();
      expect(r.dnd.count('ensureRule'), 0);
      expect(r.fm.dnd, DndStatus.failed);
      expect(r.session.kind, SessionViewKind.active);
    });

    test(
      'rule id not saved: no activation, the created rule is compensated',
      () async {
        final r = await rig();
        r.effects.failRecord = true;
        await r.start();
        expect(r.dnd.count('activate'), 0);
        expect(r.dnd.rules, isEmpty);
        expect(r.fm.dnd, DndStatus.failed);
        expect(await r.effectRows(), isEmpty.or(_allClean));
      },
    );

    test('late activation success after Stop is compensated', () async {
      final r = await rig();
      final gate = r.dnd.gates['activate'] = Completer<void>();
      await r.start();
      await r.stop();
      gate.complete();
      await r.settle();
      expect(r.dnd.rules, isEmpty);
      expect(r.dnd.active, isEmpty);
      expect(r.session.cleanupBlocked, isFalse);
    });

    test('a stale cleanup of session A never touches session B', () async {
      final r = await rig();
      await r.start();
      final gate = r.dnd.gates['cleanup'] = Completer<void>();
      await r.stop();
      // A's terminal record is held until its cleanup completes.
      expect(r.session.cleanupBlocked, isTrue);
      gate.complete();
      await r.settle();
      expect(await r.start(), StartOutcome.started);
      expect(r.dnd.rules.keys, [r.session.snapshot!.sessionId]);
      expect(r.dnd.active, {r.session.snapshot!.sessionId});
      expect(r.fm.dnd, DndStatus.active);
    });

    test(
      'cleanup confirmed but marker not cleared: retried idempotently',
      () async {
        final r = await rig();
        await r.start();
        r.effects.failClear = 1;
        await r.stop();
        expect(r.fm.dnd, DndStatus.cleanupFailed);
        expect(r.dnd.rules, isEmpty, reason: 'native side already clean');
        expect((await r.effectRows()).single.dndCleanupPending, 1);
        await r.focus.retryCleanup();
        await r.settle();
        expect(await r.effectRows(), isEmpty);
        expect(r.session.cleanupBlocked, isFalse);
        expect(r.fm.dnd, DndStatus.off);
      },
    );

    test(
      'removal not provable: obligation kept, status cleanupFailed',
      () async {
        final r = await rig();
        await r.start();
        r.dnd.cleanupLeavesRule = true;
        await r.stop();
        expect(r.fm.dnd, DndStatus.cleanupFailed);
        expect(r.fm.cleanupFailure, DndFailureKind.failed);
        expect((await r.effectRows()).single.dndCleanupPending, 1);
      },
    );

    test(
      'natural completion cleans up; acknowledging is not blocked',
      () async {
        final r = await rig();
        await r.start();
        await r.h.scheduler.advance(4 * 60000 + 1000);
        await r.settle();
        expect(r.session.kind, SessionViewKind.completed);
        expect(r.dnd.rules, isEmpty);
        await r.h.coordinator.acknowledgeCompletion();
        await r.settle();
        expect(r.session.cleanupBlocked, isFalse);
        expect(await r.h.row(), isNull);
      },
    );
  });

  group('T13 / T30 cold recovery', () {
    test('process death after activation: startup removes the exact owned '
        'rule before anything else; Resume never re-acquires DND', () async {
      final dnd = FakeDndPort();
      final first = _Rig(db, dnd: dnd);
      await first.boot();
      await first.start();
      expect(dnd.active, hasLength(1));
      first.kill();

      final r = _Rig(db, dnd: dnd);
      await r.boot();
      addTearDown(r.kill);
      expect(r.session.kind, SessionViewKind.recovery);
      expect(dnd.rules, isEmpty, reason: 'stale owned rule removed');
      expect(dnd.count('activate'), 1, reason: 'only the first process');
      expect(
        (await r.effectRows()).where((e) => e.dndCleanupPending == 1),
        isEmpty,
      );
      await r.h.coordinator.resumeRecovered();
      await r.settle();
      expect(r.session.kind, SessionViewKind.active);
      expect(dnd.count('ensureRule'), 1);
      expect(r.fm.dnd, DndStatus.offAfterRestart);
    });

    test('crash between rule creation and persisting its id: the orphan is '
        'found by condition identity and removed', () async {
      final dnd = FakeDndPort();
      final first = _Rig(db, dnd: dnd);
      await first.boot();
      dnd.gates['activate'] = Completer<void>();
      first.effects.failRecord = true; // id never persisted
      dnd.gates['cleanup'] = Completer<void>(); // dies first
      await first.start();
      expect(dnd.rules, hasLength(1));
      first.kill();

      final r = _Rig(db, dnd: FakeDndPort()..rules.addAll(dnd.rules));
      await r.boot();
      addTearDown(r.kill);
      expect(r.dnd.rules, isEmpty);
      expect(r.dnd.unrelated, hasLength(2));
      expect(await r.effectRows(), isEmpty.or(_allClean));
    });

    test('owned orphan without any DB record (e.g. data cleared) is removed; '
        'unrelated rules are untouched', () async {
      final r = _Rig(db, dnd: FakeDndPort()..rules['old-session'] = 'rule-x');
      await r.boot();
      addTearDown(r.kill);
      expect(r.dnd.rules, isEmpty);
      expect(r.dnd.unrelated, hasLength(2));
    });
  });

  group('T26 keep-awake', () {
    test('held only on the visible active session; released on background, '
        'stop and when disabled; re-applied on resume', () async {
      final r = await rig();
      expect(r.awake.on, isFalse);
      await r.start(dnd: false);
      expect(r.awake.on, isTrue);
      expect(r.fm.keepAwakeHeld, isTrue);
      r.focus.onLifecycle(AppLifecycleState.inactive);
      await r.settle();
      expect(r.awake.on, isFalse, reason: 'released conservatively');
      r.focus.onLifecycle(AppLifecycleState.paused);
      r.focus.onLifecycle(AppLifecycleState.resumed);
      await r.settle();
      expect(r.awake.on, isTrue);
      await r.h.coordinator.pause();
      await r.settle();
      expect(r.awake.on, isTrue, reason: 'paused session is still visible');
      await r.stop();
      expect(r.awake.on, isFalse);
      expect(r.fm.keepAwakeHeld, isFalse);
    });

    test('preference off: never requested', () async {
      final r = await rig();
      await r.start(dnd: false, awake: false);
      expect(r.awake.calls.where((c) => c), isEmpty);
    });

    test('no attached Activity or failure: not reported as held, retried on '
        'resume', () async {
      final r = await rig();
      r.awake.failNext = true;
      await r.start(dnd: false);
      expect(r.fm.keepAwakeHeld, isFalse);
      r.focus.onLifecycle(AppLifecycleState.paused);
      r.focus.onLifecycle(AppLifecycleState.resumed);
      await r.settle();
      expect(r.fm.keepAwakeHeld, isTrue);
    });

    test('recovery pending holds nothing', () async {
      final first = _Rig(db);
      await first.boot();
      await first.start(dnd: false);
      first.kill();
      final r = _Rig(db);
      await r.boot();
      addTearDown(r.kill);
      expect(r.session.kind, SessionViewKind.recovery);
      expect(r.awake.on, isFalse);
    });
  });
}

/// Effects rows may remain (e.g. an empty row) only without obligations.
final _allClean = everyElement(
  predicate<SessionEffectRow>(
    (e) => e.dndCleanupPending == 0 && e.dndRuleId == null,
    'no DND obligation',
  ),
);

extension on Matcher {
  Matcher or(Matcher other) => anyOf(this, other);
}
