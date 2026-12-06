import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/core/logging/app_logger.dart';
import 'package:focusflow/features/music/application/library_controller.dart';
import 'package:focusflow/features/music/application/song_list_controller.dart';
import 'package:focusflow/features/music/data/drift_track_repository.dart';
import 'package:focusflow/features/music/domain/track.dart';
import 'package:focusflow/features/music/domain/track_repository.dart';

import '../../../helpers/fake_media_library.dart';
import '../../../helpers/music_fixtures.dart';
import '../../../helpers/test_database.dart';

/// Real repository whose `page` calls can be held per query, to model a
/// slow older query finishing after a newer one.
class GatedTrackRepository extends DriftTrackRepository {
  GatedTrackRepository(super.db, {required super.newId, required super.nowMs});

  final gates = <String, Completer<void>>{};
  final queries = <String>[];

  @override
  Future<List<Track>> page({
    String query = '',
    int offset = 0,
    int limit = TrackRepository.pageSize,
  }) async {
    queries.add(query);
    final g = gates[query];
    if (g != null) await g.future;
    return super.page(query: query, offset: offset, limit: limit);
  }
}

void main() {
  late AppDatabase db;
  late GatedTrackRepository repo;
  late ProviderContainer container;
  late TestClock clock;

  setUp(() async {
    db = memoryDatabase();
    clock = TestClock();
    var n = 0;
    repo = GatedTrackRepository(
      db,
      newId: () => 'id-${n++}',
      nowMs: clock.call,
    );
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        mediaLibraryProvider.overrideWithValue(FakeMediaLibrary()),
        trackRepositoryProvider.overrideWithValue(repo),
        appLoggerProvider.overrideWithValue(AppLogger(sink: (_, _, _) {})),
      ],
    );
    container.listen(songListControllerProvider, (_, _) {});
    await repo.upsertBatch([
      for (var i = 0; i < 250; i++) msCandidate(i),
      msCandidate(900, title: 'Alpha Song'),
      msCandidate(901, title: 'Beta Song'),
    ]);
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  SongListState state() => container.read(songListControllerProvider);
  SongListController ctl() =>
      container.read(songListControllerProvider.notifier);

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test('first load shows the first page and the totals', () async {
    await settle();
    expect(state().loaded, isTrue);
    expect(state().items, hasLength(TrackRepository.pageSize));
    expect(state().total, 252);
    expect(state().hasMore, isTrue);
  });

  test('loadMore appends deterministic pages without duplicates', () async {
    await settle();
    await ctl().loadMore();
    await ctl().loadMore();
    await ctl().loadMore(); // nothing left: ignored
    final ids = state().items.map((t) => t.id).toList();
    expect(ids, hasLength(252));
    expect(ids.toSet(), hasLength(252));
    expect(state().hasMore, isFalse);
  });

  test('typing is debounced: one query for a burst of keystrokes', () async {
    await settle();
    repo.queries.clear();
    ctl()
      ..setQuery('a')
      ..setQuery('al')
      ..setQuery('alp');
    await Future<void>.delayed(
      SongListController.debounce + const Duration(milliseconds: 100),
    );
    await settle();
    expect(repo.queries, ['alp']);
    expect(state().items.map((t) => t.title), ['Alpha Song']);
    expect(state().total, 1);
  });

  test('a slow older query never overwrites a newer result', () async {
    await settle();
    final slow = repo.gates['alpha'] = Completer<void>();
    ctl().setQuery('alpha');
    await Future<void>.delayed(
      SongListController.debounce + const Duration(milliseconds: 50),
    );
    // 'alpha' is now held in the repository; the user keeps typing.
    ctl().setQuery('beta');
    await Future<void>.delayed(
      SongListController.debounce + const Duration(milliseconds: 50),
    );
    await settle();
    expect(state().items.map((t) => t.title), ['Beta Song']);
    slow.complete();
    await settle();
    expect(state().query, 'beta');
    expect(state().items.map((t) => t.title), ['Beta Song']);
  });

  test('clearing the search restores the full list immediately', () async {
    await settle();
    ctl().setQuery('beta');
    await Future<void>.delayed(
      SongListController.debounce + const Duration(milliseconds: 50),
    );
    await settle();
    ctl().clearQuery();
    await settle();
    expect(state().query, '');
    expect(state().total, 252);
  });

  test('a catalog revision reloads the list', () async {
    await settle();
    await repo.upsertBatch([msCandidate(902, title: 'Gamma')]);
    container.read(musicRevisionProvider.notifier).bump();
    await settle();
    expect(state().total, 253);
  });
}
