import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../application/playlist_controllers.dart';
import '../domain/playlist.dart';
import '../domain/track.dart';

/// Portrait: bottom sheet; landscape: centred dialog (≤ 460dp), like
/// `showAppSheet`, for sheets that need their own state.
Future<T?> showAdaptiveMusicSheet<T>(BuildContext context, Widget child) {
  final size = MediaQuery.sizeOf(context);
  final reduced = AppMotion.reduced(context);
  if (size.width <= size.height) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: reduced ? AnimationStyle.noAnimation : null,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: child,
      ),
    );
  }
  return showDialog<T>(
    context: context,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.xl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.dialogMaxWidth),
        child: child,
      ),
    ),
  );
}

String unavailableReason(Track t) => switch (t.availability) {
  TrackAvailability.available => '',
  TrackAvailability.missing => 'File moved or deleted',
  TrackAvailability.denied =>
    t.sourceKind == SourceKind.saf
        ? 'Access to this file was lost · import it again'
        : 'Music access is off',
  TrackAvailability.corrupt => 'File can’t be read',
};

String playlistMeta(PlaylistSummary p) {
  if (p.isEmpty) return 'Empty';
  final parts = <String>[
    p.trackCount == 1 ? '1 song' : '${p.trackCount} songs',
  ];
  if (p.knownDurationMs > 0 || p.unknownDurationCount > 0) {
    final mins = (p.knownDurationMs / 60000).round();
    final known = mins >= 60 ? '${mins ~/ 60} h ${mins % 60} min' : '$mins min';
    parts.add(p.unknownDurationCount > 0 ? '$known+' : known);
  }
  if (p.unavailableCount > 0) parts.add('${p.unavailableCount} unavailable');
  return parts.join(' · ');
}

/// Name entry for create/rename. Validates as you type (trim, 1–80 code
/// points); uniqueness is decided by the repository (case/Unicode-folded)
/// and its message is shown in place. Returns `true` after a commit.
Future<bool?> showPlaylistNameSheet(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required Future<void> Function(String name) onSubmit,
  String initial = '',
}) => showAdaptiveMusicSheet<bool>(
  context,
  _NameSheet(
    title: title,
    confirmLabel: confirmLabel,
    initial: initial,
    onSubmit: onSubmit,
  ),
);

class _NameSheet extends StatefulWidget {
  const _NameSheet({
    required this.title,
    required this.confirmLabel,
    required this.initial,
    required this.onSubmit,
  });

  final String title;
  final String confirmLabel;
  final String initial;
  final Future<void> Function(String name) onSubmit;

  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );
  String? _serverError;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (PlaylistName.validate(_controller.text) != null || _saving) return;
    setState(() {
      _saving = true;
      _serverError = null;
    });
    try {
      await widget.onSubmit(_controller.text);
      if (mounted) Navigator.of(context).pop(true);
    } on PlaylistFailure catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _serverError = e.userMessage;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _serverError = const PlaylistFailure(PlaylistFailureKind.storage)
              .userMessage;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final raw = _controller.text;
    final touched = raw != widget.initial;
    final localError = touched ? PlaylistName.validate(raw) : null;
    final error = _serverError ?? localError;
    final hint =
        '${PlaylistName.lengthOf(raw)} / ${PlaylistName.maxLength} · '
        'names are unique, ignoring case';
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      label: widget.title,
      explicitChildNodes: true,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.xs,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(widget.title, style: text.sectionHeading),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _controller,
              autofocus: true,
              enabled: !_saving,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() => _serverError = null),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'Playlist name',
                hintText: 'e.g. Late Night Writing',
                helperText: hint,
                errorText: error,
                helperMaxLines: 2,
                errorMaxLines: 3,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            AppButton(
              label: widget.confirmLabel,
              expand: true,
              loading: _saving,
              disabledReason: PlaylistName.validate(raw) != null
                  ? 'Enter a name of 1–80 characters.'
                  : null,
              onPressed: PlaylistName.validate(raw) == null ? _submit : null,
            ),
            const SizedBox(height: AppSpacing.xs),
            AppButton(
              label: 'Cancel',
              variant: AppButtonVariant.secondary,
              expand: true,
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Add to playlist" from a song row: pick a playlist or create one.
/// Returns a short confirmation for a snackbar, or `null`.
Future<String?> showAddToPlaylistSheet(
  BuildContext context,
  WidgetRef ref,
  Track track,
) => showAdaptiveMusicSheet<String>(context, _AddToPlaylistSheet(track: track));

class _AddToPlaylistSheet extends ConsumerStatefulWidget {
  const _AddToPlaylistSheet({required this.track});
  final Track track;

  @override
  ConsumerState<_AddToPlaylistSheet> createState() =>
      _AddToPlaylistSheetState();
}

class _AddToPlaylistSheetState extends ConsumerState<_AddToPlaylistSheet> {
  String? _error;
  bool _busy = false;

  Future<void> _add(PlaylistSummary p) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final n = await ref.read(playlistCommandsProvider).addTracks(p.id, [
        widget.track.id,
      ]);
      if (mounted) {
        Navigator.of(context)
            .pop(n == 0 ? 'Already in ${p.name}' : 'Added to ${p.name}');
      }
    } on PlaylistFailure catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.userMessage;
        });
      }
    }
  }

  Future<void> _create() async {
    String? createdName;
    final ok = await showPlaylistNameSheet(
      context,
      title: 'New playlist',
      confirmLabel: 'Create and add',
      onSubmit: (name) async {
        final commands = ref.read(playlistCommandsProvider);
        final p = await commands.create(name);
        createdName = p.name;
        await commands.addTracks(p.id, [widget.track.id]);
      },
    );
    if (ok == true && mounted) {
      Navigator.of(context).pop('Added to $createdName');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final playlists = ref.watch(playlistsProvider).value ?? const [];
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      label: 'Add to playlist',
      explicitChildNodes: true,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.xs,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Add to playlist', style: text.sectionHeading),
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              widget.track.title,
              style: text.bodyMedium!.copyWith(color: t.textSecondary),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final p in playlists)
              Semantics(
                button: true,
                enabled: !_busy,
                label: 'Add to ${p.name}, ${playlistMeta(p)}',
                excludeSemantics: true,
                child: InkWell(
                  onTap: _busy ? null : () => _add(p),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: AppSizes.minRowHeight,
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.queue_music, color: t.primary),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.name, style: text.bodyLarge),
                              Text(
                                playlistMeta(p),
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
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.xs),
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
              label: 'New playlist',
              icon: Icons.add,
              variant: AppButtonVariant.secondary,
              expand: true,
              onPressed: _busy ? null : _create,
            ),
            const SizedBox(height: AppSpacing.xs),
            AppButton(
              label: 'Cancel',
              variant: AppButtonVariant.tertiary,
              expand: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Non-destructive delete copy (prototype v0.2): only the playlist goes.
Future<bool> confirmDeletePlaylist(BuildContext context, String name) async =>
    await showAppSheet<bool>(
      context: context,
      title: 'Delete “$name”?',
      message:
          'Only the playlist is removed. Your MP3 files stay on the phone and '
          'in your library. If this playlist is selected for focus music, '
          'setup goes back to timer only.',
      actions: const [
        AppDialogAction(
          label: 'Delete playlist',
          result: true,
          variant: AppButtonVariant.destructive,
        ),
        AppDialogAction(
          label: 'Keep playlist',
          result: false,
          variant: AppButtonVariant.primary,
        ),
      ],
    ) ??
    false;

Duration? durationOf(Track t) =>
    t.durationMs == null ? null : Duration(milliseconds: t.durationMs!);
