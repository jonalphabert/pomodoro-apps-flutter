// FocusFlow Phase 1 feasibility POC. Isolated proof-of-concept code; it is
// NOT the production app structure (see Architecture.md §2 for that).
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'engine/mono_clock.dart';
import 'poc_log.dart';
import 'poc_tokens.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Setup/music/settings are portrait-preferred (Architecture §5).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await MonoClock.instance.resync('launch');
  plog('app', 'launch');
  runApp(const PocApp());
}

class PocApp extends StatelessWidget {
  const PocApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FocusFlow POC',
      debugShowCheckedModeBanner: false,
      theme: PocTokens.light.toTheme(Brightness.light),
      darkTheme: PocTokens.dark.toTheme(Brightness.dark),
      home: const HomeScreen(),
    );
  }
}
