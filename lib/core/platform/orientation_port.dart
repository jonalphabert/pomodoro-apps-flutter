import 'package:flutter/services.dart';

/// Route-level orientation preference (Architecture.md §5). A *preference*:
/// Android 16+ ignores it on large screens and multi-window, so every
/// screen keeps an adaptive layout for any orientation.
enum OrientationPreference { portrait, landscape, any }

abstract interface class OrientationPort {
  Future<void> apply(OrientationPreference preference);
}

/// `SystemChrome.setPreferredOrientations`; an empty list restores the
/// platform default (no app preference).
class SystemOrientationPort implements OrientationPort {
  const SystemOrientationPort();

  @override
  Future<void> apply(OrientationPreference preference) =>
      SystemChrome.setPreferredOrientations(switch (preference) {
        OrientationPreference.portrait => const [DeviceOrientation.portraitUp],
        OrientationPreference.landscape => const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ],
        OrientationPreference.any => const [],
      });
}
