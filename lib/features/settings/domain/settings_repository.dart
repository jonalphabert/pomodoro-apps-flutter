import 'app_settings.dart';

/// Persistence contract for the settings singleton. Implementations throw
/// `AppFailure` (validation/database) rather than raw driver exceptions.
abstract interface class SettingsRepository {
  Future<AppSettings> load();
  Future<void> save(AppSettings settings);
}
