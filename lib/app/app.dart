import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/design/design_system.dart';
import '../core/error/app_failure.dart';
import '../features/pomodoro/application/session_coordinator.dart';
import '../features/settings/application/settings_controller.dart';
import '../features/themes/application/theme_controller.dart';
import 'audio/audio_coordinator.dart';
import 'config/app_config.dart';
import 'focus/focus_mode_coordinator.dart';
import 'router/app_router.dart';

/// Startup readiness: opening settings implies the DB opened, migrated and
/// passed its foreign-key check. Nothing else (no media scan, no audio, no
/// permissions, no DND) runs at startup.
///
/// `read`, not `watch`: later settings saves must not re-run startup (that
/// would tear down the router and lose navigation state). Retry invalidates
/// both providers explicitly.
final appStartupProvider = FutureProvider<void>((ref) async {
  await ref.read(settingsControllerProvider.future);
  // Phase 7 audio arbitration (lib/app/audio): created before the restore
  // so ownership is reserved while a stored session is classified. It
  // creates no audio engine, cue player or focus request by itself.
  ref.read(audioCoordinatorProvider);
  // Phase 8 native focus effects (lib/app/focus): resolves stale owned DND
  // obligations first; never activates anything on its own.
  ref.read(focusModeProvider);
  // Classify a stored session before the router exists, so the first route
  // is already correct (recovery cannot be bypassed). Never throws: read
  // failures become a recoverable state.
  await ref.read(sessionCoordinatorProvider.notifier).restore();
});

class FocusFlowApp extends ConsumerWidget {
  const FocusFlowApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final startup = ref.watch(appStartupProvider);

    if (!startup.hasValue) {
      // The saved theme is unknown until settings load. Follow the platform
      // brightness so a dark-theme user does not get a bright flash, and
      // render no app content until the saved theme is applied.
      final platformDark =
          (MediaQuery.maybePlatformBrightnessOf(context) ?? Brightness.light) ==
          Brightness.dark;
      final fallback = platformDark ? ThemeRegistry.dark : ThemeRegistry.light;
      return _StartupFrame(
        definition: fallback,
        child: startup.hasError
            ? _StartupError(
                message: AppFailure.from(
                  startup.error!,
                  fallback: FailureKind.database,
                ).userMessage,
                onRetry: () {
                  ref.invalidate(settingsControllerProvider);
                  ref.invalidate(appStartupProvider);
                },
              )
            : const Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Loading FocusFlow',
                ),
              ),
      );
    }

    // Only the theme changes on a switch: ProviderScope, router, database and
    // future timer/audio coordinators live above MaterialApp and are untouched.
    final definition = ref.watch(activeThemeProvider);
    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: definition.themeData,
      // Instant switch: lerping ThemeData would rebuild the whole tree every
      // frame for the duration; an instant swap is one rebuild.
      themeAnimationDuration: Duration.zero,
      routerConfig: ref.watch(appRouterProvider),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: systemOverlayStyleFor(definition.tokens),
        child: SessionLifecycleObserver(
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}

/// Forwards foreground transitions to the session coordinator so it can
/// re-anchor the clock and catch up. Delivery of lifecycle callbacks is not
/// assumed: every tick reconciles from the deadline anyway.
class SessionLifecycleObserver extends ConsumerStatefulWidget {
  const SessionLifecycleObserver({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<SessionLifecycleObserver> createState() =>
      _SessionLifecycleObserverState();
}

class _SessionLifecycleObserverState
    extends ConsumerState<SessionLifecycleObserver> {
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onResume: () =>
          ref.read(sessionCoordinatorProvider.notifier).onAppResumed(),
      // Phase 8: the single lifecycle source for native focus effects.
      onStateChange: (s) => ref.read(focusModeProvider.notifier).onLifecycle(s),
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _StartupFrame extends StatelessWidget {
  const _StartupFrame({required this.definition, required this.child});
  final AppThemeDefinition definition;
  final Widget child;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: AppConfig.appName,
    debugShowCheckedModeBanner: false,
    theme: definition.themeData,
    home: AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemOverlayStyleFor(definition.tokens),
      child: Scaffold(body: SafeArea(child: child)),
    ),
  );
}

class _StartupError extends StatelessWidget {
  const _StartupError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = FocusFlowTokens.of(context);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'FocusFlow could not start',
              style: text.sectionHeading,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(message, style: text.body.copyWith(color: t.textSecondary)),
          const SizedBox(height: AppSpacing.xl),
          FilledButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}
