// Feasibility POC — evidence log. Mirrors to logcat with tag-like prefix
// "FFPOC" so `adb logcat | grep FFPOC` captures runs. Never logs file names,
// URIs or metadata (Security.md); only counts, ids and timings.
import 'package:flutter/foundation.dart';

class PocLog extends ChangeNotifier {
  PocLog._();
  static final instance = PocLog._();

  final List<String> _lines = [];
  List<String> get lines => List.unmodifiable(_lines);

  void add(String area, String message) {
    final ts = DateTime.now().toUtc().toIso8601String().substring(11, 23);
    final line = '$ts [$area] $message';
    _lines.add(line);
    if (_lines.length > 400) _lines.removeAt(0);
    debugPrint('FFPOC $line');
    notifyListeners();
  }

  String dump() => _lines.join('\n');
}

void plog(String area, String message) => PocLog.instance.add(area, message);
