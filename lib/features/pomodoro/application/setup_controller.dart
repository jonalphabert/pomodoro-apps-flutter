import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../music/domain/focus_music.dart';
import '../../settings/application/settings_controller.dart';
import '../../settings/domain/app_settings.dart';
import '../domain/pomodoro_config.dart';
import '../domain/session_config.dart';
import 'session_coordinator.dart';

/// Editable setup inputs. Custom values survive switching presets within
/// the app run; `null` means the field holds no whole number.
class SetupDraft {
  const SetupDraft({
    required this.preset,
    required this.customFocusMinutes,
    required this.customBreakMinutes,
    required this.cycles,
  });

  final SessionPreset preset;
  final int? customFocusMinutes;
  final int? customBreakMinutes;
  final int? cycles;

  ({PomodoroConfig? config, Map<SetupField, String> errors}) get validation =>
      PomodoroConfig.validate(
        preset: preset,
        focusMinutes: customFocusMinutes,
        breakMinutes: customBreakMinutes,
        cycles: cycles,
      );

  SetupDraft copyWith({
    SessionPreset? preset,
    int? Function()? customFocusMinutes,
    int? Function()? customBreakMinutes,
    int? Function()? cycles,
  }) => SetupDraft(
    preset: preset ?? this.preset,
    customFocusMinutes: customFocusMinutes != null
        ? customFocusMinutes()
        : this.customFocusMinutes,
    customBreakMinutes: customBreakMinutes != null
        ? customBreakMinutes()
        : this.customBreakMinutes,
    cycles: cycles != null ? cycles() : this.cycles,
  );
}

/// Setup screen state. Initialised once from the persisted last valid
/// setup (`settings`); every *valid* change is saved back through the
/// serialised [SettingsController]. Invalid input is never persisted.
///
/// Only one focus/break pair is stored (`settings.focus_seconds`), so custom
/// values are restored after a restart only if Custom was the last preset;
/// otherwise Custom starts at 25/5 (PRD default).
class SetupController extends Notifier<SetupDraft> {
  @override
  SetupDraft build() {
    final s =
        ref.read(settingsControllerProvider).value ?? AppSettings.defaults;
    final preset = SessionPreset.values.byName(s.presetId.name);
    final custom = preset == SessionPreset.custom;
    return SetupDraft(
      preset: preset,
      customFocusMinutes: custom
          ? s.focusSeconds ~/ 60
          : PomodoroRules.defaultCustomFocusMinutes,
      customBreakMinutes: custom
          ? s.breakSeconds ~/ 60
          : PomodoroRules.defaultCustomBreakMinutes,
      cycles: s.cycles,
    );
  }

  void selectPreset(SessionPreset preset) =>
      _set(state.copyWith(preset: preset));
  void setCustomFocus(int? minutes) =>
      _set(state.copyWith(customFocusMinutes: () => minutes));
  void setCustomBreak(int? minutes) =>
      _set(state.copyWith(customBreakMinutes: () => minutes));
  void setCycles(int? cycles) => _set(state.copyWith(cycles: () => cycles));

  /// Captures an immutable snapshot of the valid setup plus the relevant
  /// existing preferences (recorded as intent only; nothing plays).
  ///
  /// Focus music (Phase 5): the selected playlist's ordered track IDs are
  /// snapshotted through the public [FocusMusicQuery]. A missing, empty or
  /// unplayable playlist - or a failed read - starts timer-only; music
  /// never blocks the timer.
  Future<StartOutcome> start() async {
    final config = state.validation.config;
    if (config == null) return StartOutcome.rejected;
    final s =
        ref.read(settingsControllerProvider).value ?? AppSettings.defaults;
    var music = FocusMusicSnapshot.timerOnly;
    try {
      music = await ref
          .read(focusMusicQueryProvider)
          .snapshotFor(s.focusPlaylistId);
    } catch (e) {
      ref.read(appLoggerProvider).warning('setup', 'focus music skipped', e);
    }
    return ref
        .read(sessionCoordinatorProvider.notifier)
        .start(
          SessionConfig(
            preset: config.preset,
            focusSeconds: config.focusSeconds,
            breakSeconds: config.breakSeconds,
            cycles: config.cycles,
            playlistId: music.playlistId,
            trackIds: music.trackIds,
            shuffle: s.focusShuffle,
            // Stable shuffle order for the whole session (and recovery).
            shuffleSeed: s.focusShuffle && music.trackIds.length > 1
                ? ref.read(playbackRandomProvider).nextInt(1 << 31)
                : null,
            cueEnabled: s.cueEnabled,
            cueGain: s.cueGain,
            hapticEnabled: s.hapticEnabled,
            dndIntent: s.dndEnabled,
            keepAwakeIntent: s.keepAwake,
          ),
        );
  }

  void _set(SetupDraft next) {
    state = next;
    final config = next.validation.config;
    if (config == null) return;
    ref
        .read(settingsControllerProvider.notifier)
        .change(
          (s) => s.copyWith(
            presetId: PresetId.values.byName(config.preset.name),
            focusSeconds: config.focusSeconds,
            breakSeconds: config.breakSeconds,
            cycles: config.cycles,
          ),
        )
        .catchError((Object e) {
          // The setup stays usable; the last saved value is kept on disk.
          ref.read(appLoggerProvider).warning('setup', 'save failed', e);
        });
  }
}

final setupControllerProvider = NotifierProvider<SetupController, SetupDraft>(
  SetupController.new,
);
