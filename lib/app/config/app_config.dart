import 'package:flutter/foundation.dart';

enum BuildMode { debug, profile, release }

/// Immutable build/runtime configuration. No secrets, no endpoints (MVP has
/// no backend). Created once by `appConfigProvider`.
class AppConfig {
  const AppConfig({required this.buildMode});

  factory AppConfig.fromEnvironment() => const AppConfig(
    buildMode: kReleaseMode
        ? BuildMode.release
        : kProfileMode
        ? BuildMode.profile
        : BuildMode.debug,
  );

  static const appName = 'FocusFlow';

  final BuildMode buildMode;

  bool get isRelease => buildMode == BuildMode.release;
}
