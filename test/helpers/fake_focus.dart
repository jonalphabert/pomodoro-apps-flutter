import 'dart:async';

import 'package:focusflow/core/platform/dnd_port.dart';
import 'package:focusflow/core/platform/keep_awake_port.dart';

/// Scriptable DND adapter (Phase 8). Models the OS as a set of owned rules
/// keyed by session identity, plus unrelated rules it must never touch.
/// Every native call is recorded; any call can fail or be held open.
class FakeDndPort implements DndPort {
  FakeDndPort({
    this.cap = const DndCapability(
      mode: DndMode.automaticRule,
      accessGranted: true,
      sdk: 35,
      statusObservable: true,
    ),
  });

  DndCapability cap;
  final calls = <String>[];

  /// Owned rules: sessionId → ruleId.
  final rules = <String, String>{};

  /// Rules that are not ours (user modes, other apps): never touched.
  final unrelated = <String>{'user-bedtime', 'other-app-rule'};

  /// Session ids whose owned rule is currently active.
  final active = <String>{};
  int _next = 0;

  /// What [activate] reports (after marking active).
  DndRuleStatus activateReports = DndRuleStatus.active;

  /// Per-method failures (consumed once each unless [failAlways]).
  final failures = <String, DndException>{};
  bool failAlways = false;

  /// Per-method gates: the call waits until the completer completes.
  final gates = <String, Completer<void>>{};

  /// When true, [cleanup] reports success but leaves the rule (no proof):
  /// models an OS that ignores removal. The port then throws `failed`.
  bool cleanupLeavesRule = false;

  final _events = StreamController<DndEvent>.broadcast();

  void emit(DndEvent e) => _events.add(e);

  Future<void> _enter(String method) async {
    calls.add(method);
    final name = method.split(":").first;
    final g = gates[method] ?? gates[name];
    if (g != null) await g.future;
    final key = failures.containsKey(method) ? method : name;
    final f = failAlways ? failures[key] : failures.remove(key);
    if (f != null) throw f;
  }

  void _requireAccess() {
    if (cap.mode != DndMode.automaticRule) {
      throw const DndException(DndFailureKind.unsupported);
    }
    if (!cap.accessGranted) {
      throw const DndException(DndFailureKind.accessDenied);
    }
  }

  @override
  Future<DndCapability> capability() async {
    await _enter('capability');
    return cap;
  }

  @override
  Future<bool> openAccessSettings() async {
    await _enter('openAccessSettings');
    return true;
  }

  @override
  Future<String> ensureRule(String sessionId) async {
    await _enter('ensureRule:$sessionId');
    _requireAccess();
    return rules.putIfAbsent(sessionId, () => 'rule-${++_next}');
  }

  @override
  Future<DndRuleStatus> activate(String sessionId, String ruleId) async {
    await _enter('activate:$sessionId');
    _requireAccess();
    if (rules[sessionId] != ruleId) {
      throw const DndException(DndFailureKind.notOwned);
    }
    active.add(sessionId);
    return activateReports;
  }

  @override
  Future<DndRuleStatus> status(String sessionId, String ruleId) async {
    await _enter('status:$sessionId');
    if (rules[sessionId] != ruleId) return DndRuleStatus.removed;
    return active.contains(sessionId)
        ? DndRuleStatus.active
        : DndRuleStatus.inactive;
  }

  @override
  Future<DndCleanupResult> cleanup(String sessionId) async {
    await _enter('cleanup:$sessionId');
    if (cap.mode != DndMode.automaticRule) return DndCleanupResult.absent;
    _requireAccess();
    if (!rules.containsKey(sessionId)) return DndCleanupResult.absent;
    if (cleanupLeavesRule) throw const DndException(DndFailureKind.failed);
    active.remove(sessionId);
    rules.remove(sessionId);
    return DndCleanupResult.removed;
  }

  @override
  Future<List<String>> ownedSessionRules() async {
    await _enter('ownedSessionRules');
    _requireAccess();
    return rules.keys.toList();
  }

  @override
  Stream<DndEvent> get events => _events.stream;

  int count(String prefix) => calls.where((c) => c.startsWith(prefix)).length;
}

/// Records screen-on requests; [attached] models whether an Activity exists.
class FakeKeepAwake implements KeepAwakePort {
  bool attached = true;
  bool on = false;
  bool failNext = false;
  final calls = <bool>[];

  @override
  Future<bool> setScreenOn(bool value) async {
    calls.add(value);
    if (failNext) {
      failNext = false;
      throw StateError('window gone');
    }
    if (!attached) return false;
    on = value;
    return true;
  }
}
