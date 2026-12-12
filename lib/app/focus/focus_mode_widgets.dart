import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import '../../core/error/app_failure.dart';
import '../../core/platform/dnd_port.dart';
import '../../features/settings/application/settings_controller.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_dialog.dart';
import '../../shared/widgets/app_settings_tile.dart';
import 'focus_mode_coordinator.dart';

/// Settings → "Focus mode" (Phase 8, prototype v0.2 wording). App layer:
/// it joins settings and the FocusModeCoordinator; SettingsScreen only
/// receives it as a slot. Never opens system Settings on its own.
class FocusModeSettingsSection extends ConsumerStatefulWidget {
  const FocusModeSettingsSection({super.key});

  @override
  ConsumerState<FocusModeSettingsSection> createState() =>
      _FocusModeSettingsSectionState();
}

class _FocusModeSettingsSectionState
    extends ConsumerState<FocusModeSettingsSection> {
  @override
  void initState() {
    super.initState();
    // Capability is also refreshed on every app resume by the coordinator.
    ref.read(focusModeProvider.notifier).refreshCapability();
  }

  Future<void> _save(bool on) async {
    try {
      await ref
          .read(settingsControllerProvider.notifier)
          .change((s) => s.copyWith(dndEnabled: on));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(AppFailure.from(e).userMessage)));
    }
  }

  Future<void> _toggle(bool on, DndCapability? cap) async {
    if (!on || (cap?.accessGranted ?? false)) return _save(on);
    final go = await showAppSheet<bool>(
      context: context,
      title: 'Do Not Disturb during focus',
      message:
          'FocusFlow can switch on Do Not Disturb when a session starts and '
          'switch it off when the session ends, including breaks and pauses. '
          'It never turns off Do Not Disturb you set yourself, and your alarm '
          'and priority exceptions still work.\n\n'
          'Android needs a one-time "Do Not Disturb access" for FocusFlow. '
          'The timer works without it.',
      actions: const [
        AppDialogAction(
          label: 'Open settings',
          result: true,
          variant: AppButtonVariant.primary,
        ),
        AppDialogAction(label: 'Not now', result: false),
      ],
    );
    if (go != true || !mounted) return;
    await _save(true);
    await _openAccess();
  }

  Future<void> _openAccess() async {
    final opened = await ref
        .read(focusModeProvider.notifier)
        .openAccessSettings();
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Couldn’t open system settings. Open Settings → Notifications → '
            'Do Not Disturb access.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dnd = ref.watch(
      settingsControllerProvider.select((s) => s.value?.dndEnabled),
    );
    final fm = ref.watch(focusModeProvider);
    final cap = fm.capability;
    final mode = cap?.mode;
    final automatable = mode == DndMode.automaticRule;
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (fm.dnd == DndStatus.cleanupFailed) ...[
          _CleanupWarning(failure: fm.cleanupFailure, onOpen: _openAccess),
          const SizedBox(height: AppSpacing.sm),
        ],
        AppSettingsGroup(
          children: [
            AppSettingsTile.toggle(
              icon: Icons.do_not_disturb_on_outlined,
              title: 'Do Not Disturb during session',
              subtitle: dndSettingsStatus(cap, dnd ?? false),
              value: automatable && (dnd ?? false),
              onChanged: dnd == null || !automatable
                  ? null
                  : (on) => _toggle(on, cap),
            ),
            if (automatable && !(cap?.accessGranted ?? false))
              AppSettingsTile(
                icon: Icons.admin_panel_settings_outlined,
                title: 'Do Not Disturb access',
                subtitle: 'Opens Android settings. You can remove it any time.',
                showChevron: true,
                onTap: _openAccess,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Applies from the next session. FocusFlow uses its own Do Not '
          'Disturb rule and switches off only that rule.',
          style: text.labelMedium!.copyWith(color: t.textSecondary),
        ),
      ],
    );
  }
}

/// The Settings status line (prototype `dndStatus`). Public for tests.
String dndSettingsStatus(DndCapability? cap, bool enabled) {
  switch (cap?.mode) {
    case null:
      return 'Checking…';
    case DndMode.unsupported:
      return 'Turn on a Focus or Do Not Disturb yourself. FocusFlow can’t '
          'switch it on this device.';
    case DndMode.manualOnly:
      return 'This Android version doesn’t let apps manage their own Do Not '
          'Disturb rule. Turn it on yourself.';
    case DndMode.automaticRule:
      if (!cap!.accessGranted) {
        return enabled ? 'Needs access' : 'Off · needs one-time access';
      }
      return enabled
          ? 'On during the session, including breaks and pauses'
          : 'Off · access granted';
  }
}

class _CleanupWarning extends ConsumerWidget {
  const _CleanupWarning({required this.failure, required this.onOpen});
  final DndFailureKind? failure;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final denied = failure == DndFailureKind.accessDenied;
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: t.warning, width: 2),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Do Not Disturb may still be on',
                style: text.titleMedium!.copyWith(color: t.textPrimary),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                denied
                    ? 'FocusFlow lost Do Not Disturb access, so it couldn’t '
                          'switch off its own session rule. Allow access again, '
                          'or turn off “FocusFlow session” in Do Not Disturb '
                          'settings. New sessions start after this is fixed.'
                    : 'FocusFlow couldn’t confirm that its own session rule '
                          'was switched off. Try again, or turn off “FocusFlow '
                          'session” in Do Not Disturb settings. New sessions '
                          'start after this is fixed.',
                style: text.body.copyWith(color: t.textSecondary),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  AppButton(
                    label: 'Try again',
                    variant: AppButtonVariant.primary,
                    onPressed: () =>
                        ref.read(focusModeProvider.notifier).retryCleanup(),
                  ),
                  if (denied)
                    AppButton(
                      label: 'Open settings',
                      variant: AppButtonVariant.secondary,
                      onPressed: onOpen,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact active-screen indicators (prototype badges). Shows only what is
/// known: "Do Not Disturb on" only when verified (API 35+).
class SessionEffectsBadges extends ConsumerWidget {
  const SessionEffectsBadges({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fm = ref.watch(focusModeProvider);
    final dndLabel = dndBadgeText(fm.dnd);
    final labels = [?dndLabel, if (fm.keepAwakeHeld) 'Screen stays on'];
    if (labels.isEmpty) return const SizedBox.shrink();
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.xxs,
        children: [
          for (final l in labels)
            Text(l, style: text.labelMedium!.copyWith(color: t.textSecondary)),
        ],
      ),
    );
  }
}

/// Badge wording per [DndStatus]; null shows nothing. Public for tests.
String? dndBadgeText(DndStatus s) => switch (s) {
  DndStatus.off ||
  DndStatus.unsupported ||
  DndStatus.manualOnly ||
  DndStatus.preparing => null,
  DndStatus.active => 'Do Not Disturb on',
  DndStatus.requested => 'Do Not Disturb requested',
  DndStatus.needsAccess => 'Do Not Disturb needs access',
  DndStatus.userOverride => 'Do Not Disturb off for this session',
  DndStatus.revoked => 'Do Not Disturb access removed',
  DndStatus.failed => 'Do Not Disturb unavailable',
  DndStatus.offAfterRestart => 'Do Not Disturb returns next session',
  DndStatus.cleanupFailed => 'Do Not Disturb may still be on',
};

/// The active-screen status slot: music line + native effect badges.
class SessionStatusSlot extends StatelessWidget {
  const SessionStatusSlot({super.key, required this.music});
  final Widget music;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      music,
      const SizedBox(height: AppSpacing.xxs),
      const SessionEffectsBadges(),
    ],
  );
}
