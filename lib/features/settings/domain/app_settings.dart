enum PresetId { classic, deep, custom }

/// Immutable mirror of the `settings` singleton (Database_local.md §2).
/// Bounds duplicate the SQL CHECK constraints so invalid values are rejected
/// before reaching SQLite, with a domain-level reason. All fields are final.
class AppSettings {
  const AppSettings({
    this.themeId = defaultThemeId,
    this.presetId = PresetId.classic,
    this.focusSeconds = 1500,
    this.breakSeconds = 300,
    this.cycles = 4,
    this.focusPlaylistId,
    this.musicGain = 0.8,
    this.cueGain = 1,
    this.cueEnabled = true,
    this.hapticEnabled = false,
    this.dndEnabled = false,
    this.keepAwake = true,
    this.focusShuffle = false,
  });

  /// Defaults identical to the SQL column defaults.
  static const defaults = AppSettings();

  /// SQL default of `settings.theme_id`. Which IDs exist, and the fallback
  /// for unknown ones, is owned by the theme registry, not by settings.
  static const defaultThemeId = 'light';

  /// Stored theme identifier, possibly unknown to this app version.
  final String themeId;
  final PresetId presetId;
  final int focusSeconds;
  final int breakSeconds;
  final int cycles;
  final String? focusPlaylistId;
  final double musicGain;
  final double cueGain;
  final bool cueEnabled;
  final bool hapticEnabled;
  final bool dndEnabled;
  final bool keepAwake;
  final bool focusShuffle;

  /// Returns the list of violated rules; empty when valid.
  List<String> validate() => [
    if (themeId.isEmpty) 'themeId must not be empty',
    if (focusSeconds < 60 || focusSeconds > 10800 || focusSeconds % 60 != 0)
      'focusSeconds must be whole minutes between 1 and 180',
    if (breakSeconds < 60 || breakSeconds > 3600 || breakSeconds % 60 != 0)
      'breakSeconds must be whole minutes between 1 and 60',
    if (cycles < 1 || cycles > 20) 'cycles must be between 1 and 20',
    if (!musicGain.isFinite || musicGain < 0 || musicGain > 1)
      'musicGain must be between 0 and 1',
    if (!cueGain.isFinite || cueGain < 0 || cueGain > 1)
      'cueGain must be between 0 and 1',
  ];

  AppSettings copyWith({
    String? themeId,
    PresetId? presetId,
    int? focusSeconds,
    int? breakSeconds,
    int? cycles,
    String? Function()? focusPlaylistId,
    double? musicGain,
    double? cueGain,
    bool? cueEnabled,
    bool? hapticEnabled,
    bool? dndEnabled,
    bool? keepAwake,
    bool? focusShuffle,
  }) => AppSettings(
    themeId: themeId ?? this.themeId,
    presetId: presetId ?? this.presetId,
    focusSeconds: focusSeconds ?? this.focusSeconds,
    breakSeconds: breakSeconds ?? this.breakSeconds,
    cycles: cycles ?? this.cycles,
    focusPlaylistId: focusPlaylistId != null
        ? focusPlaylistId()
        : this.focusPlaylistId,
    musicGain: musicGain ?? this.musicGain,
    cueGain: cueGain ?? this.cueGain,
    cueEnabled: cueEnabled ?? this.cueEnabled,
    hapticEnabled: hapticEnabled ?? this.hapticEnabled,
    dndEnabled: dndEnabled ?? this.dndEnabled,
    keepAwake: keepAwake ?? this.keepAwake,
    focusShuffle: focusShuffle ?? this.focusShuffle,
  );

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.themeId == themeId &&
      other.presetId == presetId &&
      other.focusSeconds == focusSeconds &&
      other.breakSeconds == breakSeconds &&
      other.cycles == cycles &&
      other.focusPlaylistId == focusPlaylistId &&
      other.musicGain == musicGain &&
      other.cueGain == cueGain &&
      other.cueEnabled == cueEnabled &&
      other.hapticEnabled == hapticEnabled &&
      other.dndEnabled == dndEnabled &&
      other.keepAwake == keepAwake &&
      other.focusShuffle == focusShuffle;

  @override
  int get hashCode => Object.hash(
    themeId,
    presetId,
    focusSeconds,
    breakSeconds,
    cycles,
    focusPlaylistId,
    musicGain,
    cueGain,
    cueEnabled,
    hapticEnabled,
    dndEnabled,
    keepAwake,
    focusShuffle,
  );
}
