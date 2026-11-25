import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/app_routes.dart';
import '../../core/design/design_system.dart';

/// Minimal placeholder for routes whose feature arrives in a later phase.
class PlaceholderView extends StatelessWidget {
  const PlaceholderView({
    super.key,
    required this.title,
    required this.message,
    this.showHomeAction = false,
    this.children = const [],
  });

  final String title;
  final String message;
  final bool showHomeAction;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = FocusFlowTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: AppContentWidth(
          child: ListView(
            padding: AppLayout.screenPadding(context),
            children: [
              Semantics(
                header: true,
                child: Text(title, style: text.pageTitle),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(message, style: text.body.copyWith(color: t.textSecondary)),
              ...children,
              if (showHomeAction) ...[
                const SizedBox(height: AppSpacing.xl),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    onPressed: () => context.go(AppRoutes.focus),
                    child: const Text('Back to Focus'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
