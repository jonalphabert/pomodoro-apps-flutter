// Feasibility POC tests for the deadline timer (maps to Testing.md T04, T05,
// T07 (timing part), T09, T10, T12 (monotonic part), T03 (idempotent start)).
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow_poc/engine/deadline_timer.dart';

Duration s(num seconds) => Duration(milliseconds: (seconds * 1000).round());

void main() {
  final plan2x = buildPlan(
    focus: s(25 * 60),
    breakDuration: s(5 * 60),
    cycles: 2,
  );

  test('plan includes final break; 2 x 25/5 totals 60 min', () {
    expect(plan2x.length, 4);
    final total = plan2x.fold(Duration.zero, (a, p) => a + p.duration);
    expect(total, const Duration(minutes: 60));
    expect(plan2x.last.kind, PhaseKind.breakPhase);
  });

  test('T03 start is idempotent', () {
    final t = DeadlineTimer(plan2x);
    expect(t.start(s(0)), isTrue);
    expect(t.start(s(0.01)), isFalse);
    expect(t.sample(s(1)).phaseIndex, 0);
  });

  test('T04 F1 B1 F2 B2 then completed, never negative', () {
    final t = DeadlineTimer(plan2x)..start(s(100));
    final seen = <int>[];
    for (var ms = 100000; ms <= 100000 + 61 * 60 * 1000; ms += 250) {
      final smp = t.sample(Duration(milliseconds: ms));
      expect(smp.remainingSeconds, greaterThanOrEqualTo(0));
      if (seen.isEmpty || seen.last != smp.phaseIndex) seen.add(smp.phaseIndex);
    }
    expect(seen, [0, 1, 2, 3]);
    expect(t.status, TimerStatus.completed);
  });

  test('T07 exactly one cue for each of 5..1 per phase, cue at 24:55', () {
    final t = DeadlineTimer(plan2x)..start(Duration.zero);
    final cues = <CueToken>[];
    final cueTimes = <Duration>[];
    for (var ms = 0; ms <= 60 * 60 * 1000; ms += 100) {
      final now = Duration(milliseconds: ms);
      final c = t.sample(now).cue;
      if (c != null) {
        cues.add(c);
        cueTimes.add(now);
      }
    }
    expect(cues.length, 20); // 4 phases x 5
    for (var p = 0; p < 4; p++) {
      expect(
        cues.where((c) => c.phaseIndex == p).map((c) => c.secondsRemaining),
        [5, 4, 3, 2, 1],
      );
    }
    // PRD §5: first cue at 24:55 relative to session start.
    expect(cueTimes.first, const Duration(minutes: 24, seconds: 55));
    expect(cueTimes[5], const Duration(minutes: 29, seconds: 55));
    expect(cueTimes[10], const Duration(minutes: 54, seconds: 55));
    expect(cueTimes[15], const Duration(minutes: 59, seconds: 55));
  });

  test('T10 scheduler jump 6s -> 2s emits only the 2s cue', () {
    final t = DeadlineTimer(plan2x)..start(Duration.zero);
    expect(t.sample(s(25 * 60 - 6)).cue, isNull);
    final smp = t.sample(s(25 * 60 - 1.5));
    expect(smp.cue, const CueToken(0, 2));
    expect(t.sample(s(25 * 60 - 1.4)).cue, isNull);
    expect(t.sample(s(25 * 60 - 0.5)).cue, const CueToken(0, 1));
  });

  test(
    'T10 late callback across several phases: bounded, no historical cue',
    () {
      final t = DeadlineTimer(plan2x)..start(Duration.zero);
      // Jump from 10 min into focus 1 to 10 min into focus 2 (skips B1).
      t.sample(s(10 * 60));
      final smp = t.sample(s(40 * 60));
      expect(smp.phaseIndex, 2);
      expect(smp.phaseChanged, isTrue);
      expect(smp.cue, isNull);
      expect(smp.remainingSeconds, 15 * 60); // deadline chained from original
      // Far beyond the end: completes, no cue.
      final end = t.sample(s(10 * 3600));
      expect(end.status, TimerStatus.completed);
      expect(end.cue, isNull);
      expect(end.remainingSeconds, 0);
    },
  );

  test(
    'T05 pause at 12.3s remaining, 10 min later resume: exact remainder',
    () {
      final t = DeadlineTimer(plan2x)..start(Duration.zero);
      final pauseAt = s(25 * 60 - 12.3);
      t.pause(pauseAt);
      final later = pauseAt + const Duration(minutes: 10);
      final paused = t.sample(later);
      expect(paused.status, TimerStatus.paused);
      expect(paused.remainingSeconds, 13);
      // No cues while paused, even "in" the warning window.
      for (var i = 0; i < 100; i++) {
        expect(t.sample(later + s(i)).cue, isNull);
      }
      final resumeAt = later + s(100);
      t.resume(resumeAt);
      // Phase ends exactly 12.3s after resume.
      expect(t.sample(resumeAt + s(12.29)).phaseIndex, 0);
      expect(t.sample(resumeAt + s(12.3)).phaseIndex, 1);
    },
  );

  test('T09 pause at 3s, resume: 3s not replayed, next cue is 2s', () {
    final t = DeadlineTimer(plan2x)..start(Duration.zero);
    final end = s(25 * 60);
    expect(t.sample(end - s(4.9)).cue, const CueToken(0, 5));
    expect(t.sample(end - s(3.9)).cue, const CueToken(0, 4));
    expect(t.sample(end - s(2.9)).cue, const CueToken(0, 3));
    t.pause(end - s(2.5));
    t.resume(end + s(60)); // deadline moves to end + 62.5s
    expect(t.sample(end + s(60.1)).cue, isNull); // still "3s" displayed
    expect(t.sample(end + s(60.6)).cue, const CueToken(0, 2));
    expect(t.sample(end + s(60.7)).cue, isNull); // duplicate tick
  });

  test('T12 timer depends only on injected monotonic instants', () {
    // Two timers fed identical monotonic instants agree regardless of any
    // wall-clock change (the engine never reads DateTime).
    final a = DeadlineTimer(plan2x)..start(s(5));
    final b = DeadlineTimer(plan2x)..start(s(5));
    for (final x in [10, 600, 1499, 1500, 1800, 3000]) {
      expect(a.sample(s(x)).remainingSeconds, b.sample(s(x)).remainingSeconds);
    }
  });
}
