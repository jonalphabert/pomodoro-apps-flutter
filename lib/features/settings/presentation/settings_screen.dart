import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/design/design_system.dart';
import '../../../core/error/app_failure.dart';
import '../../../shared/widgets/app_percent_slider.dart';
import '../../../shared/widgets/app_settings_tile.dart';
import '../../music/application/music_player_controller.dart';
import '../../themes/application/theme_controller.dart';
import '../application/settings_controller.dart';
import '../domain/app_settings.dart';

/// Settings (v0.2 icon-tile rows). Phase 3 scope: Appearance → Theme and the
/// existing keep-awake preference. Sound, focus mode, permissions and reset
/// arrive with their phases.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, this.focusModeSection});

  /// Phase 8 "Focus mode" section (Do Not Disturb), injected by the app
  /// layer because it joins settings and the native focus coordinator.
  final Widget? focusModeSection;

  Future<void> _change(
    BuildContext context,
    WidgetRef ref,
    AppSettings Function(AppSettings) f,
  ) async {
    try {
      await ref.read(settingsControllerProvider.notifier).change(f);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(AppFailure.from(e).userMessage)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keepAwake = ref.watch(
      settingsControllerProvider.select((s) => s.value?.keepAwake),
    );
    final cueEnabled = ref.watch(
      settingsControllerProvider.select((s) => s.value?.cueEnabled),
    );
    final themeName = ref.watch(activeThemeProvider).displayName;
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: AppContentWidth(
          child: ListView(
            padding: AppLayout.screenPadding(context),
            children: [
              Semantics(
                header: true,
                child: Text('Settings', style: text.pageTitle),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Focus mode and more arrive in later phases.',
                style: text.body.copyWith(color: t.textSecondary),
              ),
              const AppSectionHeader(title: 'Appearance'),
              AppSettingsGroup(
                children: [
                  AppSettingsTile(
                    icon: Icons.palette_outlined,
                    title: 'Theme',
                    subtitle: themeName,
                    showChevron: true,
                    onTap: () => context.go(AppRoutes.themes),
                  ),
                ],
              ),
              const AppSectionHeader(title: 'Sound'),
              AppSettingsGroup(
                children: [
                  const _MusicVolumeTile(),
                  AppSettingsTile.toggle(
                    icon: Icons.notifications_active_outlined,
                    title: 'Countdown cue',
                    subtitle:
                        'Short tone at 5, 4, 3, 2, 1 seconds. Music pauses '
                        'first. Applies from the next session.',
                    value: cueEnabled ?? true,
                    onChanged: cueEnabled == null
                        ? null
                        : (on) => _change(
                            context,
                            ref,
                            (s) => s.copyWith(cueEnabled: on),
                          ),
                  ),
                  _CueVolumeTile(
                    onSave: (v) =>
                        _change(context, ref, (s) => s.copyWith(cueGain: v)),
                  ),
                ],
              ),
              if (focusModeSection != null) ...[
                const AppSectionHeader(title: 'Focus mode'),
                focusModeSection!,
              ],
              const AppSectionHeader(title: 'Session'),
              AppSettingsGroup(
                children: [
                  AppSettingsTile.toggle(
                    icon: Icons.light_mode_outlined,
                    title: 'Keep screen awake during sessions',
                    subtitle: 'Only while the focus screen is visible',
                    value: keepAwake ?? true,
                    onChanged: keepAwake == null
                        ? null
                        : (on) => _change(
                            context,
                            ref,
                            (s) => s.copyWith(keepAwake: on),
                          ),
                  ),
                ],
              ),
              // Developer tools never exist in release builds (const false
              // branch is tree-shaken).
              if (!kReleaseMode) ...[
                const AppSectionHeader(
                  title: 'Developer',
                  subtitle: 'Debug and profile builds only',
                ),
                AppSettingsGroup(
                  children: [
                    AppSettingsTile(
                      icon: Icons.widgets_outlined,
                      title: 'Component gallery',
                      subtitle: 'Tokens, components and themes',
                      showChevron: true,
                      onTap: () => context.push(AppRoutes.devGallery),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Countdown cue gain (settings.cue_gain), independent of music gain. It is
/// captured into the next session's config snapshot, so a running session
/// keeps its value. Local while dragging, saved once on release.
class _CueVolumeTile extends ConsumerStatefulWidget {
  const _CueVolumeTile({required this.onSave});

  final Future<void> Function(double) onSave;

  @override
  ConsumerState<_CueVolumeTile> createState() => _CueVolumeTileState();
}

class _CueVolumeTileState extends ConsumerState<_CueVolumeTile> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(
      settingsControllerProvider.select(
        (s) => (gain: s.value?.cueGain, on: s.value?.cueEnabled),
      ),
    );
    final usable = v.gain != null && v.on == true;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: AppPercentSlider(
        label: 'Cue volume',
        icon: Icons.volume_up_outlined,
        value: _drag ?? v.gain ?? 1,
        helper: usable
            ? 'Separate from music volume. System volume is not changed.'
            : 'Turn on the countdown cue to adjust its volume.',
        onChanged: usable ? (x) => setState(() => _drag = x) : null,
        onChangeEnd: usable
            ? (x) async {
                await widget.onSave(x);
                if (mounted) setState(() => _drag = null);
              }
            : null,
      ),
    );
  }
}

/// Shared in-app music gain (settings.music_gain, PRD §7). Applies to the
/// music player only — never to system volume or future cue sounds. The
/// value is previewed while dragging and saved once on release.
class _MusicVolumeTile extends ConsumerWidget {
  const _MusicVolumeTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gain = ref.watch(musicPlayerProvider.select((s) => s.gain));
    final player = ref.read(musicPlayerProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: AppPercentSlider(
        label: 'Music volume',
        icon: Icons.music_note_outlined,
        value: gain,
        helper: 'In-app level for your music. System volume is not changed.',
        onChanged: player.previewGain,
        onChangeEnd: (v) async {
          final messenger = ScaffoldMessenger.of(context);
          final saved = await player.commitGain(v);
          if (!saved) {
            messenger.showSnackBar(
              const SnackBar(
                content: Text(
                  'Music volume couldn’t be saved. The previous level was '
                  'restored.',
                ),
              ),
            );
          }
        },
      ),
    );
  }
}
