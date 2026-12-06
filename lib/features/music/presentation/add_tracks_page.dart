import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_state_views.dart';
import '../application/song_list_controller.dart';
import 'music_sheets.dart';
import 'widgets/music_widgets.dart';

/// Full-screen multi-select picker (lazy, paged, searchable) for adding
/// library songs to a playlist. Pops with the selected IDs in tap order.
class AddTracksPage extends ConsumerStatefulWidget {
  const AddTracksPage({
    super.key,
    required this.playlistName,
    required this.existing,
  });

  final String playlistName;
  final Set<String> existing;

  static Future<List<String>?> open(
    BuildContext context, {
    required String playlistName,
    required Set<String> existing,
  }) => Navigator.of(context).push<List<String>>(
    MaterialPageRoute(
      builder: (_) =>
          AddTracksPage(playlistName: playlistName, existing: existing),
    ),
  );

  @override
  ConsumerState<AddTracksPage> createState() => _AddTracksPageState();
}

class _AddTracksPageState extends ConsumerState<AddTracksPage> {
  final _selected = <String>[];
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggle(String id) => setState(() {
    if (!_selected.remove(id)) _selected.add(id);
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final list = ref.watch(trackPickerProvider);
    final picker = ref.read(trackPickerProvider.notifier);
    final pad = AppLayout.horizontalPaddingFor(MediaQuery.sizeOf(context));
    final n = _selected.length;

    return Scaffold(
      appBar: AppBar(
        title: Text('Add to ${widget.playlistName}'),
        leading: AppIconButton(
          icon: Icons.close,
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, AppSpacing.xs, pad, 0),
              sliver: SliverToBoxAdapter(
                child: TextField(
                  controller: _search,
                  onChanged: picker.setQuery,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    labelText: 'Search songs',
                    hintText: 'Title or artist',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
            ),
            if (list.loaded && list.items.isEmpty)
              SliverToBoxAdapter(
                child: AppEmptyState(
                  icon: Icons.search_off,
                  title: list.query.trim().isEmpty
                      ? 'No songs in your library'
                      : 'No songs match',
                  message: list.query.trim().isEmpty
                      ? 'Scan or import MP3 files in Music first.'
                      : 'Try a different word.',
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              sliver: SliverList.builder(
                itemCount: list.items.length,
                itemBuilder: (context, i) {
                  if (i >= list.items.length - 20) picker.loadMore();
                  final track = list.items[i];
                  final already = widget.existing.contains(track.id);
                  final checked = already || _selected.contains(track.id);
                  final sub = already
                      ? 'Already in playlist'
                      : track.isAvailable
                      ? '${track.artist ?? 'Unknown artist'} · '
                            '${formatTrackDuration(durationOf(track))}'
                      : 'Unavailable · ${unavailableReason(track)}';
                  return Semantics(
                    key: ValueKey(track.id),
                    checked: checked,
                    enabled: !already,
                    label: '${track.title}, $sub',
                    excludeSemantics: true,
                    child: CheckboxListTile(
                      value: checked,
                      onChanged: already ? null : (_) => _toggle(track.id),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(track.title, style: text.bodyLarge),
                      subtitle: Text(
                        sub,
                        style: text.bodyMedium!.copyWith(
                          color: track.isAvailable || already
                              ? t.textSecondary
                              : t.error,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xl)),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, AppSpacing.xs, pad, AppSpacing.sm),
          child: AppButton(
            label: n == 0
                ? 'Add songs'
                : n == 1
                ? 'Add 1 song'
                : 'Add $n songs',
            expand: true,
            size: AppButtonSize.large,
            disabledReason: n == 0 ? 'Select at least one song.' : null,
            onPressed: n == 0
                ? null
                : () => Navigator.of(context).pop(List.of(_selected)),
          ),
        ),
      ),
    );
  }
}
