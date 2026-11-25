// App-wide composition root: the only place concrete infrastructure is
// wired. Tests override these providers (see test/helpers/).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock/clock.dart';
import '../core/clock/platform_session_clock.dart';
import '../core/database/app_database.dart';
import '../core/id/session_id.dart';
import '../core/logging/app_logger.dart';
import '../features/pomodoro/application/cue_sink.dart';
import '../features/pomodoro/data/drift_session_repository.dart';
import '../features/pomodoro/domain/session_repository.dart';
import '../features/settings/data/drift_settings_repository.dart';
import '../features/settings/domain/settings_repository.dart';
import 'config/app_config.dart';

final appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);

final appLoggerProvider = Provider<AppLogger>((ref) => const AppLogger());

/// Single database lifecycle: opened lazily on first read, closed when the
/// ProviderScope is disposed. Not auto-dispose on purpose.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.onDevice();
  ref.onDispose(db.close);
  return db;
});

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => DriftSettingsRepository(ref.watch(appDatabaseProvider)),
);

/// One monotonic clock for the whole app (Android elapsedRealtime adapter,
/// Stopwatch fallback elsewhere). Tests override it with a fake.
final sessionClockProvider = Provider<SessionClock>(
  (ref) => PlatformSessionClock(logger: ref.watch(appLoggerProvider)),
);

/// The single logical scheduler used by the session coordinator.
final tickSchedulerProvider = Provider<TickScheduler>(
  (ref) => const TimerTickScheduler(),
);

final sessionRepositoryProvider = Provider<SessionRepository>(
  (ref) => DriftSessionRepository(ref.watch(appDatabaseProvider)),
);

/// Phase 4: cue events are logged only (no audio until Phase 7).
final cueSinkProvider = Provider<CueSink>(
  (ref) => LoggingCueSink(ref.watch(appLoggerProvider)),
);

final sessionIdGeneratorProvider = Provider<String Function()>(
  (ref) => newUuidV4,
);
