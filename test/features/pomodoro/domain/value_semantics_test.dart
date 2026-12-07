import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/clock/clock.dart';
import 'package:focusflow/features/pomodoro/domain/pomodoro_config.dart';
import 'package:focusflow/features/pomodoro/domain/session_config.dart';
import 'package:focusflow/features/pomodoro/domain/session_snapshot.dart';
import 'package:focusflow/features/pomodoro/domain/timer_engine.dart';

void main() {
  const config = SessionConfig(
    preset: SessionPreset.classic,
    focusSeconds: 1500,
    breakSeconds: 300,
    cycles: 4,
  );
  SessionSnapshot snap() => TimerEngine.start(
    sessionId: 's',
    config: config,
    now: const ClockSample(monotonicMs: 1, wallMs: 2),
    bootToken: 'b',
  );

  test('snapshots compare by value (used for selector equality)', () {
    expect(snap(), snap());
    expect(snap().hashCode, snap().hashCode);
    expect(snap(), isNot(snap().copyWith(lastCueSecond: () => 5)));
    expect(snap(), isNot(snap().copyWith(revision: 1)));
    expect(snap().toString(), contains('running'));
    expect(snap().isLive, isTrue);
    expect(snap().isTerminal, isFalse);
  });

  test('configs and tokens compare by value', () {
    final a = PomodoroConfig.validate(
      preset: SessionPreset.custom,
      focusMinutes: 30,
      breakMinutes: 5,
      cycles: 2,
    ).config!;
    final b = PomodoroConfig.validate(
      preset: SessionPreset.custom,
      focusMinutes: 30,
      breakMinutes: 5,
      cycles: 2,
    ).config!;
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a.cycleMinutes, 35);
    expect(
      config.hashCode,
      SessionConfig.decode(
        config.encode(),
        columnVersion: SessionConfig.currentVersion,
      ).hashCode,
    );
    expect(const CueToken('s', 0, 5), const CueToken('s', 0, 5));
    expect(
      const CueToken('s', 0, 5).hashCode,
      const CueToken('s', 0, 5).hashCode,
    );
    expect(const CueToken('s', 0, 5), isNot(const CueToken('s', 1, 5)));
    expect(const CueToken('s', 0, 5).toString(), contains('5s'));
  });

  test('paused snapshot remaining and next-change helpers', () {
    final p = TimerEngine.pause(
      snap(),
      const ClockSample(monotonicMs: 1001, wallMs: 3),
    );
    expect(TimerEngine.remainingMs(p, 999999), 1499000);
    expect(TimerEngine.msUntilNextDisplayChange(p, 999999), 0);
    final c = TimerEngine.cancel(
      p,
      const ClockSample(monotonicMs: 2000, wallMs: 4),
    );
    expect(TimerEngine.remainingMs(c, 0), 0);
    expect(c.isTerminal, isTrue);
    expect(c.phase!.ordinal, 0);
  });
}
