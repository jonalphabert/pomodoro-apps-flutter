import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

enum LogLevel { debug, info, warning, error }

/// Offline, in-process structured logger. No files, no network, no
/// telemetry. Release builds drop debug/info lines; every message passes
/// through [redact] so URIs and filesystem paths never reach logcat.
class AppLogger {
  const AppLogger({
    this.minLevel = kReleaseMode ? LogLevel.warning : LogLevel.debug,
    this.sink,
  });

  final LogLevel minLevel;

  /// Test seam; defaults to `dart:developer` log.
  final void Function(LogLevel level, String tag, String message)? sink;

  void debug(String tag, String message) => _log(LogLevel.debug, tag, message);
  void info(String tag, String message) => _log(LogLevel.info, tag, message);
  void warning(String tag, String message, [Object? error]) =>
      _log(LogLevel.warning, tag, message, error);
  void error(String tag, String message, [Object? error, StackTrace? stack]) =>
      _log(LogLevel.error, tag, message, error, stack);

  void _log(
    LogLevel level,
    String tag,
    String message, [
    Object? error,
    StackTrace? stack,
  ]) {
    if (level.index < minLevel.index) return;
    final errText = error == null ? '' : ' | ${redact(error.toString())}';
    final line = '${redact(message)}$errText';
    final s = sink;
    if (s != null) {
      s(level, tag, line);
      return;
    }
    developer.log(
      line,
      name: 'focusflow.$tag',
      level: switch (level) {
        LogLevel.debug => 500,
        LogLevel.info => 800,
        LogLevel.warning => 900,
        LogLevel.error => 1000,
      },
      // Stack traces stay out of release logs.
      stackTrace: kReleaseMode ? null : stack,
    );
  }

  // Paths/URIs may contain spaces (song titles), so redact up to the end of
  // the line or a field separator: over-redaction beats leaking a filename.
  static final _uri = RegExp(
    r'''\b(content|file)://[^\n|"']*''',
    caseSensitive: false,
  );
  static final _path = RegExp(
    r'''(?:/(?:storage|sdcard|data|mnt|Users|home|var)/|[A-Za-z]:\\)[^\n|"']*''',
  );

  /// Masks media/file locators. Applied to every message and error string.
  static String redact(String input) =>
      input.replaceAll(_uri, '<uri>').replaceAll(_path, '<path>');
}
