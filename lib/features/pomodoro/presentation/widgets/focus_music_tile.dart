import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/design/design_system.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../music/application/playlist_controllers.dart';
import '../../../music/domain/focus_music.dart';
import '../../../music/domain/playlist.dart';

/// Optional focus-music selection on Setup (PRD §3). Non-blocking: every
/// state still allows a timer-only Start. Phase 5 only records the
/// playlist in the session snapshot; playback arrives in a later phase,
/// and the note says so.
class FocusMusicTile extends ConsumerWidget {
  const FocusMusicTile({super.key});

  static String describe(FocusMusicStatus? s) => switch (s?.kind) {
    null => 'Checking…',
    FocusMusicKind.none => 'None · timer only',
    FocusMusicKind.ready =>
      '${s!.playlist!.name} · ${_count(s.playlist!.trackCount)}',
    FocusMusicKind.empty => '${s!.playlist!.name} is empty · starts timer-only',
    FocusMusicKind.noPlayable =>
      '${s!.playlist!.name}: no available songs · starts timer-only',
  };

  static String _count(int n) => n == 1 ? '1 song' : '$n songs';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final status = ref.watch(focusMusicStatusProvider);
    final s = status.value;
    final problem =
        s?.kind == FocusMusicKind.empty || s?.kind == FocusMusicKind.noPlayable;
    final value = status.hasError && s == null
        ? 'Unavailable · starts timer-only'
        : describe(s);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          variant: AppCardVariant.standard,
          padding: EdgeInsets.zero,
          child: Semantics(
            button: true,
            label: 'Focus music: $value. Change',
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.card),
              onTap: () => showFocusMusicSheet(context, ref),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.queue_music, color: t.primary),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Focus music', style: text.titleMedium),
                            Text(
                              value,
                              style: text.bodyMedium!.copyWith(
                                color: problem ? t.error : t.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: t.textSecondary),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Semantics(
          container: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  color: t.textSecondary,
                  size: AppSizes.iconSm,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Music playback, sound cues and Do Not Disturb arrive in '
                    'later updates. The playlist is saved with your session.',
                    style: text.bodyMedium!.copyWith(color: t.textSecondary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Radio list: None + every playlist. Empty playlists are listed but not
/// selectable (they cannot provide focus music).
Future<void> showFocusMusicSheet(BuildContext context, WidgetRef ref) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.reduced(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (_) => const _FocusMusicSheet(),
    );

class _FocusMusicSheet extends ConsumerStatefulWidget {
  const _FocusMusicSheet();

  @override
  ConsumerState<_FocusMusicSheet> createState() => _FocusMusicSheetState();
}

class _FocusMusicSheetState extends ConsumerState<_FocusMusicSheet> {
  String? _error;
  bool _saving = false;

  Future<void> _pick(String? id) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(playlistCommandsProvider).selectFocusPlaylist(id);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'The selection could not be saved. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final playlists = ref.watch(playlistsProvider);
    final status = ref.watch(focusMusicStatusProvider).value;
    final selectedId = status?.playlist?.id;

    Widget option({
      required String? id,
      required String name,
      required String sub,
      bool enabled = true,
    }) {
      final selected = id == selectedId;
      return Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        enabled: enabled && !_saving,
        button: true,
        label: '$name, $sub',
        excludeSemantics: true,
        child: InkWell(
          onTap: enabled && !_saving ? () => _pick(id) : null,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.minRowHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: enabled ? t.primary : t.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: text.bodyLarge!.copyWith(
                            color: enabled ? t.textPrimary : t.textSecondary,
                          ),
                        ),
                        Text(
                          sub,
                          style: text.bodyMedium!.copyWith(
                            color: t.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final list = playlists.value ?? const <PlaylistSummary>[];
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      label: 'Focus music',
      explicitChildNodes: true,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.xs,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text('Focus music', style: text.sectionHeading),
            ),
            const SizedBox(height: AppSpacing.sm),
            option(id: null, name: 'None', sub: 'Timer only'),
            if (playlists.isLoading && list.isEmpty)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: Center(
                  child: CircularProgressIndicator(
                    semanticsLabel: 'Loading playlists',
                  ),
                ),
              ),
            for (final p in list)
              option(
                id: p.id,
                name: p.name,
                sub: p.isEmpty
                    ? 'Empty · add songs in Music'
                    : !p.hasPlayable
                    ? 'No available songs'
                    : FocusMusicTile._count(p.trackCount),
                enabled: !p.isEmpty,
              ),
            if (playlists.hasValue && list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  'No playlists yet. Create one in Music.',
                  style: text.bodyMedium!.copyWith(color: t.textSecondary),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: text.bodyMedium!.copyWith(color: t.error),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              label: 'Manage playlists in Music',
              variant: AppButtonVariant.secondary,
              expand: true,
              onPressed: () {
                // Capture before the sheet's context is disposed.
                final router = GoRouter.of(context);
                Navigator.of(context).pop();
                router.go(AppRoutes.music);
              },
            ),
            const SizedBox(height: AppSpacing.xs),
            AppButton(
              label: 'Done',
              expand: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
