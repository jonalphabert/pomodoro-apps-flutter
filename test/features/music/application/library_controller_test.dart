import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/core/logging/app_logger.dart';
import 'package:focusflow/features/music/application/library_controller.dart';
import 'package:focusflow/features/music/domain/media_library_port.dart';
import 'package:focusflow/features/music/domain/track.dart';
import 'package:focusflow/features/music/domain/track_repository.dart';

import '../../../helpers/fake_media_library.dart';
import '../../../helpers/music_fixtures.dart';
import '../../../helpers/test_database.dart';

const primary = 'external_primary';
const sd = '1a2b-3c4d';

class Harness {
  Harness(this.db, this.port) {
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        mediaLibraryProvider.overrideWithValue(port),
        appLoggerProvider.overrideWithValue(
          AppLogger(sink: (_, tag, message) => logs.add('$tag $message')),
        ),
      ],
    );
    _keepAlive = container.listen(libraryControllerProvider, (_, _) {});
  }

  final AppDatabase db;
  final FakeMediaLibrary port;
  late final ProviderContainer container;
  late final ProviderSubscription<LibraryState> _keepAlive;
  final logs = <String>[];

  LibraryController get controller =>
      container.read(libraryControllerProvider.notifier);
  LibraryState get state => container.read(libraryControllerProvider);
  TrackRepository get tracks => container.read(trackRepositoryProvider);

  Future<Map<String, Track>> byKey() async {
    final out = <String, Track>{};
    for (var offset = 0; ; offset += TrackRepository.pageSize) {
      final page = await tracks.page(offset: offset);
      for (final t in page) {
        out[t.sourceKey] = t;
      }
      if (page.length < TrackRepository.pageSize) return out;
    }
  }

  bool _disposed = false;
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _keepAlive.close();
    container.dispose();
  }
}

List<MediaStoreRow> rows(int from, int to) => [
  for (var i = from; i < to; i++) msRow(i),
];

void main() {
  late AppDatabase db;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Harness make(FakeMediaLibrary port) {
    final h = Harness(db, port);
    addTearDown(h.dispose);
    return h;
  }

  group('T14 permission', () {
    test('opening the library reads status without prompting', () async {
      final port = FakeMediaLibrary(permission: MediaPermission.notGranted);
      final h = make(port);
      await h.controller.refreshPermission();
      expect(port.requestCount, 0);
      expect(h.state.permission, MediaPermission.notGranted);
    });

    test(
      'Scan requests once; denial writes nothing and reports denied',
      () async {
        final port = FakeMediaLibrary(
          permission: MediaPermission.notGranted,
          requestResult: MediaPermission.denied,
          volumes: {primary: rows(1, 5)},
        );
        final h = make(port);
        await h.controller.scan();
        expect(port.requestCount, 1);
        expect(h.state.scan, ScanPhase.denied);
        expect(h.state.permission, MediaPermission.denied);
        expect(await h.tracks.count(), 0);
      },
    );

    test(
      'permanently denied is surfaced; settings only on user action',
      () async {
        final port = FakeMediaLibrary(
          permission: MediaPermission.notGranted,
          requestResult: MediaPermission.permanentlyDenied,
        );
        final h = make(port);
        await h.controller.scan();
        expect(h.state.permission, MediaPermission.permanentlyDenied);
        expect(port.settingsOpened, 0);
        await h.controller.openAppSettings();
        expect(port.settingsOpened, 1);
      },
    );

    test('revocation after a grant is detected on resume', () async {
      final port = FakeMediaLibrary(volumes: {primary: rows(1, 3)});
      final h = make(port);
      await h.controller.scan();
      port.permission = MediaPermission.notGranted;
      await h.controller.refreshPermission();
      expect(h.state.permissionRevoked, isTrue);
      expect(await h.tracks.count(), 2, reason: 'cached catalog kept');
      port.permission = MediaPermission.granted;
      await h.controller.refreshPermission();
      expect(h.state.permissionRevoked, isFalse);
    });

    test('unsupported platform reports capability, never "empty"', () async {
      final port = FakeMediaLibrary(supportsScan: false, supportsImport: false);
      final h = make(port);
      expect(h.state.permission, MediaPermission.unsupported);
      await h.controller.scan();
      expect(h.state.scan, ScanPhase.idle);
      expect(port.listCount, 0);
    });
  });

  group('T15 scan scale (synthetic rows)', () {
    for (final n in [0, 1, 1000]) {
      test('$n rows: completed, no duplicates', () async {
        final h = make(FakeMediaLibrary(volumes: {primary: rows(0, n)}));
        await h.controller.scan();
        expect(h.state.scan, ScanPhase.completed);
        expect(h.state.progress.processed, n);
        expect(await h.tracks.count(), n);
        expect(h.port.openHandles, isEmpty);
      });
    }

    test(
      '10000 rows complete in bounded batches; repeat keeps UUIDs',
      () async {
        final port = FakeMediaLibrary(volumes: {primary: rows(0, 10000)});
        var batches = 0;
        port.onRead = (_, _) => batches++;
        final h = make(port);
        final sw = Stopwatch()..start();
        await h.controller.scan();
        sw.stop();
        expect(h.state.scan, ScanPhase.completed);
        expect(await h.tracks.count(), 10000);
        expect(batches, 40, reason: '250 rows per native batch');
        // Recorded for the report (host container, in-memory DB; not device).
        // ignore: avoid_print
        print('BENCH scan10k first=${sw.elapsedMilliseconds}ms');
        final before = {
          for (final t in await h.tracks.page(limit: 500)) t.sourceKey: t.id,
        };

        final sw2 = Stopwatch()..start();
        await h.controller.scan();
        sw2.stop();
        // ignore: avoid_print
        print('BENCH scan10k repeat=${sw2.elapsedMilliseconds}ms');
        final after = {
          for (final t in await h.tracks.page(limit: 500)) t.sourceKey: t.id,
        };
        expect(after, before);
        expect(await h.tracks.count(), 10000);
        expect(h.state.progress.added, 0);
      },
    );
  });

  group('T15 partial / cancellation (unseen rows preserved)', () {
    Future<Harness> seeded(FakeMediaLibrary port) async {
      final h = make(port);
      // Previously indexed rows 900..904 that the new scan will not see.
      await h.tracks.upsertBatch([
        for (var i = 900; i < 905; i++) msCandidate(i),
      ]);
      return h;
    }

    Future<void> expectSeedIntact(Harness h) async {
      final all = await h.byKey();
      for (var i = 900; i < 905; i++) {
        expect(all['$primary:$i']!.availability, TrackAvailability.available);
      }
    }

    test(
      'mid-scan cursor exception keeps committed batch and unseen rows',
      () async {
        final port = FakeMediaLibrary(volumes: {primary: rows(0, 600)});
        port.readFailures[primary] = (
          atBatch: 1,
          failure: const MediaFailure(MediaFailureKind.unexpected),
        );
        final h = await seeded(port);
        await h.controller.scan();
        expect(h.state.scan, ScanPhase.partial);
        expect(await h.tracks.count(), 250 + 5);
        await expectSeedIntact(h);
      },
    );

    test('cancellation after one committed batch', () async {
      final port = FakeMediaLibrary(volumes: {primary: rows(0, 1000)});
      final h = await seeded(port);
      port.onRead = (_, batch) {
        if (batch == 1) h.controller.cancelScan();
      };
      await h.controller.scan();
      expect(h.state.scan, ScanPhase.cancelled);
      expect(await h.tracks.count(), 250 + 5, reason: 'batch 2 never written');
      await expectSeedIntact(h);
      expect(port.openHandles, isEmpty, reason: 'cursor closed on cancel');
      expect(h.state.busy, isFalse, reason: 'scanner not left busy');
    });

    test(
      'process death mid-scan: reopen keeps partial upserts, no false missing',
      () async {
        final port = FakeMediaLibrary(volumes: {primary: rows(0, 600)});
        final h1 = await seeded(port);
        final gate = Completer<void>();
        port.onRead = (_, batch) {
          if (batch == 0) port.readGate = gate; // block the second read forever
        };
        unawaited(h1.controller.scan());
        await pumpEventQueue();
        expect(await h1.tracks.count(), 250 + 5);
        h1.dispose(); // "process killed" while the scan hangs

        final port2 = FakeMediaLibrary(volumes: {primary: rows(0, 600)});
        final h2 = make(port2);
        await expectSeedIntact(h2);
        expect(await h2.tracks.count(), 255);
        await h2.controller.scan(); // a complete rescan reconciles correctly
        expect(h2.state.scan, ScanPhase.completed);
        expect(
          (await h2.byKey())['$primary:900']!.availability,
          TrackAvailability.missing,
        );
        expect(await h2.tracks.count(), 605);
      },
    );

    test(
      'permission revoked right before finalisation: nothing marked missing',
      () async {
        final port = FakeMediaLibrary(volumes: {primary: rows(0, 300)});
        final h = await seeded(port);
        port.onRead = (_, batch) {
          if (batch == 1) port.permission = MediaPermission.notGranted;
        };
        await h.controller.scan();
        expect(h.state.scan, ScanPhase.partial);
        await expectSeedIntact(h);
        expect(await h.tracks.count(), 305);
      },
    );

    test('permission denied mid-scan stops and preserves rows', () async {
      final port = FakeMediaLibrary(volumes: {primary: rows(0, 600)});
      port.readFailures[primary] = (
        atBatch: 1,
        failure: const MediaFailure(MediaFailureKind.denied),
      );
      final h = await seeded(port);
      await h.controller.scan();
      expect(h.state.scan, ScanPhase.partial);
      expect(h.state.permission, MediaPermission.notGranted);
      await expectSeedIntact(h);
    });

    test('finalisation transaction failure rolls back; scan reported partial', () async {
      final port = FakeMediaLibrary(volumes: {primary: rows(0, 10)});
      final h = await seeded(port);
      await db.customStatement(
        'CREATE TRIGGER fail_final BEFORE UPDATE OF availability ON tracks '
        "WHEN NEW.availability = 'missing' BEGIN SELECT RAISE(ABORT, 'x'); END",
      );
      await h.controller.scan();
      expect(h.state.scan, ScanPhase.partial);
      await db.customStatement('DROP TRIGGER fail_final');
      await expectSeedIntact(h);
    });

    test('successful zero-row scan marks that volume missing only', () async {
      final port = FakeMediaLibrary(volumes: {primary: []});
      final h = await seeded(port);
      await h.tracks.upsertBatch([safCandidate('doc')]);
      await h.controller.scan();
      expect(h.state.scan, ScanPhase.completed);
      expect(h.state.progress.markedMissing, 5);
      final saf = await h.tracks.bySourceKind(
        SourceKind.saf,
        offset: 0,
        limit: 5,
      );
      expect(saf.single.availability, TrackAvailability.available);
    });
  });

  group('T15 volumes', () {
    test('primary succeeds, secondary fails: only primary reconciled, SAF untouched', () async {
      final port = FakeMediaLibrary(
        volumes: {primary: rows(0, 3), sd: rows(100, 103)},
      );
      port.openFailures[sd] = const MediaFailure(MediaFailureKind.unavailable);
      final h = make(port);
      await h.tracks.upsertBatch([
        msCandidate(50), // stale primary row
        msCandidate(500, volume: sd), // existing SD row not seen this time
      ]);
      await h.tracks.upsertBatch([safCandidate('doc')]);
      await h.controller.scan();
      expect(h.state.scan, ScanPhase.partial);
      final all = await h.byKey();
      expect(all['$primary:50']!.availability, TrackAvailability.missing);
      expect(all['$sd:500']!.availability, TrackAvailability.available);
      expect(
        all.values
            .where((t) => t.sourceKind == SourceKind.saf)
            .single
            .availability,
        TrackAvailability.available,
      );
    });

    test(
      'detached SD card is not an empty scan: its songs stay unchanged',
      () async {
        final port = FakeMediaLibrary(volumes: {primary: rows(0, 2)});
        final h = make(port);
        await h.tracks.upsertBatch([msCandidate(500, volume: sd)]);
        await h.controller.scan();
        expect(h.state.scan, ScanPhase.completed);
        expect(h.state.progress.volumesNotAttached, 1);
        expect(
          (await h.byKey())['$sd:500']!.availability,
          TrackAvailability.available,
        );
      },
    );

    test('volume unmounted before finalisation is not reconciled', () async {
      final port = FakeMediaLibrary(
        volumes: {primary: rows(0, 2), sd: rows(0, 2)},
      )..volumesAfterFirstList = [primary];
      final h = make(port);
      await h.tracks.upsertBatch([msCandidate(77, volume: sd)]);
      await h.controller.scan();
      expect(h.state.scan, ScanPhase.partial);
      expect(
        (await h.byKey())['$sd:77']!.availability,
        TrackAvailability.available,
      );
    });

    test('invalid volume names from the platform are ignored', () async {
      final port = FakeMediaLibrary(
        volumes: {primary: rows(0, 2), 'bad:name': rows(0, 2)},
      );
      final h = make(port);
      await h.controller.scan();
      expect(await h.tracks.count(), 2);
    });
  });

  group('T15 identity / restore / validation', () {
    test('missing file reappears with the same identity: restored', () async {
      final port = FakeMediaLibrary(volumes: {primary: rows(0, 2)});
      final h = make(port);
      await h.controller.scan();
      port.volumes[primary] = rows(0, 1);
      await h.controller.scan();
      expect(
        (await h.byKey())['$primary:1']!.availability,
        TrackAvailability.missing,
      );
      final id = (await h.byKey())['$primary:1']!.id;
      port.volumes[primary] = rows(0, 2);
      await h.controller.scan();
      expect(h.state.progress.restored, 1);
      final t = (await h.byKey())['$primary:1']!;
      expect(t.id, id);
      expect(t.availability, TrackAvailability.available);
    });

    test('suspicious ID reuse is flagged, not silently relinked', () async {
      final port = FakeMediaLibrary(
        volumes: {
          primary: [msRow(1, durationMs: 200000)],
        },
      );
      final h = make(port);
      await h.controller.scan();
      port.volumes[primary] = [msRow(1, title: 'Other', durationMs: 30000)];
      await h.controller.scan();
      expect(h.state.progress.flagged, 1);
      final t = (await h.byKey())['$primary:1']!;
      expect(t.title, 'Song 1');
      expect(t.availability, TrackAvailability.missing);
    });

    test('non-MP3 and malformed rows are skipped, not stored', () async {
      final port = FakeMediaLibrary(
        volumes: {
          primary: [
            msRow(1),
            msRow(2, mime: 'audio/flac', displayName: 'a.flac'),
            msRow(3, mime: 'application/octet-stream', displayName: 'b.MP3'),
            msRow(4, title: '\u0000\u202E', displayName: null),
            const MediaStoreRow(mediaId: -1, mimeType: 'audio/mpeg'),
          ],
        },
      );
      final h = make(port);
      await h.controller.scan();
      expect(h.state.progress.skipped, 2);
      final all = await h.byKey();
      expect(all.keys, containsAll(['$primary:1', '$primary:3', '$primary:4']));
      expect(all['$primary:4']!.title, 'song_4');
    });
  });

  group('concurrency', () {
    test('double Scan tap joins the running scan', () async {
      final port = FakeMediaLibrary(volumes: {primary: rows(0, 600)});
      final h = make(port);
      final a = h.controller.scan();
      final b = h.controller.scan();
      expect(identical(a, b), isTrue);
      await Future.wait([a, b]);
      expect(port.requestCount, 0);
      expect(port.listCount, 2, reason: 'one enumeration + one verification');
      expect(await h.tracks.count(), 600);
    });

    test('Import while scanning is rejected cleanly', () async {
      final port = FakeMediaLibrary(volumes: {primary: rows(0, 300)});
      final gate = Completer<void>();
      port.readGate = gate;
      port.nextPick = ImportSelection(cancelled: false, documents: [_doc('x')]);
      final h = make(port);
      final scan = h.controller.scan();
      await pumpEventQueue();
      await h.controller.importFiles();
      expect(h.state.lastImport, isNull);
      gate.complete();
      await scan;
      expect(await h.tracks.count(), 300);
    });
  });

  group('manual import (SAF)', () {
    test(
      'mixed selection: valid added, invalid reported, nothing fabricated',
      () async {
        final port = FakeMediaLibrary();
        port.nextPick = ImportSelection(
          cancelled: false,
          documents: [
            _doc('a', title: null, displayName: 'Evening Notes.mp3'),
            _doc('b', mime: 'audio/ogg', displayName: 'b.ogg'),
            const ImportedDocument(status: ImportItemStatus.noDurableAccess),
            const ImportedDocument(status: ImportItemStatus.unavailable),
            const ImportedDocument(status: ImportItemStatus.failed),
            _doc('c', locator: 'file:///sdcard/c.mp3'),
          ],
        );
        final h = make(port);
        await h.controller.importFiles();
        final s = h.state.lastImport!;
        expect(s.added, 1);
        expect(s.notMp3, 1);
        expect(s.noDurableAccess, 1);
        expect(s.unavailable, 1);
        expect(s.failed, 2);
        final t = (await h.tracks.page()).single;
        expect(t.title, 'Evening Notes');
        expect(t.artist, isNull);
        expect(t.durationMs, isNull);
        expect(t.sourceKind, SourceKind.saf);
      },
    );

    test('repeated import of the same document is idempotent', () async {
      final port = FakeMediaLibrary();
      port.nextPick = ImportSelection(cancelled: false, documents: [_doc('a')]);
      final h = make(port);
      await h.controller.importFiles();
      final id = (await h.tracks.page()).single.id;
      await h.controller.importFiles();
      expect(h.state.lastImport!.alreadyInLibrary, 1);
      expect((await h.tracks.page()).single.id, id);
    });

    test('cancelled picker changes nothing', () async {
      final h = make(FakeMediaLibrary());
      await h.controller.importFiles();
      expect(h.state.importing, isFalse);
      expect(h.state.lastImport, isNull);
      expect(await h.tracks.count(), 0);
    });

    test('Refresh verifies imports even when media access is denied', () async {
      final port = FakeMediaLibrary(
        permission: MediaPermission.notGranted,
        requestResult: MediaPermission.denied,
      );
      final h = make(port);
      await h.tracks.upsertBatch([
        safCandidate('gone'),
        safCandidate('lost'),
        safCandidate('offline'),
      ]);
      port.checkResults[safCandidate('gone').locator] = SourceCheck.missing;
      port.checkResults[safCandidate('lost').locator] = SourceCheck.denied;
      port.checkResults[safCandidate('offline').locator] =
          SourceCheck.unavailable;
      await h.controller.scan();
      expect(h.state.scan, ScanPhase.denied);
      final all = await h.byKey();
      expect(
        all[safCandidate('gone').sourceKey]!.availability,
        TrackAvailability.missing,
      );
      expect(
        all[safCandidate('lost').sourceKey]!.availability,
        TrackAvailability.denied,
      );
      expect(
        all[safCandidate('offline').sourceKey]!.availability,
        TrackAvailability.available,
      );
      expect(h.state.progress.importsUnverified, 1);
    });
  });

  test('logs never contain titles, keys or URIs', () async {
    final port = FakeMediaLibrary(volumes: {primary: rows(0, 600)});
    port.readFailures[primary] = (
      atBatch: 1,
      failure: const MediaFailure(MediaFailureKind.unexpected),
    );
    final h = make(port);
    await h.controller.scan();
    final joined = h.logs.join('\n');
    expect(joined, isNot(contains('content://')));
    expect(joined, isNot(contains('Song ')));
    expect(joined, isNot(contains('$primary:')));
  });
}

ImportedDocument _doc(
  String id, {
  String? title = 'Imported',
  String mime = 'audio/mpeg',
  String? displayName,
  String? locator,
}) => ImportedDocument(
  status: ImportItemStatus.ok,
  sourceKey: 'com.android.externalstorage.documents/primary:$id',
  locator:
      locator ??
      'content://com.android.externalstorage.documents/document/primary%3A$id',
  displayName: displayName ?? '$id.mp3',
  title: title,
  mimeType: mime,
);
