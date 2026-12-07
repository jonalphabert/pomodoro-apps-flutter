import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/features/pomodoro/domain/pomodoro_config.dart';
import 'package:focusflow/features/pomodoro/domain/session_config.dart';

PomodoroConfig valid(SessionPreset p, {int? f, int? b, int c = 4}) =>
    PomodoroConfig.validate(
      preset: p,
      focusMinutes: f,
      breakMinutes: b,
      cycles: c,
    ).config!;

void main() {
  group('presets and totals (T01/T02, AC01)', () {
    test('T01 Classic 25/5 x4 = 120 min total, 100 min focus, final break '
        'included', () {
      final c = valid(SessionPreset.classic);
      expect(c.focusMinutes, 25);
      expect(c.breakMinutes, 5);
      expect(c.totalMinutes, 120);
      expect(c.totalFocusMinutes, 100);
      expect(c.phaseCount, 8);
    });

    test('T02 Deep Focus 50/10 x2 = 120 min', () {
      final c = valid(SessionPreset.deep, c: 2);
      expect((c.focusMinutes, c.breakMinutes), (50, 10));
      expect(c.totalMinutes, 120);
      expect(c.totalFocusMinutes, 100);
    });

    test('preset ignores custom inputs; custom uses them', () {
      expect(valid(SessionPreset.classic, f: 99, b: 9).focusMinutes, 25);
      final custom = valid(SessionPreset.custom, f: 40, b: 8, c: 3);
      expect((custom.focusMinutes, custom.breakMinutes), (40, 8));
      expect(custom.totalMinutes, 144);
    });

    test('max 20 cycles = 40 phases', () {
      expect(valid(SessionPreset.classic, c: 20).phaseCount, 40);
    });
  });

  group('custom bounds (T02)', () {
    Map<SetupField, String> errors({int? f, int? b, int? c}) =>
        PomodoroConfig.validate(
          preset: SessionPreset.custom,
          focusMinutes: f,
          breakMinutes: b,
          cycles: c,
        ).errors;

    test('accepts min and max', () {
      expect(errors(f: 1, b: 1, c: 1), isEmpty);
      expect(errors(f: 180, b: 60, c: 20), isEmpty);
    });

    test('rejects out of range with a field-specific message', () {
      expect(errors(f: 0, b: 5, c: 4).keys, [SetupField.focus]);
      expect(errors(f: 181, b: 5, c: 4)[SetupField.focus], 'Use 1–180 minutes');
      expect(errors(f: 25, b: 0, c: 4).keys, [SetupField.breakDuration]);
      expect(
        errors(f: 25, b: 61, c: 4)[SetupField.breakDuration],
        'Use 1–60 minutes',
      );
      expect(errors(f: 25, b: 5, c: 0).keys, [SetupField.cycles]);
      expect(errors(f: 25, b: 5, c: 21)[SetupField.cycles], 'Use 1–20 cycles');
    });

    test(
      'rejects missing values (blank / non-whole input) for every field',
      () {
        final e = errors();
        expect(e.keys, containsAll(SetupField.values));
        expect(e[SetupField.focus], 'Enter a whole number');
        expect(
          PomodoroConfig.validate(
            preset: SessionPreset.custom,
            focusMinutes: 25,
            breakMinutes: 5,
            cycles: 4,
          ).config,
          isNotNull,
        );
      },
    );

    test('presets still validate the repeat count', () {
      expect(
        PomodoroConfig.validate(
          preset: SessionPreset.classic,
          focusMinutes: null,
          breakMinutes: null,
          cycles: null,
        ).errors.keys,
        [SetupField.cycles],
      );
    });
  });

  group('parseWholeNumber', () {
    test('accepts plain digits', () {
      expect(parseWholeNumber('25'), 25);
      expect(parseWholeNumber(' 7 '), 7);
      expect(parseWholeNumber('0'), 0);
    });

    test('rejects blank, fractional, negative, signed and non-numeric', () {
      for (final raw in [
        '',
        '  ',
        '1.5',
        '2,5',
        '-3',
        '+3',
        '1e2',
        'abc',
        '12a',
        '٣',
        '1234567',
      ]) {
        expect(parseWholeNumber(raw), isNull, reason: raw);
      }
    });
  });

  group('SessionConfig snapshot JSON', () {
    const config = SessionConfig(
      preset: SessionPreset.custom,
      focusSeconds: 2400,
      breakSeconds: 480,
      cycles: 3,
      cueEnabled: false,
      dndIntent: true,
    );

    test('round trips and is versioned (v2)', () {
      final json = config.encode();
      expect(json, contains('"v":2'));
      expect(json, contains('"playlistId":null'));
      expect(json, contains('"trackIds":[]'));
      expect(json, contains('"cueGain":1'));
      expect(json, contains('"shuffleSeed":null'));
      expect(SessionConfig.decode(json, columnVersion: 2), config);
      expect(config.totalMs, 3 * (2400 + 480) * 1000);
      expect(config.phaseDurationMs(0), 2400000);
      expect(config.phaseDurationMs(5), 480000);
      const tuned = SessionConfig(
        preset: SessionPreset.classic,
        focusSeconds: 1500,
        breakSeconds: 300,
        cycles: 4,
        trackIds: ['a', 'b'],
        shuffle: true,
        shuffleSeed: 123456,
        cueGain: 0.35,
      );
      final back = SessionConfig.decode(tuned.encode(), columnVersion: 2);
      expect(back, tuned);
      expect(back.cueGain, 0.35);
      expect(back.shuffleSeed, 123456);
    });

    test('v1 rows from Phases 4-6 are still read (cue gain 1, no seed)', () {
      final v1 = config
          .encode()
          .replaceFirst('"v":2', '"v":1')
          .replaceFirst(',"cueGain":1.0', '')
          .replaceFirst(',"cueGain":1', '')
          .replaceFirst(',"shuffleSeed":null', '');
      expect(v1, isNot(contains('cueGain')));
      final decoded = SessionConfig.decode(v1, columnVersion: 1);
      expect(decoded.cueGain, 1);
      expect(decoded.shuffleSeed, isNull);
      expect(decoded.focusSeconds, 2400);
    });

    test('strict decoding rejects bad data instead of guessing', () {
      final cases = <String>[
        'not json',
        '[]',
        config.encode().replaceFirst('"v":2', '"v":1'),
        config.encode().replaceFirst('"cycles":3', '"cycles":"3"'),
        config.encode().replaceFirst('"cycles":3', '"cycles":21'),
        config.encode().replaceFirst(
          '"focusSeconds":2400',
          '"focusSeconds":2401',
        ),
        config.encode().replaceFirst('"preset":"custom"', '"preset":"turbo"'),
        config.encode().replaceFirst(',"shuffle":false', ''),
        config.encode().replaceFirst('"trackIds":[]', '"trackIds":[1]'),
        config.encode().replaceFirst(RegExp(r',"cueGain":[0-9.]+'), ''),
        config.encode().replaceFirst(
          RegExp(r'"cueGain":[0-9.]+'),
          '"cueGain":1.5',
        ),
        config.encode().replaceFirst('"shuffleSeed":null', '"shuffleSeed":"x"'),
      ];
      for (final c in cases) {
        expect(
          () => SessionConfig.decode(c, columnVersion: 2),
          throwsFormatException,
          reason: c,
        );
      }
      expect(
        () => SessionConfig.decode(config.encode(), columnVersion: 1),
        throwsFormatException,
      );
      expect(
        () => SessionConfig.decode(config.encode(), columnVersion: 3),
        throwsFormatException,
      );
    });
  });
}
