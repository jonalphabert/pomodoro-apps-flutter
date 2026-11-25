/// Centralised route paths. Shell tabs follow Design_System.md §5
/// (Focus / Music / Settings). The prototype-v0.2 Progress tab is not added
/// until PRD/Database_local approve session history (see CLAUDE.md).
abstract final class AppRoutes {
  static const focus = '/focus';
  static const music = '/music';
  static const settings = '/settings';

  // Future boundaries (placeholders only in Phase 2).
  static const session = '/session'; // Active Focus: outside the shell, no nav
  static const player = '/player'; // Full player: pushed above the shell
  static const playlistDetailPattern = '/music/playlists/:playlistId';
  static const themes = '/settings/themes';

  /// Developer-only component gallery; registered only outside release.
  static const devGallery = '/dev/gallery';

  static String playlistDetail(String id) => '/music/playlists/$id';

  /// Playlist IDs are UUID text (Database_local.md §1).
  static final _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static bool isValidId(String? id) => id != null && _uuid.hasMatch(id);
}
