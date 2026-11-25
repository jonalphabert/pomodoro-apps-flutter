import 'package:material_ui/material_ui.dart';

import '../poc_tokens.dart';
import '../widgets/log_view.dart';
import 'dnd_screen.dart';
import 'media_audio_screen.dart';
import 'orientation_screen.dart';
import 'timer_lifecycle_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tk = PocTokens.of(context);
    Widget item(String title, String sub, IconData icon, WidgetBuilder b) =>
        Card(
          child: ListTile(
            minTileHeight: 64,
            leading: Icon(icon, color: tk.primary),
            title: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(sub),
            onTap: () =>
                Navigator.of(context).push(MaterialPageRoute(builder: b)),
          ),
        );
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'FocusFlow feasibility',
              style: TextStyle(
                fontSize: 28,
                height: 34 / 28,
                fontWeight: FontWeight.w600,
                color: tk.textPrimary,
              ),
            ),
            Text(
              'Phase 1 proof-of-concept · not the product UI',
              style: TextStyle(fontSize: 16, color: tk.textSecondary),
            ),
            const SizedBox(height: 16),
            item(
              'Exp 7–8 · Media & audio',
              'MediaStore scan, MP3 playback, cue priority, interruptions',
              Icons.library_music,
              (_) => const MediaAudioScreen(),
            ),
            item(
              'Exp 9 · Timer & lifecycle',
              'Monotonic deadline timer across background/lock',
              Icons.timer,
              (_) => const TimerLifecycleScreen(),
            ),
            item(
              'Exp 10 · Do Not Disturb',
              'Access, app-owned rule, cleanup & reconcile',
              Icons.do_not_disturb_on,
              (_) => const DndScreen(),
            ),
            item(
              'Exp 11 · Orientation',
              'Portrait setup → landscape desk clock → restore',
              Icons.screen_rotation,
              (_) => const OrientationScreen(),
            ),
            const SizedBox(height: 16),
            const SizedBox(height: 280, child: LogView()),
          ],
        ),
      ),
    );
  }
}
