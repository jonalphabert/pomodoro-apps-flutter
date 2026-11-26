/// User-facing strings and formatting for the Pomodoro screens. English
/// MVP copy kept in one place (no localisation framework yet; Phase 3 D8).
library;

import '../domain/session_config.dart';
import '../domain/session_snapshot.dart';
import 'widgets/phase_visual.dart';

/// "45 min", "2 h", "2 h 5 min".
String formatMinutes(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

/// Elapsed time for the summary: "1 h 2 min", "25 min 30 s", "45 s".
String formatElapsed(int ms) {
  final total = ms ~/ 1000;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  if (h > 0) return m == 0 ? '$h h' : '$h h $m min';
  if (m > 0) return s == 0 ? '$m min' : '$m min $s s';
  return '$s s';
}

PhaseVisual phaseVisualOf(PhaseInfo p) => p.kind == PhaseKind.focus
    ? PhaseVisual.focus
    : p.isFinal
    ? PhaseVisual.finalBreak
    : PhaseVisual.shortBreak;

/// Design_System §4: "Break in 5s", "Focus in 5s", "Complete in 5s".
String warningLabel(PhaseInfo p, int seconds) {
  final what = p.isFinal
      ? 'Complete'
      : p.kind == PhaseKind.focus
      ? 'Break'
      : 'Focus';
  return '$what in ${seconds}s';
}

String cycleLabel(PhaseInfo p) => 'Cycle ${p.cycleNumber} of ${p.cycles}';

String nextLabel(SessionConfig c, PhaseInfo p) {
  if (p.isFinal) return 'Next: session complete';
  return p.kind == PhaseKind.focus
      ? 'Next: Break · ${formatMinutes(c.breakSeconds ~/ 60)}'
      : 'Next: Focus · ${formatMinutes(c.focusSeconds ~/ 60)}';
}

/// Live-region text: announced when it changes (phase, pause), never per
/// second.
String phaseAnnouncement(PhaseInfo p, {required bool paused}) {
  final name = phaseVisualOf(p).label;
  return paused ? '$name paused, ${cycleLabel(p)}' : '$name, ${cycleLabel(p)}';
}
