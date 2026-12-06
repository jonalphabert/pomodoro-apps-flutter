// Widget tests for the Phase 5 music screens. Real in-memory Drift DB,
// fake media port (the real channel never answers under flutter_test).
import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/app.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/app/router/app_router.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/core/design/design_system.dart';
import 'package:focusflow/core/id/session_id.dart';
import 'package:focusflow/features/music/data/drift_playlist_repository.dart';
import 'package:focusflow/features/music/data/drift_track_repository.dart';
import 'package:focusflow/features/music/domain/media_library_port.dart';
import 'package:focusflow/features/music/domain/track.dart';
import 'package:focusflow/features/settings/application/settings_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/design_harness.dart';
import '../../../helpers/fake_clock.dart';
import '../../../helpers/fake_media_library.dart';
import '../../../helpers/music_fixtures.dart';
import '../../../helpers/test_database.dart';

const primary = 'external_primary';

void main() {
  late AppDatabase db;
  late DriftTrackRepository tracks;
  late DriftPlaylistRepository playlists;

  setUp(() {
    db = memoryDatabase();
    tracks = DriftTrackRepository(db, newId: newUuidV4, nowMs: () => 1);
    playlists = DriftPlaylistRepository(db, newId: newUuidV4, nowMs: () => 1);
  });
  tearDown(() => db.close());

  Future<void> pumpApp(
    WidgetTester tester,
    FakeMediaLibrary port, {
    String initial = '/music',
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sessionClockProvider.overrideWithValue(FakeSessionClock()),
          mediaLibraryProvider.overrideWithValue(port),
          appRouterProvider.overrideWith(
            (ref) => buildRouter(initialLocation: initial),
          ),
        ],
        retry: (_, _) => null,
        child: const FocusFlowApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(NavigationBar)));

  Future<List<Track>> seed(WidgetTester tester, int n) async =>
      (await tester.runAsync(() async {
        await tracks.upsertBatch([
          for (var i = 0; i < n; i++) msCandidate(i, title: 'Song $i'),
        ]);
        return tracks.page();
      }))!;

  group('library states', () {
    testWidgets('first open: explanation, no permission prompt', (
      tester,
    ) async {
      final port = FakeMediaLibrary(permission: MediaPermission.notGranted);
      await pumpApp(tester, port);
      expect(find.text('Use music you already own'), findsOneWidget);
      expect(find.text('Scan for music'), findsOneWidget);
      expect(find.text('Import MP3 files'), findsOneWidget);
      expect(port.requestCount, 0, reason: 'no prompt on open');
    });

    testWidgets('denied scan explains, keeps the timer, offers settings', (
      tester,
    ) async {
      final port = FakeMediaLibrary(
        permission: MediaPermission.notGranted,
        requestResult: MediaPermission.permanentlyDenied,
      );
      await pumpApp(tester, port);
      await tester.tap(find.text('Scan for music'));
      await tester.pumpAndSettle();
      expect(port.requestCount, 1);
      expect(find.text('Music access is off'), findsOneWidget);
      expect(find.textContaining('The timer still works'), findsOneWidget);
      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(port.settingsOpened, 1);
    });

    testWidgets('scanning shows progress + Cancel; cancel keeps songs', (
      tester,
    ) async {
      final port = FakeMediaLibrary(
        volumes: {
          primary: [for (var i = 0; i < 600; i++) msRow(i)],
        },
      );
      final gate = Completer<void>();
      port.onRead = (_, batch) {
        if (batch == 0) port.readGate = gate;
      };
      await pumpApp(tester, port);
      await tester.tap(find.text('Scan for music'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Looking for MP3s on this phone…'), findsOneWidget);
      await tester.tap(find.text('Cancel scan'));
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Scan cancelled'), findsOneWidget);
      expect(port.openHandles, isEmpty);
    });

    testWidgets('completed scan lists songs; rows do not promise playback', (
      tester,
    ) async {
      final port = FakeMediaLibrary(
        volumes: {
          primary: [msRow(1, title: 'Morning Light')],
        },
      );
      await pumpApp(tester, port);
      await tester.tap(find.text('Scan for music'));
      await tester.pumpAndSettle();
      expect(find.text('Scan finished'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Morning Light by Artist, 3:00'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp('^Play ')), findsNothing);
      expect(find.byTooltip('More options for Morning Light'), findsOneWidget);
    });

    testWidgets('search without results offers Clear search', (tester) async {
      await seed(tester, 3);
      await pumpApp(tester, FakeMediaLibrary());
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('No songs match “zzz”'), findsOneWidget);
      await tester.tap(find.text('Clear search'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Song 0 by Artist, 3:00'), findsOneWidget);
    });

    testWidgets('unavailable rows say why, in text and semantics', (
      tester,
    ) async {
      final seeded = await seed(tester, 2);
      await tester.runAsync(
        () => tracks.setAvailability({
          seeded.first.id: TrackAvailability.missing,
        }),
      );
      await pumpApp(tester, FakeMediaLibrary());
      expect(find.textContaining('1 song unavailable'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          '${seeded.first.title} by Artist, unavailable: File moved or deleted',
        ),
        findsOneWidget,
      );
    });
  });

  group('playlist detail', () {
    Future<String> seedPlaylist(WidgetTester tester) async {
      final ts = await seed(tester, 3);
      return (await tester.runAsync(() async {
        final p = await playlists.create('Deep work');
        await playlists.addTracks(p.id, [for (final t in ts) t.id]);
        return p.id;
      }))!;
    }

    testWidgets('accessible Move down reorders without dragging', (
      tester,
    ) async {
      final id = await seedPlaylist(tester);
      await pumpApp(
        tester,
        FakeMediaLibrary(),
        initial: '/music/playlists/$id',
      );
      expect(find.text('Deep work'), findsWidgets);
      await tester.tap(find.byTooltip('Move Song 0 down'));
      await tester.pumpAndSettle();
      final order = (await tester.runAsync(() => playlists.detail(id)))!;
      expect(order.tracks.map((t) => t.title), ['Song 1', 'Song 0', 'Song 2']);
      expect(
        find.bySemanticsLabel(RegExp('^Position 1 of 3: Song 1')),
        findsOneWidget,
      );
    });

    testWidgets('delete asks first; Keep playlist changes nothing', (
      tester,
    ) async {
      final id = await seedPlaylist(tester);
      await pumpApp(
        tester,
        FakeMediaLibrary(),
        initial: '/music/playlists/$id',
      );
      await tester.tap(find.text('Delete playlist'));
      await tester.pumpAndSettle();
      expect(find.text('Delete “Deep work”?'), findsOneWidget);
      expect(find.textContaining('Your MP3 files stay'), findsOneWidget);
      await tester.tap(find.text('Keep playlist'));
      await tester.pumpAndSettle();
      expect(await tester.runAsync(() => playlists.detail(id)), isNotNull);

      await tester.tap(find.text('Delete playlist'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete playlist').last);
      await tester.pumpAndSettle();
      expect(await tester.runAsync(() => playlists.detail(id)), isNull);
      final count = await tester.runAsync(() => tracks.count());
      expect(count, 3, reason: 'songs are never deleted with a playlist');
    });
  });

  group('focus music tile', () {
    testWidgets('timer-only by default; selecting a playlist updates it', (
      tester,
    ) async {
      final ts = await seed(tester, 2);
      await tester.runAsync(() async {
        final p = await playlists.create('Calm');
        await playlists.addTracks(p.id, [for (final t in ts) t.id]);
        await playlists.create('Nothing yet');
      });
      setViewport(tester, const Size(430, 1600));
      final port = FakeMediaLibrary(permission: MediaPermission.notGranted);
      await pumpApp(tester, port, initial: '/focus');
      expect(
        find.bySemanticsLabel('Focus music: None · timer only. Change'),
        findsOneWidget,
      );
      await tester.tap(find.bySemanticsLabel(RegExp('^Focus music: None')));
      await tester.pumpAndSettle();
      // Empty playlists are listed but cannot be chosen.
      final empty = tester.getSemantics(
        find.bySemanticsLabel(RegExp('^Nothing yet,')),
      );
      expect(empty.flagsCollection.isEnabled, Tristate.isFalse);
      await tester.tap(find.bySemanticsLabel('Calm, 2 songs'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Focus music: Calm · 2 songs. Change'),
        findsOneWidget,
      );
      expect(port.requestCount, 0, reason: 'Focus never prompts');
    });
  });

  group('creating playlists and adding songs', () {
    testWidgets('row menu → New playlist: duplicate name rejected inline, '
        'valid name creates and adds', (tester) async {
      setViewport(tester, const Size(430, 932));
      await seed(tester, 2);
      await tester.runAsync(() => playlists.create('Focus'));
      await pumpApp(tester, FakeMediaLibrary());
      await tester.tap(find.byTooltip('More options for Song 0'));
      await tester.pumpAndSettle();
      expect(find.text('Add to playlist'), findsWidgets);
      await tester.tap(find.text('New playlist').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '  FOCUS ');
      await tester.pump(); // rebuild so the button sees the new text
      await tester.tap(find.text('Create and add'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'A playlist with this name already exists (names ignore case).',
        ),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField).last, 'Evening');
      await tester.pump();
      await tester.tap(find.text('Create and add'));
      await tester.pumpAndSettle();
      expect(find.text('Added to Evening'), findsOneWidget);
      final all = (await tester.runAsync(() => playlists.list()))!;
      final evening = all.firstWhere((p) => p.name == 'Evening');
      expect(evening.trackCount, 1);
    });

    testWidgets('Add songs picker: existing members disabled, adds selection', (
      tester,
    ) async {
      setViewport(tester, const Size(430, 932));
      final ts = await seed(tester, 3);
      final id = (await tester.runAsync(() async {
        final p = await playlists.create('Mix');
        await playlists.addTracks(p.id, [ts[0].id]);
        return p.id;
      }))!;
      await pumpApp(
        tester,
        FakeMediaLibrary(),
        initial: '/music/playlists/$id',
      );
      await tester.tap(find.text('Add songs'));
      await tester.pumpAndSettle();
      expect(find.text('Add to Mix'), findsOneWidget);
      expect(find.text('Already in playlist'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(RegExp('^Song 1,')));
      await tester.pump();
      expect(find.text('Add 1 song'), findsOneWidget);
      await tester.tap(find.text('Add 1 song'));
      await tester.pumpAndSettle();
      final detail = (await tester.runAsync(() => playlists.detail(id)))!;
      expect(detail.tracks.map((t) => t.title), ['Song 0', 'Song 1']);
    });
  });

  group('themes, 200% text, tap targets', () {
    for (final theme in ThemeRegistry.all) {
      testWidgets('library with songs renders in ${theme.id}', (tester) async {
        setViewport(tester, const Size(320, 568));
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final handle = tester.ensureSemantics();
        final ts = await seed(tester, 3);
        await tester.runAsync(
          () => tracks.setAvailability({ts.last.id: TrackAvailability.denied}),
        );
        await pumpApp(tester, FakeMediaLibrary());
        await tester.runAsync(
          () =>
              containerOf(tester)
                  .read(settingsControllerProvider.notifier)
                  .change((s) => s.copyWith(themeId: theme.id)),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          Theme.of(tester.element(find.text('Music').first)).brightness,
          theme.brightness,
        );
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });
    }
  });
}
