import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../application/theme_controller.dart';
import 'theme_preview_card.dart';

/// Settings → Theme. All five built-in themes are free; selection applies
/// immediately and persists (`settings.theme_id`). No store, no badges.
class ThemeSelectionScreen extends ConsumerWidget {
  const ThemeSelectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<ThemeSelection>(themeControllerProvider, (_, next) {
      final failure = next.saveFailure;
      if (failure == null) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Theme could not be saved. ${failure.userMessage}'),
          ),
        );
      ref.read(themeControllerProvider.notifier).acknowledgeFailure();
    });

    final selectedId = ref.watch(
      themeControllerProvider.select((s) => s.themeId),
    );
    final unavailable = ref.watch(
      themeControllerProvider.select((s) => s.storedIdUnavailable),
    );
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final padding = AppLayout.screenPadding(context);

    return Scaffold(
      body: SafeArea(
        child: AppContentWidth(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: padding.copyWith(bottom: AppSpacing.md),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton(
                          tooltip: 'Back',
                          icon: const BackButtonIcon(),
                          onPressed: () => context.canPop()
                              ? context.pop()
                              : context.go('/settings'),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Semantics(
                        header: true,
                        child: Text('Theme', style: text.pageTitle),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'All themes are free. Your choice applies right away '
                        'and is saved on this device.',
                        style: text.body.copyWith(color: t.textSecondary),
                      ),
                      if (unavailable) ...[
                        const SizedBox(height: AppSpacing.md),
                        const _Notice(
                          text:
                              'Your saved theme is not available in this '
                              'version, so Light is shown.',
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: padding.copyWith(top: 0),
                sliver: SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final columns = AppLayout.gridColumns(
                      context,
                      availableWidth: constraints.crossAxisExtent,
                      minTileWidth: 150,
                    );
                    final width =
                        (constraints.crossAxisExtent -
                            AppSpacing.sm * (columns - 1)) /
                        columns;
                    // Five small cards: a Wrap sized by content (labels may
                    // wrap at large text) is simpler and safer than a
                    // fixed-extent lazy grid.
                    return SliverToBoxAdapter(
                      child: Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          for (final def in ThemeRegistry.all)
                            SizedBox(
                              width: width,
                              child: ThemePreviewCard(
                                definition: def,
                                selected: def.id == selectedId,
                                onTap: () => ref
                                    .read(themeControllerProvider.notifier)
                                    .select(def.id),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: t.surfaceAlt,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: t.warning, width: t.borderWidth),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, color: t.warning, size: AppSizes.iconSm),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(text, style: Theme.of(context).textTheme.labelLarge),
            ),
          ],
        ),
      ),
    );
  }
}
