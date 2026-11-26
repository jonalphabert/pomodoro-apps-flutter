import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import 'app_button.dart';

/// One action in an [AppDialogContent].
class AppDialogAction<T> {
  const AppDialogAction({
    required this.label,
    required this.result,
    this.variant = AppButtonVariant.secondary,
  });

  final String label;

  /// Value the sheet/dialog completes with.
  final T result;
  final AppButtonVariant variant;
}

/// Shows [title]/[message] with [actions] as a modal bottom sheet in portrait
/// and as a centred dialog (max 460dp) in landscape, so it never covers the
/// clock edge to edge (v0.2 handoff). The safe action should be the filled
/// primary; a destructive action uses [AppButtonVariant.destructive].
///
/// Reduced motion: no slide/fade. Back / barrier tap dismisses with `null`
/// unless [dismissible] is false.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required String title,
  required List<AppDialogAction<T>> actions,
  String? message,
  Widget? body,
  bool dismissible = true,
}) {
  final size = MediaQuery.sizeOf(context);
  final landscape = size.width > size.height;
  final reduced = AppMotion.reduced(context);
  final content = AppDialogContent<T>(
    title: title,
    message: message,
    body: body,
    actions: actions,
  );

  if (!landscape) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: dismissible,
      enableDrag: dismissible,
      sheetAnimationStyle: reduced
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: AppMotion.sheet,
              reverseDuration: AppMotion.transition,
            ),
      builder: (_) => content,
    );
  }

  final t = FocusFlowTokens.of(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: t.scrim,
    transitionDuration: reduced ? Duration.zero : AppMotion.sheet,
    pageBuilder: (context, _, _) => SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSizes.dialogMaxWidth),
          child: Dialog(
            insetPadding: const EdgeInsets.all(AppSpacing.xl),
            child: content,
          ),
        ),
      ),
    ),
    transitionBuilder: (context, animation, _, child) => reduced
        ? child
        : FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: AppMotion.enter,
              reverseCurve: AppMotion.exit,
            ),
            child: child,
          ),
  );
}

/// Sheet/dialog body: title as the route name, scrollable content, actions
/// that wrap (stacked full-width at large text).
class AppDialogContent<T> extends StatelessWidget {
  const AppDialogContent({
    super.key,
    required this.title,
    required this.actions,
    this.message,
    this.body,
  });

  final String title;
  final String? message;
  final Widget? body;
  final List<AppDialogAction<T>> actions;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.xs,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: text.sectionHeading),
            ),
            if (message != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(message!, style: text.body.copyWith(color: t.textSecondary)),
            ],
            if (body != null) ...[const SizedBox(height: AppSpacing.md), body!],
            const SizedBox(height: AppSpacing.xl),
            for (final a in actions) ...[
              AppButton(
                label: a.label,
                variant: a.variant,
                expand: true,
                onPressed: () => Navigator.of(context).pop<T>(a.result),
              ),
              if (a != actions.last) const SizedBox(height: AppSpacing.xs),
            ],
          ],
        ),
      ),
    );
  }
}
