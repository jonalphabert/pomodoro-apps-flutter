// Theme selection page in the real app shell with an in-memory database
// (PRD P-07 §7; Testing T20).
import 'dart:ui' show CheckedState;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/app.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/app/router/app_router.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/core/design/design_system.dart';
import 'package:focusflow/core/error/app_failure.dart';
import 'package:focusflow/features/settings/domain/app_settings.dart';
import 'package:focusflow/features/settings/domain/settings_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/design_harness.dart';
import '../../helpers/session_harness.dart';
import '../../helpers/test_database.dart';

class _FailingSaveRepo implements SettingsRepository {
  @override
  Future<AppSettings> load() async => AppSettings.defaults;
  @override
  Future<void> save(AppSettings settings) async =>
      throw const AppFailure(FailureKind.database);
}

Widget _app(List<Override> overrides) => ProviderScope(
  overrides: overrides,
  retry: (_, _) => null,
  child: const FocusFlowApp(),
);

Override _router(String location) => appRouterProvider.overrideWith(
  (ref) => buildRouter(initialLocation: location),
);

void main() {
  late AppDatabase db;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> pumpThemes(WidgetTester tester) async {
    await tester.pumpWidget(
      _app([
        appDatabaseProvider.overrideWithValue(db),
        _router('/settings/themes'),
      ]),
    );
    await tester.pumpAndSettle();
  }

  Finder card(String name) => find.bySemanticsLabel(RegExp('^$name theme'));

  testWidgets('shows all five free themes and marks the current one', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpThemes(tester);
    for (final d in ThemeRegistry.all) {
      expect(find.text(d.displayName), findsOneWidget);
    }
    expect(
      find.textContaining(
        RegExp('price|buy|premium|locked', caseSensitive: false),
      ),
      findsNothing,
    );
    final light = tester.getSemantics(card('Light'));
    expect(light.flagsCollection.isChecked, CheckedState.isTrue);
    expect(light.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
    expect(
      tester.getSemantics(card('Dark')).flagsCollection.isChecked,
      CheckedState.isFalse,
    );
    handle.dispose();
  });

  testWidgets('tapping a card applies the theme immediately and persists it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpThemes(tester);
    await tester.tap(find.text('High Contrast Dark'));
    await tester.pumpAndSettle();
    final ctx = tester.element(find.text('Pastel'));
    expect(
      FocusFlowTokens.of(ctx),
      same(ThemeRegistry.highContrastDark.tokens),
    );
    expect(
      tester.getSemantics(card('High Contrast Dark')).flagsCollection.isChecked,
      CheckedState.isTrue,
    );
    expect(
      (await db.select(db.settings).getSingle()).themeId,
      'high_contrast_dark',
    );
    handle.dispose();
  });

  testWidgets('switching themes preserves scroll position and the route', (
    tester,
  ) async {
    setViewport(tester, const Size(320, 568));
    await pumpThemes(tester);
    final scrollable = find.byType(Scrollable).first;
    await tester.drag(scrollable, const Offset(0, -200));
    await tester.pumpAndSettle();
    final before = tester.state<ScrollableState>(scrollable).position.pixels;
    expect(before, greaterThan(0));
    await tester.tap(find.text('Pastel'));
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(scrollable).position.pixels, before);
    expect(find.text('Theme'), findsWidgets); // still on the page
  });

  testWidgets('save failure keeps the previous theme and shows a message', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app([
        settingsRepositoryProvider.overrideWithValue(_FailingSaveRepo()),
        sessionRepositoryProvider.overrideWithValue(
          InMemorySessionRepository(),
        ),
        _router('/settings/themes'),
      ]),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Theme could not be saved'), findsOneWidget);
    final ctx = tester.element(find.text('Pastel'));
    expect(Theme.of(ctx).brightness, Brightness.light);
  });

  testWidgets('unknown stored theme shows Light with an explanation', (
    tester,
  ) async {
    await db.customStatement("UPDATE settings SET theme_id = 'retro_gold'");
    await pumpThemes(tester);
    expect(
      find.textContaining('not available in this version'),
      findsOneWidget,
    );
    final ctx = tester.element(find.text('Pastel'));
    expect(FocusFlowTokens.of(ctx), same(ThemeRegistry.light.tokens));
  });

  for (final entry in {
    'small portrait 320x568': const Size(320, 568),
    'landscape 844x390': const Size(844, 390),
  }.entries) {
    testWidgets(
      '200% text on ${entry.key}: no overflow, all themes reachable',
      (tester) async {
        setViewport(tester, entry.value);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpThemes(tester);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('Pastel'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Pastel'), findsOneWidget);
      },
    );
  }

  testWidgets('meets tap-target and labelling guidelines in every theme', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final d in ThemeRegistry.all) {
      await db.customStatement("UPDATE settings SET theme_id = '${d.id}'");
      await pumpThemes(tester);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await tester.pumpWidget(const SizedBox());
    }
    handle.dispose();
  });
}
