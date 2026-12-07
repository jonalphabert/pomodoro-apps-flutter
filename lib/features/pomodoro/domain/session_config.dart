import 'dart:convert';

import 'pomodoro_config.dart';

/// Immutable, versioned configuration captured at Start
/// (Database_local.md §5 "Session config JSON"). Later settings changes never
/// affect a running session.
///
/// Phase 4 records audio/DND/awake *intent* only; nothing acts on it until
/// the corresponding phases exist. Timer-only mode = `playlistId == null`
/// and an empty [trackIds] snapshot.
class SessionConfig {
  const SessionConfig({
    required this.preset,
    required this.focusSeconds,
    required this.breakSeconds,
    required this.cycles,
    this.playlistId,
    this.trackIds = const [],
    this.shuffle = false,
    this.cueEnabled = true,
    this.cueGain = 1,
    this.shuffleSeed,
    this.hapticEnabled = false,
    this.dndIntent = false,
    this.keepAwakeIntent = true,
  });

  /// Stored in `active_session.config_version` and inside the JSON.
  ///
  /// v2 (Phase 7) adds `cueGain` and `shuffleSeed`. v1 rows written by
  /// Phases 4–6 are still read (cue gain 1, seed null) so an upgrade never
  /// invalidates a running session; new rows are always written as v2.
  static const currentVersion = 2;
  static const supportedVersions = {1, 2};

  final SessionPreset preset;
  final int focusSeconds;
  final int breakSeconds;
  final int cycles;
  final String? playlistId;
  final List<String> trackIds;
  final bool shuffle;
  final bool cueEnabled;

  /// Cue gain 0..1 captured at Start (`settings.cue_gain`). Independent of
  /// music gain; never a system volume.
  final double cueGain;

  /// Seed of the stable focus shuffle order (`focusPlaybackOrder`); null
  /// when shuffle is off (and for v1 rows).
  final int? shuffleSeed;
  final bool hapticEnabled;
  final bool dndIntent;
  final bool keepAwakeIntent;

  int get phaseCount => cycles * 2;
  int get focusMs => focusSeconds * 1000;
  int get breakMs => breakSeconds * 1000;
  int get totalMs => cycles * (focusMs + breakMs);
  int get totalFocusMs => cycles * focusMs;

  /// Even ordinals are focus, odd ordinals are breaks.
  int phaseDurationMs(int ordinal) => ordinal.isEven ? focusMs : breakMs;

  /// Same rules as setup validation (whole minutes, PRD bounds).
  List<String> validate() => [
    if (focusSeconds % 60 != 0 ||
        focusSeconds < PomodoroRules.focusMinMinutes * 60 ||
        focusSeconds > PomodoroRules.focusMaxMinutes * 60)
      'focusSeconds out of range',
    if (breakSeconds % 60 != 0 ||
        breakSeconds < PomodoroRules.breakMinMinutes * 60 ||
        breakSeconds > PomodoroRules.breakMaxMinutes * 60)
      'breakSeconds out of range',
    if (cycles < PomodoroRules.cyclesMin || cycles > PomodoroRules.cyclesMax)
      'cycles out of range',
    if (!cueGain.isFinite || cueGain < 0 || cueGain > 1) 'cueGain out of range',
  ];

  Map<String, Object?> toJson() => {
    'v': currentVersion,
    'preset': preset.name,
    'focusSeconds': focusSeconds,
    'breakSeconds': breakSeconds,
    'cycles': cycles,
    'playlistId': playlistId,
    'trackIds': trackIds,
    'shuffle': shuffle,
    'cueEnabled': cueEnabled,
    'cueGain': cueGain,
    'shuffleSeed': shuffleSeed,
    'hapticEnabled': hapticEnabled,
    'dndIntent': dndIntent,
    'keepAwakeIntent': keepAwakeIntent,
  };

  String encode() => jsonEncode(toJson());

  /// Strict decoder: unknown version, missing or mistyped fields and
  /// out-of-range values throw [FormatException]; nothing is guessed.
  static SessionConfig decode(String json, {required int columnVersion}) {
    if (!supportedVersions.contains(columnVersion)) {
      throw FormatException('unsupported config_version $columnVersion');
    }
    final Object? raw;
    try {
      raw = jsonDecode(json);
    } on FormatException {
      throw const FormatException('config_json is not JSON');
    }
    if (raw is! Map<String, Object?>) {
      throw const FormatException('config_json is not an object');
    }
    final map = raw;
    T field<T>(String key) {
      final v = map[key];
      if (!map.containsKey(key) || v is! T) {
        throw FormatException('config_json.$key invalid');
      }
      return v;
    }

    if (field<int>('v') != columnVersion) {
      throw const FormatException('config_json version mismatch');
    }
    final presetName = field<String>('preset');
    final preset = SessionPreset.values
        .where((p) => p.name == presetName)
        .firstOrNull;
    if (preset == null) throw const FormatException('config_json.preset');
    final tracks = field<List<Object?>>('trackIds');
    if (tracks.any((t) => t is! String)) {
      throw const FormatException('config_json.trackIds');
    }
    final config = SessionConfig(
      preset: preset,
      focusSeconds: field<int>('focusSeconds'),
      breakSeconds: field<int>('breakSeconds'),
      cycles: field<int>('cycles'),
      playlistId: field<String?>('playlistId'),
      trackIds: List.unmodifiable(tracks.cast<String>()),
      shuffle: field<bool>('shuffle'),
      cueEnabled: field<bool>('cueEnabled'),
      cueGain: columnVersion >= 2 ? field<num>('cueGain').toDouble() : 1,
      shuffleSeed: columnVersion >= 2 ? field<int?>('shuffleSeed') : null,
      hapticEnabled: field<bool>('hapticEnabled'),
      dndIntent: field<bool>('dndIntent'),
      keepAwakeIntent: field<bool>('keepAwakeIntent'),
    );
    final problems = config.validate();
    if (problems.isNotEmpty) throw FormatException(problems.join('; '));
    return config;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SessionConfig && other.encode() == encode());

  @override
  int get hashCode => encode().hashCode;
}
