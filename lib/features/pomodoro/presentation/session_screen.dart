import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/orientation/preferred_orientation.dart';
import '../../../core/platform/orientation_port.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_dialog.dart';
import '../application/session_coordinator.dart';
import '../application/session_state.dart';
import 'active_session_view.dart';
import 'recovery_completion_views.dart';

/// `/session`: outside the shell, no bottom navigation. Reached only through
/// the route guard while a session exists (active, recovery, completion).
///
/// Orientation: landscape preferred while a session is live, portrait for
/// the recovery and completion decisions; restored by disposal.
class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key, this.musicStatus});

  /// Active-screen music line (app layer, Phase 7); null in isolation.
  final Widget? musicStatus;

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends ConsumerState<SessionScreen> {
  bool _stopDialogOpen = false;

  Future<void> _confirmStop() async {
    if (_stopDialogOpen) return;
    final s = ref.read(sessionCoordinatorProvider);
    if (s.kind != SessionViewKind.active) return;
    _stopDialogOpen = true;
    // The timer keeps running while the dialog is open (PRD §4).
    final end = await showAppSheet<bool>(
      context: context,
      title: 'End this session?',
      message:
          'The timer keeps running while you decide. Ending stops this '
          'session and returns to setup.',
      actions: const [
        AppDialogAction(
          label: 'Keep going',
          result: false,
          variant: AppButtonVariant.primary,
        ),
        AppDialogAction(
          label: 'End session',
          result: true,
          variant: AppButtonVariant.destructive,
        ),
      ],
    );
    _stopDialogOpen = false;
    if (end == true && mounted) {
      await ref.read(sessionCoordinatorProvider.notifier).stop();
    }
  }

  void _onBack() {
    switch (ref.read(sessionCoordinatorProvider).kind) {
      case SessionViewKind.active:
        _confirmStop();
      case SessionViewKind.completed:
        ref.read(sessionCoordinatorProvider.notifier).acknowledgeCompletion();
      case SessionViewKind.recovery ||
          SessionViewKind.idle ||
          SessionViewKind.loading:
        // Recovery needs an explicit choice; the guard handles the rest.
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Completion (or any exit) while the Stop dialog is open: close it so
    // the result shows exactly once.
    ref.listen<SessionViewKind>(
      sessionCoordinatorProvider.select((s) => s.kind),
      (_, kind) {
        if (kind != SessionViewKind.active && _stopDialogOpen) {
          _stopDialogOpen = false;
          Navigator.of(context).pop();
        }
      },
    );
    final kind = ref.watch(sessionCoordinatorProvider.select((s) => s.kind));
    final body = switch (kind) {
      SessionViewKind.active => ActiveSessionView(
        onStop: _confirmStop,
        musicStatus: widget.musicStatus,
      ),
      SessionViewKind.recovery => const RecoveryView(),
      SessionViewKind.completed => const CompletionView(),
      SessionViewKind.idle ||
      SessionViewKind.loading => const SizedBox.shrink(),
    };
    return PreferredOrientation(
      phone: kind == SessionViewKind.active
          ? OrientationPreference.landscape
          : OrientationPreference.portrait,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _onBack();
        },
        child: Scaffold(body: body),
      ),
    );
  }
}
