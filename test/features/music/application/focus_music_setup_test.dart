import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/features/music/application/playlist_controllers.dart';
import 'package:focusflow/features/music/domain/focus_music.dart';
import 'package:focusflow/features/music/domain/track.dart';
import 'package:focusflow/features/pomodoro/application/session_coordinator.dart';
import 'package:focusflow/features/pomodoro/application/setup_controller.dart';
import 'package:focusflow/features/pomodoro/domain/session_config.dart';
import 'package:focusflow/features/settings/application/settings_controller.dart';

import '../../../helpers/fake_media_library.dart';
import '../../../helpers/music_fixtures.dart';
import '../../../helpers/session_harness.dart';
import '../../../helpers/test_database.dart';

class _FailingQuery implements FocusMusicQuery {
  @override
  Future<FocusMusicSnapshot> snapshotFor(String? playlistId) async =>
      throw StateError('db read failed');
}

/// Timer integration (Phase 5): the optional focus playlist is captured in
/// the immutable session snapshot; any music problem starts timer-only.
void main() {
  late AppDatabase db;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<SessionHarness> harness({bool failingQuery = false}) async {
    final h = SessionHarness(
      db: db,
      extra: [
        mediaLibraryProvider.overrideWithValue(FakeMediaLibrary()),
        if (failingQuery)
          focusMusicQueryProvider.overrideWithValue(_FailingQuery()),
      ],
    );
    addTearDown(h.kill);
    await h.container.read(settingsControllerProvider.future);
    await h.restore();
    return h;
  }

  Future<List<String>> seedTracks(SessionHarness h, int n) async {
    final tracks = h.container.read(trackRepositoryProvider);
    await tracks.upsertBatch([for (var i = 0; i < n; i++) msCandidate(i)]);
    return [for (final t in await tracks.page()) t.id];
  }

  Future<SessionConfig> startFromSetup(SessionHarness h) async {
    expect(
      await h.container.read(setupControllerProvider.notifier).start(),
      StartOutcome.started,
    );
    await h.scheduler.settle();
    return h.state.snapshot!.config;
  }

  test('no playlist selected: timer-only snapshot', () async {
    final h = await harness();
    final c = await startFromSetup(h);
    expect(c.playlistId, isNull);
    expect(c.trackIds, isEmpty);
  });

  test('selected playlist: ordered track IDs are snapshotted', () async {
    final h = await harness();
    final ids = await seedTracks(h, 3);
    final cmd = h.container.read(playlistCommandsProvider);
    final p = await cmd.create('Deep work');
    await cmd.addTracks(p.id, [ids[2], ids[0], ids[1]]);
    await cmd.selectFocusPlaylist(p.id);

    final c = await startFromSetup(h);
    expect(c.playlistId, p.id);
    expect(c.trackIds, [ids[2], ids[0], ids[1]]);

    // Immutable: editing the playlist after Start does not touch the
    // running session's snapshot.
    await cmd.removeTrack(p.id, ids[0]);
    expect(h.state.snapshot!.config.trackIds, [ids[2], ids[0], ids[1]]);
  });

  test('empty playlist starts timer-only', () async {
    final h = await harness();
    final cmd = h.container.read(playlistCommandsProvider);
    final p = await cmd.create('Empty');
    await cmd.selectFocusPlaylist(p.id);
    final status = await h.container.read(focusMusicStatusProvider.future);
    expect(status.kind, FocusMusicKind.empty);
    final c = await startFromSetup(h);
    expect(c.playlistId, isNull);
    expect(c.trackIds, isEmpty);
  });

  test('playlist with no available songs starts timer-only', () async {
    final h = await harness();
    final ids = await seedTracks(h, 2);
    final cmd = h.container.read(playlistCommandsProvider);
    final p = await cmd.create('Gone');
    await cmd.addTracks(p.id, ids);
    await h.container.read(trackRepositoryProvider).setAvailability({
      for (final id in ids) id: TrackAvailability.missing,
    });
    await cmd.selectFocusPlaylist(p.id);
    final c = await startFromSetup(h);
    expect(c.playlistId, isNull);
    expect(c.trackIds, isEmpty);
  });

  test('a failing music read never blocks Start', () async {
    final h = await harness(failingQuery: true);
    final c = await startFromSetup(h);
    expect(c.trackIds, isEmpty);
    expect(h.logs.join('\n'), contains('focus music skipped'));
  });

  test('deleting the focus playlist clears the selection (FK + reload); '
      'a later settings save cannot resurrect it', () async {
    final h = await harness();
    final ids = await seedTracks(h, 1);
    final cmd = h.container.read(playlistCommandsProvider);
    final p = await cmd.create('Temp');
    await cmd.addTracks(p.id, ids);
    await cmd.selectFocusPlaylist(p.id);
    await cmd.delete(p.id);

    final settings = h.container.read(settingsControllerProvider).value!;
    expect(settings.focusPlaylistId, isNull);
    // Any later preference write must not resurrect the deleted id.
    await h.container
        .read(settingsControllerProvider.notifier)
        .change((s) => s.copyWith(cycles: 3));
    final row = await db.select(db.settings).getSingle();
    expect(row.focusPlaylistId, isNull);
    final c = await startFromSetup(h);
    expect(c.playlistId, isNull);
  });
}
