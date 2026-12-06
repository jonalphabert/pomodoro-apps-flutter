import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import '../../core/platform/orientation_port.dart';
import '../../features/music/presentation/widgets/connected_mini_player.dart';
import '../orientation/preferred_orientation.dart';

/// Portrait shell with the floating navigation bar from prototype v0.2
/// (inset 12dp, radius 28, raised elevation; HC: 2dp outline, no shadow).
/// Three destinations per Design_System.md §5; the v0.2 Progress tab waits
/// for PRD/Database_local approval of session history.
///
/// The mini-player sits in the same bottom column, above the bar.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final radius = BorderRadius.circular(AppRadius.hero);
    // Setup, Music and Settings prefer portrait on phones (Architecture §5).
    return PreferredOrientation(
      phone: OrientationPreference.portrait,
      child: Scaffold(
        body: navigationShell,
        bottomNavigationBar: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(
            AppSizes.navInset,
            0,
            AppSizes.navInset,
            AppSizes.navInset,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Phase 6: shown only while a standalone track is loaded.
              const ConnectedMiniPlayer(),
              _navBar(t, radius),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navBar(FocusFlowTokens t, BorderRadius radius) => DecoratedBox(
    decoration: BoxDecoration(
      color: t.surface,
      borderRadius: radius,
      border: Border.all(color: t.cardBorder, width: t.borderWidth),
      boxShadow: t.raisedShadow,
    ),
    child: Material(
      type: MaterialType.transparency,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (i) => navigationShell.goBranch(
          i,
          // Re-tapping the active tab returns to its root.
          initialLocation: i == navigationShell.currentIndex,
        ),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.timer_outlined),
            selectedIcon: Icon(Icons.timer),
            label: 'Focus',
          ),
          NavigationDestination(
            icon: Icon(Icons.library_music_outlined),
            selectedIcon: Icon(Icons.library_music),
            label: 'Music',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    ),
  );
}
