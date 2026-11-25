import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/placeholder_view.dart';

/// Placeholder for the Music Library (Phase 5). No scan, no permission
/// request: media access is user-triggered and arrives with that phase.
class MusicLibraryScreen extends StatelessWidget {
  const MusicLibraryScreen({super.key});

  @override
  Widget build(BuildContext context) => const PlaceholderView(
    title: 'Music',
    message:
        'Your local music library arrives with the Local Music Library phase.',
  );
}
