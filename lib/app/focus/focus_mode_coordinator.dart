import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/logging/app_logger.dart';
import '../../core/platform/dnd_port.dart';
import '../../core/platform/keep_awake_port.dart';
import '../../features/pomodoro/application/session_coordinator.dart';
import '../../features/pomodoro/application/session_state.dart';
import '../../features/pomodoro/domain/session_repository.dart';
import '../providers.dart';

/// Session-level DND status shown to the user. Never derived from the
/// global DND mode: only from FocusFlow's own rule (docs/NATIVE_FOCUS_MODE.md).
enum DndStatus {
  /// No session, or DND not requested for it.
  off,

  /// Requested but Notification Policy Access is not granted.
  needsAccess,

  /// Android 8–9: no owned rule state API; the user manages DND.
  manualOnly,

  /// iOS / other platforms.
  unsupported,

  /// Recording intent / creating the owned rule.
  preparing,

  /// Activation requested; the OS does not let us confirm it (API 29–34).
  requested,

  /// Verified active (API 35+).
  active,

  /// The user turned the rule off, disabled or deleted it: not reasserted
  /// for the rest of this session.
  userOverride,

  /// Access was revoked during the session.
  revoked,

  /// Could not be prepared or activated (timer unaffected).
  failed,

  /// Cold recovery: stale effects cleaned, DND comes back next session.
  offAfterRestart,

  /// The owned rule could not be removed or its removal not proven; the
  /// durable obligation is kept and retried.
  cleanupFailed,
}

class FocusModeState {
  const FocusModeState({
    this.capability,
    this.dnd = DndStatus.off,
    this.keepAwakeHeld = false,
    this.cleanupFailure,
  });

  /// Last read capability (null until the first read finishes).
  final DndCapability? capability;
  final DndStatus dnd;

  /// The screen-on flag was applied to an attached Activity.
  final bool keepAwakeHeld;

  /// Why the last cleanup failed (shown with an actionable help).
  final DndFailureKind? cleanupFailure;

  FocusModeState copyWith({
    DndCapability? capability,
    DndStatus? dnd,
    bool? keepAwakeHeld,
    DndFailureKind? Function()? cleanupFailure,
  }) => FocusModeState(
    capability: capability ?? this.capability,
    dnd: dnd ?? this.dnd,
    keepAwakeHeld: keepAwakeHeld ?? this.keepAwakeHeld,
    cleanupFailure: cleanupFailure == null
        ? this.cleanupFailure
        : cleanupFailure(),
  );

  @override
  bool operator ==(Object other) =>
      other is FocusModeState &&
      other.capability == capability &&
      other.dnd == dnd &&
      other.keepAwakeHeld == keepAwakeHeld &&
      other.cleanupFailure == cleanupFailure;

  @override
  int get hashCode =>
      Object.hash(capability, dnd, keepAwakeHeld, cleanupFailure);
}

/// The single owner of native focus side effects (Phase 8): the owned DND
/// rule and the screen-on flag. It reconciles them from the committed
/// session state, the app lifecycle and the platform capability.
///
/// * The timer never waits on it; its failures never touch the timer or
///   the AudioCoordinator.
/// * DND work runs on one serial chain. Cleanup intent is persisted before
///   any native call; the obligation is cleared only after the native side
///   verified removal or absence for the exact session identity.
/// * A user override (snooze / disable / delete / access revoked) is never
///   reasserted during the session. Cold-recovered sessions get no new DND.
class FocusModeCoordinator extends Notifier<FocusModeState> {
  static const nativeBudget = Duration(seconds: 5);

  late AppLogger _log;
  late DndPort _dnd;
  late KeepAwakePort _awake;
  late DndEffectsRepository _repo;
  late int Function() _now;
  StreamSubscription<DndEvent>? _eventSub;

  _FocusView _view = const _FocusView();
  AppLifecycleState _lifecycle = AppLifecycleState.resumed;

  Future<void> _chain = Future<void>.value();
  Future<void> _awakeChain = Future<void>.value();
  bool? _awakeApplied;

  /// Session whose owned rule this process created (or is creating).
  String? _dndSession;
  String? _ruleId;
  bool _overridden = false;
  final _attempted = <String>{};
  final _recovered = <String>{};

  @override
  FocusModeState build() {
    _log = ref.read(appLoggerProvider);
    _dnd = ref.read(dndPortProvider);
    _awake = ref.read(keepAwakePortProvider);
    _repo = ref.read(dndEffectsRepositoryProvider);
    _now = ref.read(wallClockMsProvider);
    // Native events are subscribed only once DND automation exists (see
    // _refreshCapability): no receiver on unsupported platforms.
    ref.onDispose(() => _eventSub?.cancel());
    ref.listen<_FocusView>(
      sessionCoordinatorProvider.select(_FocusView.of),
      (_, next) => _onView(next),
    );
    scheduleMicrotask(() {
      if (!ref.mounted) return;
      _onView(_FocusView.of(ref.read(sessionCoordinatorProvider)));
      _enqueue(_startupReconcile);
    });
    return const FocusModeState();
  }

  // ------------------------------------------------------------- inputs

  /// One app-wide lifecycle listener forwards every state here.
  void onLifecycle(AppLifecycleState next) {
    final resumed =
        next == AppLifecycleState.resumed &&
        _lifecycle != AppLifecycleState.resumed;
    _lifecycle = next;
    if (resumed) {
      // A recreated Activity has no screen flag: re-apply.
      _awakeApplied = null;
      _enqueue(() async {
        await _refreshCapability();
        await _retryObligations();
      });
    }
    _applyAwake();
  }

  /// User-initiated (Settings): opens the system access screen.
  Future<bool> openAccessSettings() async {
    try {
      return await _dnd.openAccessSettings();
    } catch (e) {
      _log.warning('dnd', 'access settings not opened', e);
      return false;
    }
  }

  /// Settings "Try again" for a failed cleanup (bounded: one attempt).
  Future<void> retryCleanup() => _enqueue(() async {
    await _refreshCapability();
    await _retryObligations();
  });

  Future<DndCapability?> refreshCapability() => _enqueue(_refreshCapability);

  void _onView(_FocusView next) {
    _view = next;
    final id = next.sessionId;
    if (next.kind == SessionViewKind.recovery && id != null) {
      _recovered.add(id);
    }
    if (next.kind == SessionViewKind.active && !next.starting && id != null) {
      if (!next.dndIntent) {
        if (_dndSession == null && state.dnd != DndStatus.cleanupFailed) {
          _set(DndStatus.off);
        }
      } else if (_attempted.add(id)) {
        if (_recovered.contains(id)) {
          _set(DndStatus.offAfterRestart);
        } else {
          _enqueue(() => _dndStart(id));
        }
      }
    }
    final owned = _dndSession;
    if (owned != null && !_live(owned)) {
      _enqueue(() => _cleanup(owned));
    } else if (id == null &&
        _dndSession == null &&
        state.dnd != DndStatus.cleanupFailed &&
        state.dnd != DndStatus.off) {
      _set(DndStatus.off);
    }
    _applyAwake();
  }

  bool _live(String id) =>
      _view.sessionId == id &&
      (_view.kind == SessionViewKind.active ||
          _view.kind == SessionViewKind.recovery);

  bool _wanted(String id) =>
      _view.kind == SessionViewKind.active &&
      _view.sessionId == id &&
      _view.dndIntent;

  // ---------------------------------------------------------------- DND

  Future<T> _enqueue<T>(Future<T> Function() op) {
    final run = _chain.then((_) {
      if (!ref.mounted) throw StateError('focus mode disposed');
      return op();
    });
    _chain = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<DndCapability?> _refreshCapability() async {
    try {
      // A cheap read; no timeout timer (startup must not leave timers).
      final cap = await _dnd.capability();
      if (!ref.mounted) return cap;
      state = state.copyWith(capability: cap);
      if (_eventSub == null && cap.mode == DndMode.automaticRule) {
        _eventSub = _dnd.events.listen(_onEvent, onError: (Object _) {});
      }
      return cap;
    } catch (e) {
      _log.warning('dnd', 'capability not read', e);
      return null;
    }
  }

  Future<void> _dndStart(String id) async {
    if (!_wanted(id)) return;
    final cap = await _refreshCapability();
    if (!ref.mounted || !_wanted(id)) return;
    if (cap == null) return _set(DndStatus.failed);
    switch (cap.mode) {
      case DndMode.manualOnly:
        return _set(DndStatus.manualOnly);
      case DndMode.unsupported:
        return _set(DndStatus.unsupported);
      case DndMode.automaticRule:
        break;
    }
    if (!cap.accessGranted) return _set(DndStatus.needsAccess);
    _set(DndStatus.preparing);

    // 1. Durable intent before any native effect.
    bool marked;
    try {
      marked = await _repo.markDndPending(id, nowMs: _now());
    } catch (e) {
      _log.warning('dnd', 'intent not saved; DND skipped', e);
      return _set(DndStatus.failed);
    }
    if (!marked) return; // session no longer live: nothing was created
    _dndSession = id;
    _ruleId = null;
    _overridden = false;

    // 2. Inactive owned rule, id persisted before activation.
    final String ruleId;
    try {
      ruleId = await _dnd.ensureRule(id).timeout(nativeBudget);
    } catch (e) {
      _log.warning('dnd', 'rule not created', e);
      _set(DndStatus.failed);
      await _cleanup(id, keepStatus: true);
      return;
    }
    var recorded = false;
    try {
      recorded = await _repo.recordDndRuleId(id, ruleId, nowMs: _now());
    } catch (e) {
      _log.warning('dnd', 'rule id not saved', e);
    }
    if (!recorded) {
      _set(DndStatus.failed);
      await _cleanup(id, keepStatus: true);
      return;
    }
    _ruleId = ruleId;

    // 3. Re-check before activation; compensate if the session moved on.
    if (!_wanted(id) || _overridden || _dndSession != id) {
      await _cleanup(id);
      return;
    }
    DndRuleStatus observed;
    try {
      observed = await _dnd.activate(id, ruleId).timeout(nativeBudget);
    } on DndException catch (e) {
      _log.warning('dnd', 'activation refused', e);
      observed = DndRuleStatus.unknown;
      if (e.kind == DndFailureKind.accessDenied) _overridden = true;
    } catch (e) {
      _log.warning('dnd', 'activation outcome unknown', e);
      observed = DndRuleStatus.unknown;
    }
    if (!ref.mounted) return;
    if (!_wanted(id) || _dndSession != id) {
      // Late success after Stop: compensate this session's rule only.
      await _cleanup(id);
      return;
    }
    _applyObserved(observed);
  }

  void _applyObserved(DndRuleStatus s) {
    if (_overridden) {
      return _set(
        state.dnd == DndStatus.revoked
            ? DndStatus.revoked
            : DndStatus.userOverride,
      );
    }
    switch (s) {
      case DndRuleStatus.active:
        _set(DndStatus.active);
      case DndRuleStatus.requested:
        _set(DndStatus.requested);
      case DndRuleStatus.disabled ||
          DndRuleStatus.snoozed ||
          DndRuleStatus.removed:
        _overridden = true;
        _set(DndStatus.userOverride);
      case DndRuleStatus.inactive || DndRuleStatus.unknown:
        // Not confirmed; never claim active, never reassert.
        _set(DndStatus.requested);
    }
  }

  /// Identity-scoped cleanup. Returns whether the obligation is resolved.
  Future<bool> _cleanup(String id, {bool keepStatus = false}) async {
    if (_dndSession == id) {
      _dndSession = null;
      _ruleId = null;
    }
    try {
      await _dnd.cleanup(id).timeout(nativeBudget);
    } on DndException catch (e) {
      _log.warning('dnd', 'cleanup not confirmed', e);
      _cleanupFailed(e.kind);
      return false;
    } catch (e) {
      _log.warning('dnd', 'cleanup not confirmed', e);
      _cleanupFailed(DndFailureKind.failed);
      return false;
    }
    try {
      await _repo.clearDndObligation(id, nowMs: _now());
    } catch (e) {
      // Native side is clean; the marker stays and the retry is idempotent.
      _log.warning('dnd', 'cleanup done but marker not cleared', e);
      _cleanupFailed(DndFailureKind.failed);
      return false;
    }
    if (!ref.mounted) return true;
    if (state.cleanupFailure != null) {
      state = state.copyWith(cleanupFailure: () => null);
    }
    if (!keepStatus && _dndSession == null) {
      _set(
        _view.sessionId != null && _view.dndIntent && _live(_view.sessionId!)
            ? state.dnd
            : DndStatus.off,
      );
    }
    try {
      await ref.read(sessionCoordinatorProvider.notifier).retryCleanupClear();
    } catch (e) {
      _log.warning('dnd', 'terminal record not cleared', e);
    }
    return true;
  }

  void _cleanupFailed(DndFailureKind kind) {
    if (!ref.mounted) return;
    state = state.copyWith(
      dnd: DndStatus.cleanupFailed,
      cleanupFailure: () => kind,
    );
  }

  /// Cold start: resolve stale obligations and proven-owned orphans before
  /// anything else. Never activates.
  Future<void> _startupReconcile() async {
    final cap = await _refreshCapability();
    await _retryObligations();
    if (cap == null || !cap.canAutomate) return;
    List<String> orphans;
    try {
      orphans = await _dnd.ownedSessionRules().timeout(nativeBudget);
    } catch (e) {
      _log.warning('dnd', 'owned rule scan failed', e);
      return;
    }
    for (final sid in orphans) {
      if (sid == _dndSession) continue; // created by this process
      await _cleanup(sid);
    }
  }

  Future<void> _retryObligations() async {
    final List<DndObligation> pending;
    try {
      pending = await _repo.pendingDndObligations();
    } catch (e) {
      _log.warning('dnd', 'obligations not read', e);
      return;
    }
    for (final o in pending) {
      if (o.sessionId == _dndSession) continue; // still owned and live
      await _cleanup(o.sessionId);
    }
  }

  void _onEvent(DndEvent e) {
    if (!ref.mounted) return;
    switch (e) {
      case DndAccessChanged(:final granted):
        if (!granted && _dndSession != null) {
          _overridden = true;
          _set(DndStatus.revoked);
        }
        _enqueue(() async {
          await _refreshCapability();
          if (granted) await _retryObligations();
        });
      case DndRuleStatusChanged(:final ruleId, :final status):
        if (ruleId != _ruleId || _dndSession == null) return;
        switch (status) {
          case DndRuleStatus.disabled ||
              DndRuleStatus.snoozed ||
              DndRuleStatus.removed:
            _overridden = true;
            _set(DndStatus.userOverride);
          case DndRuleStatus.active:
            // The user turned it back on themselves.
            _overridden = false;
            _set(DndStatus.active);
          case DndRuleStatus.requested ||
              DndRuleStatus.inactive ||
              DndRuleStatus.unknown:
            break;
        }
    }
  }

  void _set(DndStatus s) {
    if (!ref.mounted || state.dnd == s) return;
    state = state.copyWith(dnd: s);
  }

  // ---------------------------------------------------------- keep awake

  bool get _awakeDesired =>
      _view.kind == SessionViewKind.active &&
      !_view.starting &&
      _view.keepAwakeIntent &&
      _lifecycle == AppLifecycleState.resumed;

  void _applyAwake() {
    final want = _awakeDesired;
    if (_awakeApplied == want) return;
    _awakeApplied = want;
    _awakeChain = _awakeChain.then((_) async {
      bool held;
      try {
        held = await _awake.setScreenOn(want) && want;
      } catch (e) {
        _log.warning('awake', 'screen flag not applied', e);
        held = false;
        if (want) _awakeApplied = null; // retried on the next change/resume
      }
      if (!ref.mounted) return;
      // A newer decision may have superseded this one.
      if (_awakeApplied == want && state.keepAwakeHeld != held) {
        state = state.copyWith(keepAwakeHeld: held);
      }
    });
  }
}

/// The session slice this coordinator reacts to (no per-tick rebuild).
class _FocusView {
  const _FocusView({
    this.kind = SessionViewKind.loading,
    this.sessionId,
    this.starting = false,
    this.dndIntent = false,
    this.keepAwakeIntent = false,
  });

  factory _FocusView.of(SessionState s) => _FocusView(
    kind: s.kind,
    sessionId: s.snapshot?.sessionId,
    starting: s.starting,
    dndIntent: s.snapshot?.config.dndIntent ?? false,
    keepAwakeIntent: s.snapshot?.config.keepAwakeIntent ?? false,
  );

  final SessionViewKind kind;
  final String? sessionId;
  final bool starting;
  final bool dndIntent;
  final bool keepAwakeIntent;

  @override
  bool operator ==(Object other) =>
      other is _FocusView &&
      other.kind == kind &&
      other.sessionId == sessionId &&
      other.starting == starting &&
      other.dndIntent == dndIntent &&
      other.keepAwakeIntent == keepAwakeIntent;

  @override
  int get hashCode =>
      Object.hash(kind, sessionId, starting, dndIntent, keepAwakeIntent);
}

final focusModeProvider =
    NotifierProvider<FocusModeCoordinator, FocusModeState>(
      FocusModeCoordinator.new,
    );
