import 'package:material_ui/material_ui.dart';

import '../../../../core/design/design_system.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_card.dart';

/// Visual skeleton of the Active Focus screen (Design_System §5, v0.2):
/// no bottom navigation, safe-area aware, countdown dominant.
///
/// Modes come from the real constraints ([AppLayout.activeModeFor]):
/// * landscape: phase + music on top, clock plate centred, info + controls
///   in one bottom row;
/// * split (>= 1000dp): clock plate left (60%), 340dp control column right;
/// * portrait fallback: stacked and scrollable, controls always reachable.
///
/// Slots are plain widgets so features compose it without importing each
/// other (the music status comes from the music feature via the app layer).
/// Orientation locking is not done here (Phase 4/8 native integration).
class ActiveSessionLayout extends StatelessWidget {
  const ActiveSessionLayout({
    super.key,
    required this.phase,
    required this.clock,
    required this.progress,
    required this.info,
    required this.controls,
    this.musicStatus,
  });

  final Widget phase;
  final Widget clock;
  final Widget progress;

  /// "Cycle 2 of 4 · Next: Break 5 min" etc.
  final Widget info;
  final Widget controls;
  final Widget? musicStatus;

  /// Text scale above which short landscape screens use the side column.
  static const largeTextThreshold = 1.3;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, c) {
          final size = Size(c.maxWidth, c.maxHeight);
          final pad = AppLayout.horizontalPaddingFor(size);
          final scale = MediaQuery.textScalerOf(context).scale(1);
          return switch (AppLayout.activeModeFor(size)) {
            // Large text on a short landscape screen: the single bottom row
            // cannot fit, so use a scrollable side column instead (clock
            // stays dominant, controls stay reachable).
            ActiveLayoutMode.landscape
                when scale > largeTextThreshold || size.height < 300 =>
              _side(pad, (size.width * 0.42).clamp(220, 340).toDouble()),
            ActiveLayoutMode.landscape => _landscape(pad),
            ActiveLayoutMode.split => _side(pad, 340),
            ActiveLayoutMode.portrait => _portrait(pad),
          };
        },
      ),
    );
  }

  Widget _plate({required Widget clock}) => DeskClockPlate(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: clock),
        const SizedBox(height: AppSpacing.xs),
        progress,
      ],
    ),
  );

  Widget _landscape(double pad) => Padding(
    padding: EdgeInsets.fromLTRB(pad, AppSpacing.sm, pad, AppSpacing.sm),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Align(alignment: Alignment.centerLeft, child: phase),
            ),
            if (musicStatus != null)
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: musicStatus,
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Expanded(child: _plate(clock: clock)),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(child: info),
            const SizedBox(width: AppSpacing.md),
            controls,
          ],
        ),
      ],
    ),
  );

  /// Clock plate left, control column right. The column fills the height
  /// (controls at the bottom) and scrolls only when its content is taller.
  Widget _side(double pad, double sideWidth) => Padding(
    padding: EdgeInsets.all(pad),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _plate(clock: clock)),
        const SizedBox(width: AppSpacing.xl),
        SizedBox(
          width: sideWidth,
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    phase,
                    const SizedBox(height: AppSpacing.md),
                    info,
                    const Spacer(),
                    const SizedBox(height: AppSpacing.md),
                    if (musicStatus != null) ...[
                      musicStatus!,
                      const SizedBox(height: AppSpacing.md),
                    ],
                    controls,
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _portrait(double pad) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(pad, AppSpacing.md, pad, AppSpacing.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(alignment: Alignment.centerLeft, child: phase),
        const SizedBox(height: AppSpacing.md),
        _plate(clock: clock),
        const SizedBox(height: AppSpacing.md),
        info,
        const SizedBox(height: AppSpacing.lg),
        controls,
        if (musicStatus != null) ...[
          const SizedBox(height: AppSpacing.md),
          musicStatus!,
        ],
      ],
    ),
  );
}

/// The raised "desk clock" plate behind the countdown (radius 28, raised
/// elevation; HC: no shadow, 2dp outline).
class DeskClockPlate extends StatelessWidget {
  const DeskClockPlate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AppCard(
    variant: AppCardVariant.raised,
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.sm,
      AppSpacing.lg,
      AppSpacing.md,
    ),
    child: Center(child: child),
  );
}

/// Pause/Resume (primary) and Stop (destructive, opens a confirmation in
/// Phase 4). Stable size between states so controls never jump.
class SessionControls extends StatelessWidget {
  const SessionControls({
    super.key,
    required this.paused,
    required this.onPauseResume,
    required this.onStop,
  });

  final bool paused;
  final VoidCallback? onPauseResume;
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.xs,
    runSpacing: AppSpacing.xs,
    alignment: WrapAlignment.end,
    children: [
      AppButton(
        label: paused ? 'Resume' : 'Pause',
        icon: paused ? Icons.play_arrow : Icons.pause,
        size: AppButtonSize.large,
        onPressed: onPauseResume,
      ),
      AppButton(
        label: 'Stop',
        icon: Icons.stop,
        size: AppButtonSize.large,
        variant: AppButtonVariant.destructive,
        onPressed: onStop,
      ),
    ],
  );
}
