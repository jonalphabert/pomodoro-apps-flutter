import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import 'app_button.dart';

/// Shared layout for empty / error states: icon tile, heading, message and an
/// optional action. Text wraps; nothing is truncated at large scales.
class _StateLayout extends StatelessWidget {
  const _StateLayout({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.message,
    this.action,
    this.liveRegion = false,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String message;
  final Widget? action;
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: liveRegion,
      container: true,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Container(
                width: AppSpacing.huge,
                height: AppSpacing.huge,
                decoration: BoxDecoration(
                  color: t.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(icon, color: iconColor),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Semantics(
              header: true,
              child: Text(title, style: text.sectionHeading),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(message, style: text.body.copyWith(color: t.textSecondary)),
            if (action != null) ...[
              const SizedBox(height: AppSpacing.lg),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Actionable empty state ("No songs yet" + Scan).
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => _StateLayout(
    icon: icon,
    iconColor: FocusFlowTokens.of(context).primary,
    title: title,
    message: message,
    action: actionLabel == null
        ? null
        : AppButton(label: actionLabel!, onPressed: onAction),
  );
}

/// User-facing failure with a retry. Only safe, fixed messages belong here
/// (`AppFailure.userMessage`), never exception text.
class AppErrorState extends StatelessWidget {
  const AppErrorState({
    super.key,
    required this.title,
    required this.message,
    this.retryLabel = 'Try again',
    this.onRetry,
    this.secondary,
  });

  final String title;
  final String message;
  final String retryLabel;
  final VoidCallback? onRetry;

  /// Optional extra action (e.g. "Open settings").
  final Widget? secondary;

  @override
  Widget build(BuildContext context) => _StateLayout(
    icon: Icons.error_outline,
    iconColor: FocusFlowTokens.of(context).error,
    title: title,
    message: message,
    liveRegion: true,
    action: onRetry == null && secondary == null
        ? null
        : Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              if (onRetry != null)
                AppButton(label: retryLabel, onPressed: onRetry),
              ?secondary,
            ],
          ),
  );
}

/// Indeterminate loading with an accessible label.
class AppLoadingState extends StatelessWidget {
  const AppLoadingState({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(semanticsLabel: label),
          const SizedBox(height: AppSpacing.sm),
          ExcludeSemantics(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: text.labelLarge!.copyWith(color: t.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Linear progress with an explicit accessible label/value. Determinate when
/// [value] is set. Colour defaults to primary; phase bars pass a phase token.
class AppProgressIndicator extends StatelessWidget {
  const AppProgressIndicator({
    super.key,
    required this.semanticsLabel,
    this.value,
    this.color,
    this.height = 6,
  });

  final String semanticsLabel;
  final double? value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final v = value?.clamp(0.0, 1.0);
    return Semantics(
      label: semanticsLabel,
      value: v == null ? null : '${(v * 100).round()}%',
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(height / 2),
          child: LinearProgressIndicator(
            value: v,
            minHeight: height,
            color: color ?? t.primary,
            backgroundColor: t.surfaceAlt,
          ),
        ),
      ),
    );
  }
}
