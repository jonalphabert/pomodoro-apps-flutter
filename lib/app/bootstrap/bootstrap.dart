import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';

import '../../core/logging/app_logger.dart';
import '../app.dart';

/// main() → binding → error hooks → ProviderScope → (lazy) DB + settings →
/// shell. Heavy work is deferred to providers so the first frame (loading
/// state) is not blocked.
void bootstrap({List<Override> overrides = const []}) {
  WidgetsFlutterBinding.ensureInitialized();
  const logger = AppLogger();

  FlutterError.onError = (details) {
    logger.error(
      'flutter',
      details.exceptionAsString(),
      details.exception,
      details.stack,
    );
    if (kDebugMode) FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    logger.error('async', 'Uncaught asynchronous error', error, stack);
    return true;
  };
  if (kReleaseMode) {
    // Never show stack traces to users.
    ErrorWidget.builder = (_) =>
        const Material(child: Center(child: Text('Something went wrong.')));
  }

  runApp(
    ProviderScope(
      overrides: overrides,
      // Riverpod 3 retries failing providers by default; startup failures must
      // surface deterministically (error screen + explicit "Try again").
      retry: (retryCount, error) => null,
      child: const FocusFlowApp(),
    ),
  );
}
