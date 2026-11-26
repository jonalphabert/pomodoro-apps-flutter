import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/design/theme/theme_registry.dart';
import '../../../core/error/app_failure.dart';
import '../../settings/application/settings_controller.dart';

/// What the app renders and how the last selection went.
@immutable
class ThemeSelection {
  const ThemeSelection({
    required this.themeId,
    this.storedIdUnavailable = false,
    this.saving = false,
    this.saveFailure,
  });

  /// Always a registry ID (never an unknown one).
  final String themeId;

  /// The stored ID is not available in this app version, so Light is shown.
  final bool storedIdUnavailable;

  /// A selection is applied on screen but not yet committed.
  final bool saving;

  /// Set when the latest selection could not be saved; the theme has been
  /// reverted to the last successfully stored one.
  final AppFailure? saveFailure;

  @override
  bool operator ==(Object other) =>
      other is ThemeSelection &&
      other.themeId == themeId &&
      other.storedIdUnavailable == storedIdUnavailable &&
      other.saving == saving &&
      other.saveFailure == saveFailure;

  @override
  int get hashCode =>
      Object.hash(themeId, storedIdUnavailable, saving, saveFailure);
}

/// Persisted theme ID (raw, may be unknown). Narrow selector so theme
/// consumers ignore every other settings change.
final storedThemeIdProvider = Provider<String?>(
  (ref) =>
      ref.watch(settingsControllerProvider.select((s) => s.value?.themeId)),
);

/// Theme Selection UI → ThemeController → ThemeRegistry → ThemeData, and
/// ThemeController → SettingsController → SettingsRepository → Drift.
///
/// * Selection applies immediately (optimistic), then persists.
/// * Rapid selections coalesce: at most one save is in flight, and only the
///   newest pending selection is written after it.
/// * A failed save never overwrites a newer selection; if it was the newest,
///   the theme reverts to the last stored value and [ThemeSelection.saveFailure]
///   is set for the UI.
/// * Does not own or recreate any service: only `ThemeData` changes.
class ThemeController extends Notifier<ThemeSelection> {
  Future<void>? _drain;
  String? _queued;

  @override
  ThemeSelection build() {
    // Follow external changes of the stored value (startup load, a future
    // "reset settings") unless one of our own saves is in flight.
    ref.listen<String?>(storedThemeIdProvider, (_, next) {
      if (_drain == null) state = _fromStored(next);
    });
    return _fromStored(ref.read(storedThemeIdProvider));
  }

  static ThemeSelection _fromStored(String? stored) => ThemeSelection(
    themeId: ThemeRegistry.resolve(stored).id,
    storedIdUnavailable: stored != null && !ThemeRegistry.isKnown(stored),
  );

  /// Applies [id] now and persists it. Completes when every queued save has
  /// settled; never throws for persistence errors (see [ThemeSelection]).
  Future<void> select(String id) {
    if (!ThemeRegistry.isKnown(id)) {
      throw ArgumentError.value(id, 'id', 'Unknown theme');
    }
    state = ThemeSelection(themeId: id, saving: true);
    _queued = id;
    return _drain ??= _run();
  }

  /// Clears a reported failure once the UI has shown it.
  void acknowledgeFailure() {
    if (state.saveFailure != null) {
      state = ThemeSelection(
        themeId: state.themeId,
        storedIdUnavailable: state.storedIdUnavailable,
        saving: state.saving,
      );
    }
  }

  Future<void> _run() async {
    try {
      while (_queued != null) {
        final target = _queued!;
        _queued = null;
        try {
          await ref
              .read(settingsControllerProvider.notifier)
              .change((s) => s.copyWith(themeId: target));
        } catch (e) {
          ref.read(appLoggerProvider).warning('theme', 'save failed', e);
          // A newer selection is queued: it wins, ignore this failure.
          if (_queued == null && ref.mounted) {
            final stored = _fromStored(ref.read(storedThemeIdProvider));
            state = ThemeSelection(
              themeId: stored.themeId,
              storedIdUnavailable: stored.storedIdUnavailable,
              saveFailure: AppFailure.from(e, fallback: FailureKind.database),
            );
          }
        }
      }
    } finally {
      _drain = null;
      if (ref.mounted && state.saving) {
        state = ThemeSelection(themeId: state.themeId);
      }
    }
  }
}

final themeControllerProvider =
    NotifierProvider<ThemeController, ThemeSelection>(ThemeController.new);

/// The definition to render. Rebuilds only when the theme ID changes.
final activeThemeProvider = Provider<AppThemeDefinition>(
  (ref) => ThemeRegistry.resolve(
    ref.watch(themeControllerProvider.select((s) => s.themeId)),
  ),
);
