import 'package:flutter/services.dart';

/// Screen-on only (Activity `FLAG_KEEP_SCREEN_ON`), never a CPU wake lock
/// (Phase 8, docs/NATIVE_FOCUS_MODE.md §6). The flag belongs to the current
/// Activity window: destroying the Activity drops it, so the owner re-applies
/// the desired state on every resume.
abstract interface class KeepAwakePort {
  /// Returns whether the request reached an attached Activity window.
  Future<bool> setScreenOn(bool on);
}

class NoopKeepAwakePort implements KeepAwakePort {
  const NoopKeepAwakePort();
  @override
  Future<bool> setScreenOn(bool on) async => false;
}

/// MethodChannel `focusflow/screen` (`ScreenChannel.kt`).
class PlatformKeepAwakePort implements KeepAwakePort {
  const PlatformKeepAwakePort([
    this._ch = const MethodChannel('focusflow/screen'),
  ]);
  final MethodChannel _ch;

  @override
  Future<bool> setScreenOn(bool on) async {
    try {
      return await _ch.invokeMethod<bool>('setKeepScreenOn', {'on': on}) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }
}
