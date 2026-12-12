// App-wide composition root: the only place concrete infrastructure is
// wired. Tests override these providers (see test/helpers/).
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/audio/cue_player.dart';
import '../core/audio/just_audio_cue_player.dart';
import '../core/clock/clock.dart';
import '../core/clock/platform_session_clock.dart';
import '../core/database/app_database.dart';
import '../core/id/session_id.dart';
import '../core/logging/app_logger.dart';
import '../core/platform/dnd_port.dart';
import '../core/platform/keep_awake_port.dart';
import '../features/music/data/drift_playlist_repository.dart';
import '../features/music/data/drift_track_repository.dart';
import '../features/music/data/platform_media_library.dart';
import '../features/music/domain/focus_music.dart';
import '../features/music/domain/media_library_port.dart';
import '../features/music/domain/playback_state.dart';
import '../features/music/domain/playlist_repository.dart';
import '../features/music/domain/track_repository.dart';
import '../features/music/infrastructure/audio_service_bridge.dart';
import '../features/music/infrastructure/audio_session_focus.dart';
import '../features/music/infrastructure/just_audio_engine.dart';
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

/// Focus playback checkpoints (`session_effects.playback_snapshot_json`).
final playbackSnapshotRepositoryProvider = Provider<PlaybackSnapshotRepository>(
  (ref) => DriftSessionRepository(ref.watch(appDatabaseProvider)),
);

/// Committed cue events from the session coordinator. Phase 7: a relay the
/// app-scoped AudioCoordinator attaches to (lib/app/audio), so the session
/// coordinator never depends on the audio layer. Unattached events are
/// logged and dropped (visual warning only).
final cueSinkProvider = Provider<CueSink>(
  (ref) => CueRelay(LoggingCueSink(ref.watch(appLoggerProvider))),
);

// ---------------------------------------------------------------- Phase 7

/// The one short countdown cue player (preloaded bundled asset). Created
/// lazily by the AudioCoordinator on the first session, never at startup.
final cuePlayerProvider = Provider<CuePlayer>((ref) {
  final player = JustAudioCuePlayer();
  ref.onDispose(player.dispose);
  return player;
});

final sessionIdGeneratorProvider = Provider<String Function()>(
  (ref) => newUuidV4,
);

/// UUID v4 for app entities (tracks, playlists). Tests may override.
final entityIdGeneratorProvider = Provider<String Function()>(
  (ref) => newUuidV4,
);

/// UTC epoch milliseconds for persisted timestamps (not for timing).
final wallClockMsProvider = Provider<int Function()>(
  (ref) =>
      () => DateTime.now().millisecondsSinceEpoch,
);

/// Platform media access (Android adapter; explicit "unsupported" elsewhere).
/// Tests override it with a fake; nothing here runs at startup.
final mediaLibraryProvider = Provider<MediaLibraryPort>(
  (ref) => platformMediaLibrary(),
);

final trackRepositoryProvider = Provider<TrackRepository>(
  (ref) => DriftTrackRepository(
    ref.watch(appDatabaseProvider),
    newId: ref.watch(entityIdGeneratorProvider),
    nowMs: ref.watch(wallClockMsProvider),
  ),
);

final _driftPlaylistRepositoryProvider = Provider<DriftPlaylistRepository>(
  (ref) => DriftPlaylistRepository(
    ref.watch(appDatabaseProvider),
    newId: ref.watch(entityIdGeneratorProvider),
    nowMs: ref.watch(wallClockMsProvider),
  ),
);

final playlistRepositoryProvider = Provider<PlaylistRepository>(
  (ref) => ref.watch(_driftPlaylistRepositoryProvider),
);

/// Public music contract used by the Pomodoro setup at Start.
final focusMusicQueryProvider = Provider<FocusMusicQuery>(
  (ref) => ref.watch(_driftPlaylistRepositoryProvider),
);

// ---------------------------------------------------------------- Phase 6
// Standalone player infrastructure (docs/MUSIC_PLAYER.md). Each provider is
// read lazily by MusicPlayerController on first real media use, so nothing
// here runs at startup. Tests override them with fakes.

/// The one music decoder for the whole process.
final musicEngineProvider = Provider<MusicEngine>((ref) => JustAudioEngine());

/// The one audio-session/focus owner.
final audioFocusProvider = Provider<AudioFocusPort>(
  (ref) => AudioSessionFocus(),
);

/// OS media session bridge (notification, lock screen, headset).
final systemMediaProvider = Provider<SystemMediaPort>(
  (ref) => AudioServiceBridge(),
);

/// Shuffle randomness; tests inject a seeded [Random].
final playbackRandomProvider = Provider<Random>((ref) => Random());

// ------------------------------------------------------- Phase 8 focus mode

/// Android: owned automatic zen rule adapter; elsewhere unsupported
/// (iOS gets manual Focus guidance only).
final dndPortProvider = Provider<DndPort>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? PlatformDndPort()
      : const UnsupportedDndPort(),
);

/// Screen-on flag of the current Activity window (no CPU wake lock).
final keepAwakePortProvider = Provider<KeepAwakePort>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const PlatformKeepAwakePort()
      : const NoopKeepAwakePort(),
);

final dndEffectsRepositoryProvider = Provider<DndEffectsRepository>(
  (ref) => DriftSessionRepository(ref.watch(appDatabaseProvider)),
);
