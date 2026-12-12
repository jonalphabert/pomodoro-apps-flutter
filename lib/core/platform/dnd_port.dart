import 'dart:async';

import 'package:flutter/services.dart';

/// Android Do Not Disturb through one app-owned, session-scoped
/// `AutomaticZenRule` (Phase 8, docs/NATIVE_FOCUS_MODE.md). The native side
/// proves ownership itself: a rule is touched only if `getAutomaticZenRules`
/// returns it for this package **and** its condition id is
/// `condition://<package>/focusflow_session/<sessionId>` **and** its
/// configuration activity is this app's activity. Dart never passes a bare
/// rule id that the native side does not re-verify.
///
/// Never uses `setInterruptionFilter` / `setNotificationPolicy` (global
/// state, implicit rules on API 35+), never cancels other apps'
/// notifications.
enum DndMode {
  /// API 29+: explicit owned automatic rule.
  automaticRule,

  /// API 26–28 (no `setAutomaticZenRuleState`): user manages DND manually.
  manualOnly,

  /// iOS, desktop, web: no app-controlled DND.
  unsupported,
}

class DndCapability {
  const DndCapability({
    required this.mode,
    this.accessGranted = false,
    this.sdk,
    this.statusObservable = false,
  });

  static const unsupported = DndCapability(mode: DndMode.unsupported);

  final DndMode mode;

  /// `NotificationManager.isNotificationPolicyAccessGranted`, read now.
  final bool accessGranted;
  final int? sdk;

  /// API 35+: `getAutomaticZenRuleState` reports whether the rule is
  /// actually active. Below that, activation is "requested", never "active".
  final bool statusObservable;

  bool get canAutomate => mode == DndMode.automaticRule && accessGranted;

  @override
  bool operator ==(Object other) =>
      other is DndCapability &&
      other.mode == mode &&
      other.accessGranted == accessGranted &&
      other.sdk == sdk &&
      other.statusObservable == statusObservable;

  @override
  int get hashCode => Object.hash(mode, accessGranted, sdk, statusObservable);
}

/// Observed state of the session's owned rule.
enum DndRuleStatus {
  /// Verified active (API 35+ state query or ACTIVATED status).
  active,

  /// State change requested; the OS does not let us observe the result.
  requested,

  /// Exists and is enabled but not active.
  inactive,

  /// The user disabled the rule.
  disabled,

  /// The user snoozed (deactivated) the active rule (API 35+).
  snoozed,

  /// The rule no longer exists.
  removed,

  unknown,
}

enum DndFailureKind {
  /// Notification Policy Access is not (or no longer) granted.
  accessDenied,
  unsupported,

  /// Ownership could not be proven: the native side refused to act.
  notOwned,

  /// Rejected input (session id format).
  invalidInput,
  failed,
}

class DndException implements Exception {
  const DndException(this.kind, [this.detail]);
  final DndFailureKind kind;

  /// Sanitised (exception class name only, no policy contents).
  final String? detail;

  @override
  String toString() =>
      'DndException(${kind.name}${detail == null ? '' : ', $detail'})';
}

/// How cleanup ended for one session identity.
enum DndCleanupResult {
  /// Owned rule set inactive and removed; absence verified.
  removed,

  /// No owned rule for this session exists (already clean).
  absent,
}

sealed class DndEvent {
  const DndEvent();
}

/// `ACTION_NOTIFICATION_POLICY_ACCESS_GRANTED_CHANGED` (runtime receiver).
class DndAccessChanged extends DndEvent {
  const DndAccessChanged(this.granted);
  final bool granted;
}

/// `ACTION_AUTOMATIC_ZEN_RULE_STATUS_CHANGED` for an owned rule.
class DndRuleStatusChanged extends DndEvent {
  const DndRuleStatusChanged(this.ruleId, this.status);
  final String ruleId;
  final DndRuleStatus status;
}

abstract interface class DndPort {
  Future<DndCapability> capability();

  /// User-initiated only: opens the system Notification Policy Access
  /// screen. Returns false when no activity can handle it. The result of
  /// the visit is read by [capability] afterwards, never assumed.
  Future<bool> openAccessSettings();

  /// Returns the id of this session's owned rule, creating it **inactive**
  /// if it does not exist yet (idempotent: covers the crash gap between
  /// creation and persisting the id).
  Future<String> ensureRule(String sessionId);

  /// Requests the owned rule active (non-user source, so a user snooze is
  /// respected) and returns what can be observed afterwards.
  Future<DndRuleStatus> activate(String sessionId, String ruleId);

  Future<DndRuleStatus> status(String sessionId, String ruleId);

  /// Sets every owned rule of [sessionId] inactive, removes it and verifies
  /// absence. Throws [DndException] when that cannot be done or proven.
  Future<DndCleanupResult> cleanup(String sessionId);

  /// Session ids of owned rules in the FocusFlow namespace (orphan scan).
  Future<List<String>> ownedSessionRules();

  Stream<DndEvent> get events;
}

/// iOS / desktop / web, and widget tests by default.
class UnsupportedDndPort implements DndPort {
  const UnsupportedDndPort();

  static Never _no() => throw const DndException(DndFailureKind.unsupported);

  @override
  Future<DndCapability> capability() async => DndCapability.unsupported;
  @override
  Future<bool> openAccessSettings() async => false;
  @override
  Future<String> ensureRule(String sessionId) async => _no();
  @override
  Future<DndRuleStatus> activate(String sessionId, String ruleId) async =>
      _no();
  @override
  Future<DndRuleStatus> status(String sessionId, String ruleId) async =>
      DndRuleStatus.unknown;
  @override
  Future<DndCleanupResult> cleanup(String sessionId) async =>
      DndCleanupResult.absent;
  @override
  Future<List<String>> ownedSessionRules() async => const [];
  @override
  Stream<DndEvent> get events => const Stream.empty();
}

/// MethodChannel `focusflow/dnd` + EventChannel `focusflow/dnd_events`
/// (`DndChannel.kt`). Native errors arrive as `PlatformException` codes equal
/// to [DndFailureKind] names.
class PlatformDndPort implements DndPort {
  PlatformDndPort({
    MethodChannel channel = const MethodChannel('focusflow/dnd'),
    EventChannel eventChannel = const EventChannel('focusflow/dnd_events'),
  }) : _ch = channel,
       _events = eventChannel;

  final MethodChannel _ch;
  final EventChannel _events;
  Stream<DndEvent>? _stream;

  Future<T> _call<T>(String method, [Map<String, Object?>? args]) async {
    try {
      final r = await _ch.invokeMethod<T>(method, args);
      if (r == null) throw const DndException(DndFailureKind.failed, 'null');
      return r;
    } on PlatformException catch (e) {
      final kind = DndFailureKind.values.firstWhere(
        (k) => k.name == e.code,
        orElse: () => DndFailureKind.failed,
      );
      throw DndException(kind, e.message);
    } on MissingPluginException {
      throw const DndException(DndFailureKind.unsupported);
    }
  }

  static DndRuleStatus _status(Object? raw) => DndRuleStatus.values.firstWhere(
    (s) => s.name == raw,
    orElse: () => DndRuleStatus.unknown,
  );

  @override
  Future<DndCapability> capability() async {
    final m = await _call<Map<Object?, Object?>>('capability');
    final mode = switch (m['mode']) {
      'automaticRule' => DndMode.automaticRule,
      'manualOnly' => DndMode.manualOnly,
      _ => DndMode.unsupported,
    };
    return DndCapability(
      mode: mode,
      accessGranted: m['accessGranted'] == true,
      sdk: m['sdk'] is int ? m['sdk'] as int : null,
      statusObservable: m['statusObservable'] == true,
    );
  }

  @override
  Future<bool> openAccessSettings() => _call<bool>('openAccessSettings');

  @override
  Future<String> ensureRule(String sessionId) =>
      _call<String>('ensureRule', {'sessionId': sessionId});

  @override
  Future<DndRuleStatus> activate(String sessionId, String ruleId) async =>
      _status(
        await _call<String>('activate', {
          'sessionId': sessionId,
          'ruleId': ruleId,
        }),
      );

  @override
  Future<DndRuleStatus> status(String sessionId, String ruleId) async =>
      _status(
        await _call<String>('status', {
          'sessionId': sessionId,
          'ruleId': ruleId,
        }),
      );

  @override
  Future<DndCleanupResult> cleanup(String sessionId) async {
    final r = await _call<String>('cleanup', {'sessionId': sessionId});
    return r == 'removed' ? DndCleanupResult.removed : DndCleanupResult.absent;
  }

  @override
  Future<List<String>> ownedSessionRules() async =>
      (await _call<List<Object?>>('ownedSessionRules'))
          .whereType<String>()
          .toList();

  @override
  Stream<DndEvent> get events => _stream ??= _events
      .receiveBroadcastStream()
      .map<DndEvent?>((raw) {
        if (raw is! Map) return null;
        return switch (raw['type']) {
          'access' => DndAccessChanged(raw['granted'] == true),
          'rule' when raw['ruleId'] is String => DndRuleStatusChanged(
            raw['ruleId'] as String,
            _status(raw['status']),
          ),
          _ => null,
        };
      })
      .where((e) => e != null)
      .cast<DndEvent>()
      .handleError((Object _) {})
      .asBroadcastStream();
}
