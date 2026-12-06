import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/design/design_system.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_state_views.dart';
import '../application/library_controller.dart';
import '../application/music_player_controller.dart';
import '../application/playlist_controllers.dart';
import '../application/song_list_controller.dart';
import '../domain/media_library_port.dart';
import '../domain/playlist.dart';
import '../domain/track.dart';
import 'music_sheets.dart';
import 'widgets/music_widgets.dart';

enum _LibraryTab { songs, playlists }

/// Music Library (PRD §6, AC04). Portrait preferred via the shell.
///
/// Nothing scans or prompts on open: the permission *status* is read
/// (no dialog) and the cached catalog is shown. Scan, Refresh and Import
/// are explicit user actions. No playback controls exist yet (Phase 6),
/// so rows have no play action and never pretend to.
class MusicLibraryScreen extends ConsumerStatefulWidget {
  const MusicLibraryScreen({super.key});

  @override
  ConsumerState<MusicLibraryScreen> createState() => _MusicLibraryScreenState();
}

class _MusicLibraryScreenState extends ConsumerState<MusicLibraryScreen> {
  _LibraryTab _tab = _LibraryTab.songs;
  late final AppLifecycleListener _lifecycle;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Re-check (never request) access on open and on every resume, e.g.
    // after the user changed it in system settings.
    _lifecycle = AppLifecycleListener(onResume: _refreshPermission);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshPermission());
  }

  void _refreshPermission() {
    if (mounted) {
      unawaited(
        ref.read(libraryControllerProvider.notifier).refreshPermission(),
      );
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final lib = ref.watch(libraryControllerProvider);
    final songs = ref.watch(songListControllerProvider);
    final playlists = ref.watch(playlistsProvider);
    final controller = ref.read(libraryControllerProvider.notifier);
    final pad = AppLayout.horizontalPaddingFor(MediaQuery.sizeOf(context));

    final hasPlaylists = playlists.value?.isNotEmpty ?? false;
    final hasContent = songs.libraryTotal > 0 || hasPlaylists;
    final showIntro =
        songs.loaded && !hasContent && lib.scan != ScanPhase.scanning;

    final slivers = <Widget>[
      SliverToBoxAdapter(
        child: _Header(
          showActions: hasContent && !showIntro,
          lib: lib,
          onScan: controller.scan,
          onImport: controller.importFiles,
        ),
      ),
      SliverToBoxAdapter(
        child: _StatusArea(lib: lib, hasContent: hasContent),
      ),
      if (!songs.loaded)
        const SliverToBoxAdapter(
          child: AppLoadingState(label: 'Loading your library'),
        )
      else if (showIntro)
        SliverToBoxAdapter(
          child: _Intro(
            lib: lib,
            afterEmptyScan: lib.scan == ScanPhase.completed,
            onScan: controller.scan,
            onImport: controller.importFiles,
          ),
        )
      else ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: SegmentedButton<_LibraryTab>(
              segments: const [
                ButtonSegment(
                  value: _LibraryTab.songs,
                  label: Text('Songs'),
                  icon: Icon(Icons.music_note),
                ),
                ButtonSegment(
                  value: _LibraryTab.playlists,
                  label: Text('Playlists'),
                  icon: Icon(Icons.queue_music),
                ),
              ],
              selected: {_tab},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
          ),
        ),
        if (_tab == _LibraryTab.songs)
          ..._songSlivers(context, songs)
        else
          ..._playlistSlivers(context, playlists),
      ],
      const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xxl)),
    ];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AppContentWidth(
          child: DefaultTextStyle.merge(
            style: text.body,
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(pad, AppSpacing.md, pad, 0),
                  sliver: SliverMainAxisGroup(slivers: slivers),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _songSlivers(BuildContext context, SongListState songs) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final list = ref.read(songListControllerProvider.notifier);
    // Rebuilds on track change only (never on position ticks).
    final nowPlayingId = ref.watch(
      musicPlayerProvider.select((s) => s.currentTrack?.id),
    );
    final q = songs.query.trim();
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: TextField(
            controller: _search,
            onChanged: list.setQuery,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: 'Search songs',
              hintText: 'Title or artist',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: songs.query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        list.clearQuery();
                      },
                    ),
            ),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            children: [
              Text(
                q.isEmpty
                    ? _songs(songs.libraryTotal)
                    : '${songs.total} of ${_songs(songs.libraryTotal)}',
                style: text.labelLarge!.copyWith(color: t.textSecondary),
              ),
              Text(
                'Sorted by title',
                style: text.labelLarge!.copyWith(color: t.textSecondary),
              ),
            ],
          ),
        ),
      ),
      if (songs.unavailable > 0 && q.isEmpty)
        SliverToBoxAdapter(
          child: _Notice(
            tone: _Tone.warning,
            icon: Icons.warning_amber_rounded,
            message:
                '${_songs(songs.unavailable)} unavailable. They stay in your '
                'library and playlists and come back when the file returns.',
          ),
        ),
      if (songs.failed)
        SliverToBoxAdapter(
          child: AppErrorState(
            title: 'Couldn’t load songs',
            message: 'Your music files are not affected.',
            onRetry: list.reload,
          ),
        ),
      if (q.isNotEmpty && songs.loaded && !songs.loading && songs.total == 0)
        SliverToBoxAdapter(
          child: AppEmptyState(
            icon: Icons.search_off,
            title: 'No songs match “$q”',
            message: 'Search looks for the text in titles and artists.',
            actionLabel: 'Clear search',
            onAction: () {
              _search.clear();
              list.clearQuery();
            },
          ),
        ),
      SliverList.builder(
        itemCount: songs.items.length,
        itemBuilder: (context, i) {
          if (i >= songs.items.length - 20) unawaited(list.loadMore());
          final track = songs.items[i];
          return TrackRow(
            key: ValueKey(track.id),
            title: track.title,
            artist: track.artist,
            duration: durationOf(track),
            status: !track.isAvailable
                ? TrackRowStatus.unavailable
                : track.id == nowPlayingId
                ? TrackRowStatus.nowPlaying
                : TrackRowStatus.available,
            unavailableReason: track.isAvailable
                ? null
                : unavailableReason(track),
            onTap: () => _play(context, track, songs.query),
            onMore: () => _addToPlaylist(context, track),
          );
        },
      ),
    ];
  }

  List<Widget> _playlistSlivers(
    BuildContext context,
    AsyncValue<List<PlaylistSummary>> playlists,
  ) {
    final list = playlists.value ?? const <PlaylistSummary>[];
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppButton(
              label: 'New playlist',
              icon: Icons.add,
              variant: AppButtonVariant.secondary,
              onPressed: () => _newPlaylist(context),
            ),
          ),
        ),
      ),
      if (playlists.hasError && list.isEmpty)
        SliverToBoxAdapter(
          child: AppErrorState(
            title: 'Couldn’t load playlists',
            message: 'Your music files are not affected.',
            onRetry: () => ref.invalidate(playlistsProvider),
          ),
        )
      else if (playlists.hasValue && list.isEmpty)
        const SliverToBoxAdapter(
          child: AppEmptyState(
            icon: Icons.queue_music,
            title: 'No playlists yet',
            message:
                'Create a playlist, then add songs from your library. A '
                'playlist can be used as focus music on the Focus tab.',
          ),
        ),
      SliverList.builder(
        itemCount: list.length,
        itemBuilder: (context, i) => Padding(
          key: ValueKey(list[i].id),
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: _PlaylistRow(
            playlist: list[i],
            onOpen: () => context.go(AppRoutes.playlistDetail(list[i].id)),
          ),
        ),
      ),
    ];
  }

  /// Plays the displayed (searched, sorted) list from [track].
  Future<void> _play(BuildContext context, Track track, String query) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await ref
        .read(musicPlayerProvider.notifier)
        .playFromLibrary(trackId: track.id, query: query);
    if (result == PlayCommandResult.blocked) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Music is paused while a focus session is active.'),
        ),
      );
    }
  }

  Future<void> _addToPlaylist(BuildContext context, Track track) async {
    final messenger = ScaffoldMessenger.of(context);
    final message = await showAddToPlaylistSheet(context, ref, track);
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _newPlaylist(BuildContext context) async {
    String? id;
    final ok = await showPlaylistNameSheet(
      context,
      title: 'New playlist',
      confirmLabel: 'Create playlist',
      onSubmit: (name) async =>
          id = (await ref.read(playlistCommandsProvider).create(name)).id,
    );
    if (ok == true && id != null && context.mounted) {
      context.go(AppRoutes.playlistDetail(id!));
    }
  }
}

String _songs(int n) => n == 1 ? '1 song' : '$n songs';

class _Header extends StatelessWidget {
  const _Header({
    required this.showActions,
    required this.lib,
    required this.onScan,
    required this.onImport,
  });

  final bool showActions;
  final LibraryState lib;
  final Future<void> Function() onScan;
  final Future<void> Function() onImport;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        Semantics(header: true, child: Text('Music', style: text.pageTitle)),
        if (showActions)
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              if (lib.supportsScan)
                AppButton(
                  label: 'Refresh',
                  icon: Icons.refresh,
                  variant: AppButtonVariant.secondary,
                  onPressed: lib.busy ? null : onScan,
                ),
              if (lib.supportsImport)
                AppButton(
                  label: 'Import',
                  icon: Icons.file_open_outlined,
                  variant: AppButtonVariant.secondary,
                  loading: lib.importing,
                  onPressed: lib.busy ? null : onImport,
                ),
            ],
          ),
      ],
    );
  }
}

/// Scan / permission / import status. Cached songs stay visible below it.
class _StatusArea extends ConsumerWidget {
  const _StatusArea({required this.lib, required this.hasContent});

  final LibraryState lib;
  final bool hasContent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(libraryControllerProvider.notifier);
    final p = lib.progress;
    final notices = <Widget>[];

    if (lib.scan == ScanPhase.scanning) {
      notices.add(
        _Notice(
          tone: _Tone.info,
          icon: Icons.manage_search,
          title: lib.cancelling
              ? 'Stopping the scan…'
              : 'Looking for MP3s on this phone…',
          message:
              '${p.processed} found so far. Reading the system media index, '
              'including SD cards. Folders are not crawled.',
          progress: true,
          actions: [
            AppButton(
              label: lib.cancelling ? 'Cancelling…' : 'Cancel scan',
              variant: AppButtonVariant.secondary,
              onPressed: lib.cancelling ? null : controller.cancelScan,
            ),
          ],
        ),
      );
    } else if (lib.scan == ScanPhase.denied ||
        (hasContent &&
            lib.permission != null &&
            lib.permission != MediaPermission.granted &&
            lib.permission != MediaPermission.unsupported &&
            (lib.permissionRevoked || lib.scan != ScanPhase.idle))) {
      final permanent = lib.permission == MediaPermission.permanentlyDenied;
      notices.add(
        _Notice(
          tone: _Tone.error,
          icon: Icons.lock_outline,
          title: 'Music access is off',
          message:
              '${permanent ? 'Android will not ask again. Allow “Music and audio” in system settings to scan. ' : ''}'
              'The timer still works without music. Songs already in your '
              'library stay listed but can’t be checked until access is '
              'allowed. You can also import single files.',
          actions: [
            if (!permanent)
              AppButton(label: 'Try again', onPressed: controller.scan),
            AppButton(
              label: 'Open settings',
              variant: permanent
                  ? AppButtonVariant.primary
                  : AppButtonVariant.secondary,
              onPressed: controller.openAppSettings,
            ),
            if (lib.supportsImport)
              AppButton(
                label: 'Import files',
                variant: AppButtonVariant.secondary,
                onPressed: controller.importFiles,
              ),
          ],
        ),
      );
    } else if (lib.scan != ScanPhase.idle) {
      notices.add(_scanResult(lib, controller));
    }

    if (lib.importing) {
      notices.add(
        const _Notice(
          tone: _Tone.info,
          icon: Icons.file_open_outlined,
          title: 'Choose MP3 files in the system picker…',
          progress: true,
        ),
      );
    } else if (lib.importFailed) {
      notices.add(
        _Notice(
          tone: _Tone.error,
          icon: Icons.error_outline,
          message: 'Import didn’t finish. Your files were not changed.',
          onDismiss: controller.dismissImportResult,
        ),
      );
    } else if (lib.lastImport != null) {
      notices.add(_importResult(lib.lastImport!, controller));
    }

    if (notices.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final n in notices) ...[
            n,
            if (n != notices.last) const SizedBox(height: AppSpacing.xs),
          ],
        ],
      ),
    );
  }

  Widget _scanResult(LibraryState lib, LibraryController controller) {
    final p = lib.progress;
    final details = <String>[
      if (p.added > 0) '${p.added} new',
      if (p.restored > 0) '${p.restored} back',
      if (p.markedMissing > 0) '${p.markedMissing} no longer found',
    ];
    final extra = <String>[
      if (p.volumesNotAttached > 0)
        '${p.volumesNotAttached == 1 ? 'A storage device' : '${p.volumesNotAttached} storage devices'} '
            'from earlier scans is not connected; its songs were left unchanged.',
      if (p.flagged > 0)
        '${_songs(p.flagged)} changed in a way FocusFlow can’t verify and '
            'were marked unavailable instead of being replaced.',
      if (p.importsUnverified > 0)
        '${p.importsUnverified} imported ${p.importsUnverified == 1 ? 'file' : 'files'} '
            'couldn’t be checked right now.',
    ];
    return switch (lib.scan) {
      ScanPhase.completed => _Notice(
        tone: _Tone.success,
        icon: Icons.check_circle_outline,
        title: 'Scan finished',
        message: [
          '${_songs(p.processed)} found${details.isEmpty ? '' : ' (${details.join(', ')})'}.',
          ...extra,
        ].join(' '),
      ),
      ScanPhase.partial => _Notice(
        tone: _Tone.warning,
        icon: Icons.warning_amber_rounded,
        title: 'Scan partly finished',
        message: [
          'Some storage couldn’t be read completely. Songs found were '
              'saved; nothing was marked missing where the scan was '
              'incomplete.',
          ...extra,
        ].join(' '),
        actions: [AppButton(label: 'Try again', onPressed: controller.scan)],
      ),
      ScanPhase.cancelled => const _Notice(
        tone: _Tone.info,
        icon: Icons.info_outline,
        message:
            'Scan cancelled. Songs found so far were kept; nothing was '
            'marked missing.',
      ),
      ScanPhase.failed => _Notice(
        tone: _Tone.error,
        icon: Icons.error_outline,
        title: 'Scan didn’t finish',
        message:
            'Your library and music files were not changed. The timer '
            'still works.',
        actions: [AppButton(label: 'Try again', onPressed: controller.scan)],
      ),
      ScanPhase.idle ||
      ScanPhase.scanning ||
      ScanPhase.denied => const SizedBox.shrink(),
    };
  }

  Widget _importResult(ImportSummary s, LibraryController controller) {
    final parts = <String>[
      if (s.added > 0) '${_songs(s.added)} added',
      if (s.alreadyInLibrary > 0) '${s.alreadyInLibrary} already in library',
      if (s.notMp3 > 0) '${s.notMp3} not MP3',
      if (s.noDurableAccess > 0)
        '${s.noDurableAccess} without lasting access (the app providing '
            '${s.noDurableAccess == 1 ? 'it' : 'them'} doesn’t allow it)',
      if (s.unavailable > 0) '${s.unavailable} online-only or unavailable',
      if (s.failed > 0) '${s.failed} couldn’t be read',
    ];
    return _Notice(
      tone: s.rejected > 0 ? _Tone.warning : _Tone.success,
      icon: s.rejected > 0
          ? Icons.warning_amber_rounded
          : Icons.check_circle_outline,
      title: 'Import finished',
      message: parts.isEmpty
          ? 'Nothing was selected.'
          : '${parts.join(' · ')}.',
      onDismiss: controller.dismissImportResult,
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({
    required this.lib,
    required this.afterEmptyScan,
    required this.onScan,
    required this.onImport,
  });

  final LibraryState lib;
  final bool afterEmptyScan;
  final Future<void> Function() onScan;
  final Future<void> Function() onImport;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final title = afterEmptyScan
        ? 'No MP3s found'
        : !lib.supportsScan
        ? 'Music library isn’t available here'
        : 'Use music you already own';
    final copy = afterEmptyScan
        ? 'The system media index has no MP3 files FocusFlow can read. '
              'Files in app-private or unindexed folders aren’t listed. '
              'You can import files directly.'
        : !lib.supportsScan
        ? 'Scanning the music library is supported on Android in this '
              'version. The timer works without music.'
        : 'FocusFlow lists MP3 files from Android’s media index, including '
              'SD cards. When you tap Scan, Android asks for access to music '
              'and audio. Nothing is uploaded, copied or changed. You can also '
              'pick single files instead.';
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: AppCard(
        variant: AppCardVariant.hero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExcludeSemantics(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  width: AppSizes.iconTile + 8,
                  height: AppSizes.iconTile + 8,
                  decoration: BoxDecoration(
                    color: t.surfaceAlt,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(Icons.library_music, color: t.primary),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Semantics(
              header: true,
              child: Text(title, style: text.sectionHeading),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(copy, style: text.body.copyWith(color: t.textSecondary)),
            const SizedBox(height: AppSpacing.lg),
            if (lib.supportsScan)
              AppButton(
                label: afterEmptyScan ? 'Scan again' : 'Scan for music',
                icon: Icons.manage_search,
                size: AppButtonSize.large,
                expand: true,
                onPressed: lib.busy ? null : onScan,
              ),
            if (lib.supportsImport) ...[
              const SizedBox(height: AppSpacing.xs),
              AppButton(
                label: 'Import MP3 files',
                icon: Icons.file_open_outlined,
                variant: AppButtonVariant.secondary,
                expand: true,
                loading: lib.importing,
                onPressed: lib.busy ? null : onImport,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({required this.playlist, required this.onOpen});

  final PlaylistSummary playlist;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    final meta = playlistMeta(playlist);
    return AppCard(
      variant: AppCardVariant.standard,
      padding: EdgeInsets.zero,
      child: Semantics(
        button: true,
        label: 'Open playlist ${playlist.name}, $meta',
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: onOpen,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  ArtworkPlaceholder(title: playlist.name, size: 44),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          playlist.name,
                          style: text.bodyLarge!.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          meta,
                          style: text.bodyMedium!.copyWith(
                            color: t.textSecondary,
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
    );
  }
}

enum _Tone { info, success, warning, error }

/// Inline status card. Meaning is carried by the icon and the text, never
/// by colour alone; text always uses textPrimary/textSecondary.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.tone,
    required this.icon,
    this.title,
    this.message,
    this.actions = const [],
    this.progress = false,
    this.onDismiss,
  });

  final _Tone tone;
  final IconData icon;
  final String? title;
  final String? message;
  final List<Widget> actions;
  final bool progress;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    final accent = switch (tone) {
      _Tone.info => t.primary,
      _Tone.success => t.primary,
      _Tone.warning => t.warning,
      _Tone.error => t.error,
    };
    return Semantics(
      container: true,
      liveRegion: true,
      child: AppCard(
        variant: AppCardVariant.standard,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: accent),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title != null) Text(title!, style: text.titleMedium),
                      if (message != null)
                        Text(
                          message!,
                          style: text.bodyMedium!.copyWith(
                            color: title == null
                                ? t.textPrimary
                                : t.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                if (onDismiss != null)
                  AppIconButton(
                    icon: Icons.close,
                    label: 'Dismiss',
                    onPressed: onDismiss,
                  ),
              ],
            ),
            if (progress) ...[
              const SizedBox(height: AppSpacing.sm),
              AppProgressIndicator(semanticsLabel: title ?? 'In progress'),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: actions,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
