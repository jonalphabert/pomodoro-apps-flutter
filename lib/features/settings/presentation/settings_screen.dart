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
  const SettingsScreen({super.key});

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
                'Cue sound, focus mode and more arrive in later phases.',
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
              const AppSettingsGroup(children: [_MusicVolumeTile()]),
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
