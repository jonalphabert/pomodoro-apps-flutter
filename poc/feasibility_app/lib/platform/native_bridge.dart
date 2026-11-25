// Feasibility POC — thin MethodChannel wrappers for the Kotlin adapters in
// android/app/src/main/kotlin/.../MainActivity.kt. Channel names are POC-only.
import 'package:flutter/services.dart';

class NativeClock {
  static const _ch = MethodChannel('focusflow.poc/clock');

  /// Android SystemClock.elapsedRealtime() (monotonic, includes deep sleep).
  static Future<int> elapsedRealtimeMs() async =>
      (await _ch.invokeMethod<int>('elapsedRealtime'))!;

  /// Android SystemClock.uptimeMillis() (monotonic, excludes deep sleep).
  static Future<int> uptimeMs() async =>
      (await _ch.invokeMethod<int>('uptimeMillis'))!;

  /// Per-boot identifier (Settings.Global.BOOT_COUNT) for recovery anchoring.
  static Future<int?> bootCount() => _ch.invokeMethod<int>('bootCount');
}

class MediaTrack {
  MediaTrack(this.map);
  final Map<Object?, Object?> map;
  String get uri => map['uri'] as String;
  String get title => (map['title'] as String?) ?? '(untitled)';
  String get artist => (map['artist'] as String?) ?? 'Unknown artist';
  int get durationMs => (map['durationMs'] as int?) ?? 0;
  String get sourceKey => map['sourceKey'] as String;
}

class NativeMedia {
  static const _ch = MethodChannel('focusflow.poc/media');

  /// 'granted' | 'denied' | 'permanently_denied_or_unknown'
  static Future<String> permissionStatus() async =>
      (await _ch.invokeMethod<String>('permissionStatus'))!;

  static Future<String> requestPermission() async =>
      (await _ch.invokeMethod<String>('requestPermission'))!;

  static Future<void> openAppSettings() => _ch.invokeMethod('openAppSettings');

  /// Returns {tracks: [...], elapsedMs: int, volumes: [..]}.
  static Future<Map<Object?, Object?>> scan() async =>
      (await _ch.invokeMethod<Map<Object?, Object?>>('scan'))!;
}

class NativeDnd {
  static const _ch = MethodChannel('focusflow.poc/dnd');

  static Future<Map<Object?, Object?>> capability() async =>
      (await _ch.invokeMethod<Map<Object?, Object?>>('capability'))!;
  static Future<void> openAccessSettings() =>
      _ch.invokeMethod('openAccessSettings');
  static Future<Map<Object?, Object?>> activate() async =>
      (await _ch.invokeMethod<Map<Object?, Object?>>('activate'))!;
  static Future<Map<Object?, Object?>> deactivate() async =>
      (await _ch.invokeMethod<Map<Object?, Object?>>('deactivate'))!;
  static Future<Map<Object?, Object?>> reconcile() async =>
      (await _ch.invokeMethod<Map<Object?, Object?>>('reconcile'))!;
  static Future<Map<Object?, Object?>> removeOwnedRules() async =>
      (await _ch.invokeMethod<Map<Object?, Object?>>('removeOwnedRules'))!;
}
