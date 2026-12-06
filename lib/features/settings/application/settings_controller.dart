import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../domain/app_settings.dart';

/// Owns the in-memory copy of persisted settings. Writes go through the
/// repository first; state changes only after a successful commit, so the
/// UI never shows a value that was not saved.
///
/// Changes are serialised: each one is applied to the result of the previous
/// one, so two quick edits of different fields (e.g. theme + keep-awake)
/// can never overwrite each other with a stale snapshot.
class SettingsController extends AsyncNotifier<AppSettings> {
  Future<void> _tail = Future<void>.value();

  @override
  Future<AppSettings> build() => ref.watch(settingsRepositoryProvider).load();

  Future<void> change(AppSettings Function(AppSettings current) change) {
    final run = _tail.then((_) => _apply(change));
    // Keep the queue alive after a failure; the caller still sees the error.
    _tail = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  /// Re-reads storage (serialised with pending changes). Used after a
  /// write elsewhere changed the row, e.g. a deleted focus playlist that
  /// the foreign key set to NULL.
  Future<void> reload() {
    final run = _tail.then((_) async {
      final fresh = await ref.read(settingsRepositoryProvider).load();
      if (ref.mounted) state = AsyncData(fresh);
    });
    _tail = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  Future<void> _apply(AppSettings Function(AppSettings current) change) async {
    final current = await future;
    final next = change(current);
    if (next == current) return;
    try {
      await ref.read(settingsRepositoryProvider).save(next);
    } catch (e) {
      ref.read(appLoggerProvider).warning('settings', 'save failed', e);
      rethrow; // caller shows the AppFailure.userMessage
    }
    if (ref.mounted) state = AsyncData(next);
  }
}

final settingsControllerProvider =
    AsyncNotifierProvider<SettingsController, AppSettings>(
      SettingsController.new,
    );
