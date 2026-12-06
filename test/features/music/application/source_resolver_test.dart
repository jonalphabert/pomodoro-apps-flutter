import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/features/music/application/source_resolver.dart';
import 'package:focusflow/features/music/data/drift_track_repository.dart';
import 'package:focusflow/features/music/domain/media_library_port.dart';
import 'package:focusflow/features/music/domain/track.dart';

import '../../../helpers/fake_media_library.dart';
import '../../../helpers/music_fixtures.dart';
import '../../../helpers/test_database.dart';

/// T17 (resolve part only): the Phase 6 player is not built yet, so these
/// tests prove the typed resolve contract, not playback or skipping.
void main() {
  late AppDatabase db;
  late DriftTrackRepository tracks;
  late FakeMediaLibrary port;
  late SourceResolver resolver;

  setUp(() {
    db = memoryDatabase();
    tracks = musicRepos(db).tracks;
    port = FakeMediaLibrary();
    resolver = SourceResolver(tracks, port);
  });
  tearDown(() => db.close());

  Future<Track> seed(TrackCandidate c) async {
    await tracks.upsertBatch([c]);
    final page = await tracks.page();
    return page.firstWhere((t) => t.sourceKey == c.sourceKey);
  }

  Future<TrackAvailability> availabilityOf(String id) async =>
      (await tracks.byId(id))!.availability;

  Matcher failure(MediaFailureKind kind) =>
      isA<MediaFailure>().having((f) => f.kind, 'kind', kind);

  test('available source returns its content URI, never a path', () async {
    final t = await seed(msCandidate(1));
    final r = await resolver.resolve(t.id);
    expect(r.uri, 'content://media/external_primary/audio/media/1');
    expect(r.toString(), isNot(contains('content://')));
  });

  test('unknown track id fails as missing', () async {
    await expectLater(
      resolver.resolve('no-such-id'),
      throwsA(failure(MediaFailureKind.missing)),
    );
  });

  test('deleted file: typed missing failure, persisted', () async {
    final t = await seed(msCandidate(2));
    port.checkResults[t.locator] = SourceCheck.missing;
    await expectLater(
      resolver.resolve(t.id),
      throwsA(failure(MediaFailureKind.missing)),
    );
    expect(await availabilityOf(t.id), TrackAvailability.missing);
  });

  test('media permission off: denied, NOT persisted (transient)', () async {
    final t = await seed(msCandidate(3));
    port.checkResults[t.locator] = SourceCheck.denied;
    await expectLater(
      resolver.resolve(t.id),
      throwsA(failure(MediaFailureKind.denied)),
    );
    expect(await availabilityOf(t.id), TrackAvailability.available);
  });

  test('lost SAF grant: revoked, persisted as denied', () async {
    final t = await seed(safCandidate('primary:Music/a.mp3'));
    port.checkResults[t.locator] = SourceCheck.denied;
    await expectLater(
      resolver.resolve(t.id),
      throwsA(failure(MediaFailureKind.revoked)),
    );
    expect(await availabilityOf(t.id), TrackAvailability.denied);
  });

  test('provider offline: unavailable, availability unchanged', () async {
    final t = await seed(safCandidate('primary:Music/b.mp3'));
    port.checkResults[t.locator] = SourceCheck.unavailable;
    await expectLater(
      resolver.resolve(t.id),
      throwsA(failure(MediaFailureKind.unavailable)),
    );
    expect(await availabilityOf(t.id), TrackAvailability.available);
  });

  test('corrupt is sticky: no platform check, typed failure', () async {
    final t = await seed(msCandidate(4));
    await tracks.setAvailability({t.id: TrackAvailability.corrupt});
    await expectLater(
      resolver.resolve(t.id),
      throwsA(failure(MediaFailureKind.corrupt)),
    );
  });

  test('a missing track that is back is restored on resolve', () async {
    final t = await seed(msCandidate(5));
    await tracks.setAvailability({t.id: TrackAvailability.missing});
    final r = await resolver.resolve(t.id);
    expect(r.trackId, t.id);
    expect(await availabilityOf(t.id), TrackAvailability.available);
  });
}
