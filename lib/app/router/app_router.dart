import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/music/presentation/music_library_screen.dart';
import '../../features/music/presentation/player_screen.dart';
import '../../features/music/presentation/playlist_detail_screen.dart';
import '../../features/pomodoro/application/session_coordinator.dart';
import '../../features/pomodoro/presentation/focus_setup_screen.dart';
import '../../features/pomodoro/presentation/session_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/themes/presentation/theme_selection_screen.dart';
import '../../shared/widgets/placeholder_view.dart';
import '../audio/session_music_line.dart';
import '../dev/component_gallery_screen.dart';
import '../focus/focus_mode_widgets.dart';
import 'app_routes.dart';
import 'app_shell.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  // The router is created once; only this listenable changes, so session
  // state never rebuilds the router (navigation state is kept).
  final sessionOpen = ValueNotifier<bool>(
    ref.read(sessionCoordinatorProvider).hasSession,
  );
  ref.listen<bool>(
    sessionCoordinatorProvider.select((s) => s.hasSession),
    (_, open) => sessionOpen.value = open,
  );
  final router = buildRouter(sessionOpen: sessionOpen);
  ref.onDispose(() {
    router.dispose();
    sessionOpen.dispose();
  });
  return router;
});

/// Exposed for tests (custom initial location). Developer routes exist only
/// outside release builds ([kReleaseMode] is a compile-time constant).
GoRouter buildRouter({
  String initialLocation = AppRoutes.focus,
  bool includeDevRoutes = !kReleaseMode,
  ValueListenable<bool>? sessionOpen,
}) => GoRouter(
  initialLocation: initialLocation,
  refreshListenable: sessionOpen,
  // Route guard: while a session exists (active, recovery, completion) only
  // /session is reachable; without one, /session is not. Start therefore
  // navigates only after the durable commit, recovery cannot be bypassed
  // and no duplicate session route can be pushed.
  redirect: sessionOpen == null
      ? null
      : (context, state) {
          final atSession = state.matchedLocation == AppRoutes.session;
          if (sessionOpen.value && !atSession) return AppRoutes.session;
          if (!sessionOpen.value && atSession) return AppRoutes.focus;
          return null;
        },
  errorBuilder: (context, state) => const PlaceholderView(
    title: 'Page not found',
    message: 'This page does not exist.',
    showHomeAction: true,
  ),
  routes: [
    // IndexedStack keeps each tab's state when switching tabs.
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(navigationShell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.focus,
              builder: (_, _) => const FocusSetupScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.music,
              builder: (_, _) => const MusicLibraryScreen(),
              routes: [
                GoRoute(
                  path: 'playlists/:playlistId',
                  builder: (context, state) {
                    final id = state.pathParameters['playlistId'];
                    if (!AppRoutes.isValidId(id)) {
                      return const PlaceholderView(
                        title: 'Playlist not found',
                        message: 'This playlist link is not valid.',
                        showHomeAction: true,
                      );
                    }
                    return PlaylistDetailScreen(playlistId: id!);
                  },
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.settings,
              builder: (_, _) => const SettingsScreen(
                focusModeSection: FocusModeSettingsSection(),
              ),
              routes: [
                GoRoute(
                  path: 'themes',
                  builder: (_, _) => const ThemeSelectionScreen(),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    // Outside the shell: no bottom navigation (PRD §4).
    GoRoute(
      path: AppRoutes.session,
      builder: (_, _) => const SessionScreen(
        musicStatus: SessionStatusSlot(music: SessionMusicLine()),
      ),
    ),
    if (includeDevRoutes)
      GoRoute(
        path: AppRoutes.devGallery,
        builder: (_, _) => const ComponentGalleryScreen(),
      ),
    // Full player: pushed above the shell; back returns without stopping.
    GoRoute(path: AppRoutes.player, builder: (_, _) => const PlayerScreen()),
  ],
);
