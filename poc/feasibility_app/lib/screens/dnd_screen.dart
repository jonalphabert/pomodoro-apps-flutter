// Experiment 10 — DND access, app-owned AutomaticZenRule, cleanup/reconcile.
import 'package:material_ui/material_ui.dart';

import '../platform/native_bridge.dart';
import '../poc_log.dart';
import '../widgets/log_view.dart';

class DndScreen extends StatefulWidget {
  const DndScreen({super.key});
  @override
  State<DndScreen> createState() => _DndScreenState();
}

class _DndScreenState extends State<DndScreen> {
  late final AppLifecycleListener _lifecycle;
  Map<Object?, Object?> _cap = const {};

  @override
  void initState() {
    super.initState();
    // Capability may change while the user is in system Settings.
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final c = await NativeDnd.capability();
      plog('dnd', 'capability $c');
      if (mounted) setState(() => _cap = c);
    } catch (e) {
      plog('dnd', 'capability failed: $e');
    }
  }

  Future<void> _run(
    String name,
    Future<Map<Object?, Object?>> Function() op,
  ) async {
    try {
      final r = await op();
      plog('dnd', '$name -> $r');
    } catch (e) {
      plog('dnd', '$name failed: $e');
    }
    await _refresh();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Exp 10 · Do Not Disturb')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SDK ${_cap['sdk']} · access granted: ${_cap['granted']}\n'
              'interruptionFilter: ${_cap['interruptionFilter']} · ownedRules: ${_cap['ownedRules']}\n'
              'storedRuleId: ${_cap['storedRuleId'] ?? '-'} · cleanupPending: ${_cap['cleanupPending']}\n'
              'mode: ${_cap['mode']}',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => NativeDnd.openAccessSettings(),
                  child: const Text('Open DND access'),
                ),
                FilledButton(
                  onPressed: () => _run('activate', NativeDnd.activate),
                  child: const Text('Activate rule'),
                ),
                OutlinedButton(
                  onPressed: () => _run('deactivate', NativeDnd.deactivate),
                  child: const Text('Deactivate'),
                ),
                OutlinedButton(
                  onPressed: () => _run('reconcile', NativeDnd.reconcile),
                  child: const Text('Reconcile'),
                ),
                OutlinedButton(
                  onPressed: () =>
                      _run('removeOwnedRules', NativeDnd.removeOwnedRules),
                  child: const Text('Remove owned rules'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Expanded(child: LogView(filter: ['dnd'])),
          ],
        ),
      ),
    );
  }
}
