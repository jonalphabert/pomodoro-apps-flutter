/// Setup rules and validation (PRD §3, AC01). Pure Dart.
library;

enum SessionPreset { classic, deep, custom }

/// Bounds and defaults from PRD §3. Mirrored by the `settings` CHECK
/// constraints (Database_local.md §2).
abstract final class PomodoroRules {
  static const focusMinMinutes = 1;
  static const focusMaxMinutes = 180;
  static const breakMinMinutes = 1;
  static const breakMaxMinutes = 60;
  static const cyclesMin = 1;
  static const cyclesMax = 20;

  static const defaultCycles = 4;
  static const defaultCustomFocusMinutes = 25;
  static const defaultCustomBreakMinutes = 5;

  /// Fixed preset durations (minutes); `null` for custom.
  static ({int focus, int breakMinutes})? presetMinutes(SessionPreset p) =>
      switch (p) {
        SessionPreset.classic => (focus: 25, breakMinutes: 5),
        SessionPreset.deep => (focus: 50, breakMinutes: 10),
        SessionPreset.custom => null,
      };
}

enum SetupField { focus, breakDuration, cycles }

/// Parses a raw numeric field. Accepts only plain non-negative digits
/// ("25"); rejects blank, fractional ("1.5"), negative ("-3"), signed
/// ("+3"), exponent and other non-numeric text by returning `null`.
int? parseWholeNumber(String raw) {
  final s = raw.trim();
  if (s.isEmpty || s.length > 6 || !RegExp(r'^[0-9]+$').hasMatch(s)) {
    return null;
  }
  return int.parse(s);
}

/// A validated timer configuration in whole minutes. Only constructible
/// through [validate] or [preset], so an instance is always in range.
class PomodoroConfig {
  const PomodoroConfig._({
    required this.preset,
    required this.focusMinutes,
    required this.breakMinutes,
    required this.cycles,
  });

  final SessionPreset preset;
  final int focusMinutes;
  final int breakMinutes;
  final int cycles;

  int get focusSeconds => focusMinutes * 60;
  int get breakSeconds => breakMinutes * 60;

  /// One cycle = one focus + one break, the final break included (PRD §3).
  int get cycleMinutes => focusMinutes + breakMinutes;
  int get totalMinutes => cycles * cycleMinutes;
  int get totalFocusMinutes => cycles * focusMinutes;
  int get phaseCount => cycles * 2;

  /// Errors keyed by field; a valid config has none. `null` inputs mean the
  /// field holds no whole number (blank or rejected by [parseWholeNumber]).
  static ({PomodoroConfig? config, Map<SetupField, String> errors}) validate({
    required SessionPreset preset,
    required int? focusMinutes,
    required int? breakMinutes,
    required int? cycles,
  }) {
    final fixed = PomodoroRules.presetMinutes(preset);
    final f = fixed?.focus ?? focusMinutes;
    final b = fixed?.breakMinutes ?? breakMinutes;
    final focusError = _rangeError(
      f,
      PomodoroRules.focusMinMinutes,
      PomodoroRules.focusMaxMinutes,
      'minutes',
    );
    final breakError = _rangeError(
      b,
      PomodoroRules.breakMinMinutes,
      PomodoroRules.breakMaxMinutes,
      'minutes',
    );
    final cyclesError = _rangeError(
      cycles,
      PomodoroRules.cyclesMin,
      PomodoroRules.cyclesMax,
      'cycles',
    );
    final errors = <SetupField, String>{
      SetupField.focus: ?focusError,
      SetupField.breakDuration: ?breakError,
      SetupField.cycles: ?cyclesError,
    };
    if (errors.isNotEmpty) return (config: null, errors: errors);
    return (
      config: PomodoroConfig._(
        preset: preset,
        focusMinutes: f!,
        breakMinutes: b!,
        cycles: cycles!,
      ),
      errors: const {},
    );
  }

  static String? _rangeError(int? v, int min, int max, String unit) {
    if (v == null) return 'Enter a whole number';
    if (v < min || v > max) return 'Use $min–$max $unit';
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is PomodoroConfig &&
      other.preset == preset &&
      other.focusMinutes == focusMinutes &&
      other.breakMinutes == breakMinutes &&
      other.cycles == cycles;

  @override
  int get hashCode => Object.hash(preset, focusMinutes, breakMinutes, cycles);
}
