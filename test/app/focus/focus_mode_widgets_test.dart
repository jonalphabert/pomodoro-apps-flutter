import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/focus/focus_mode_coordinator.dart';
import 'package:focusflow/app/focus/focus_mode_widgets.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:focusflow/core/design/design_system.dart';
import 'package:focusflow/core/platform/dnd_port.dart';
import 'package:focusflow/features/settings/application/settings_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/design_harness.dart';
import '../../helpers/test_database.dart';

/// Phase 8 status UX (docs/NATIVE_FOCUS_MODE.md §8): truthful DND wording,
/// no forced Settings, actionable cleanup warning, five themes at 200 %.
class _FixedFocus extends FocusModeCoordinator {
  _FixedFocus(this.fixed);
  final FocusModeState fixed;
  int opens = 0;
  int retries = 0;

  @override
  FocusModeState build() => fixed;
  @override
  Future<DndCapability?> refreshCapability() async => fixed.capability;
  @override
  Future<bool> openAccessSettings() async {
    opens++;
    return true;
  }

  @override
  Future<void> retryCleanup() async => retries++;
}

const _granted = DndCapability(
  mode: DndMode.automaticRule,
  accessGranted: true,
  sdk: 35,
  statusObservable: true,
);
const _noAccess = DndCapability(mode: DndMode.automaticRule, sdk: 34);

void main() {
  late AppDatabase db;
  late _FixedFocus focus;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<ProviderContainer> pump(
    WidgetTester tester,
    FocusModeState s, {
    Widget child = const FocusModeSettingsSection(),
    AppThemeDefinition theme = ThemeRegistry.light,
    double textScale = 1,
  }) async {
    focus = _FixedFocus(s);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          focusModeProvider.overrideWith(() => focus),
        ],
        child: themedApp(
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
          theme: theme,
          textScale: textScale,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.byType(SingleChildScrollView)),
    );
  }

  test('settings status wording per capability (prototype v0.2)', () {
    expect(dndSettingsStatus(_noAccess, false), 'Off · needs one-time access');
    expect(dndSettingsStatus(_noAccess, true), 'Needs access');
    expect(dndSettingsStatus(_granted, false), 'Off · access granted');
    expect(
      dndSettingsStatus(_granted, true),
      'On during the session, including breaks and pauses',
    );
    expect(
      dndSettingsStatus(DndCapability.unsupported, true),
      contains('yourself'),
    );
    expect(
      dndSettingsStatus(const DndCapability(mode: DndMode.manualOnly), false),
      contains('yourself'),
    );
  });

  test('badges never claim more than is known', () {
    expect(dndBadgeText(DndStatus.active), 'Do Not Disturb on');
    expect(dndBadgeText(DndStatus.requested), 'Do Not Disturb requested');
    expect(dndBadgeText(DndStatus.off), isNull);
    expect(dndBadgeText(DndStatus.unsupported), isNull);
    final shown = {for (final s in DndStatus.values) ?dndBadgeText(s)};
    expect(shown.where((t) => t == 'Do Not Disturb on'), hasLength(1));
  });

  testWidgets('turning DND on without access explains first; Not now saves '
      'nothing and opens nothing', (tester) async {
    final c = await pump(tester, const FocusModeState(capability: _noAccess));
    expect(find.text('Off · needs one-time access'), findsOneWidget);
    await tester.tap(find.text('Do Not Disturb during session'));
    await tester.pumpAndSettle();
    expect(find.text('Do Not Disturb during focus'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(focus.opens, 0);
    expect(c.read(settingsControllerProvider).value!.dndEnabled, isFalse);
  });

  testWidgets('Open settings saves the intent and opens the access screen', (
    tester,
  ) async {
    final c = await pump(tester, const FocusModeState(capability: _noAccess));
    await tester.tap(find.text('Do Not Disturb during session'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(focus.opens, 1);
    expect(c.read(settingsControllerProvider).value!.dndEnabled, isTrue);
  });

  testWidgets('with access: toggles directly, no sheet', (tester) async {
    final c = await pump(tester, const FocusModeState(capability: _granted));
    expect(find.text('Do Not Disturb access'), findsNothing);
    await tester.tap(find.text('Do Not Disturb during session'));
    await tester.pumpAndSettle();
    expect(find.text('Do Not Disturb during focus'), findsNothing);
    expect(c.read(settingsControllerProvider).value!.dndEnabled, isTrue);
  });

  testWidgets('unsupported platform: switch disabled with manual guidance', (
    tester,
  ) async {
    await pump(
      tester,
      const FocusModeState(capability: DndCapability.unsupported),
    );
    expect(find.textContaining('yourself'), findsOneWidget);
    final sw = tester.widget<Switch>(find.byType(Switch));
    expect(sw.onChanged, isNull);
  });

  testWidgets('cleanup failure: prominent warning with Try again and, for lost '
      'access, Open settings', (tester) async {
    await pump(
      tester,
      const FocusModeState(
        capability: _noAccess,
        dnd: DndStatus.cleanupFailed,
        cleanupFailure: DndFailureKind.accessDenied,
      ),
    );
    expect(find.text('Do Not Disturb may still be on'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(focus.retries, 1);
    await tester.ensureVisible(find.text('Open settings').first);
    await tester.tap(find.text('Open settings').first);
    expect(focus.opens, 1);
  });

  testWidgets('active-screen badges: verified DND and held screen only', (
    tester,
  ) async {
    await pump(
      tester,
      const FocusModeState(dnd: DndStatus.active, keepAwakeHeld: true),
      child: const SessionEffectsBadges(),
    );
    expect(find.text('Do Not Disturb on'), findsOneWidget);
    expect(find.text('Screen stays on'), findsOneWidget);
  });

  for (final theme in ThemeRegistry.all) {
    testWidgets('${theme.displayName} at 200% text: no overflow', (
      tester,
    ) async {
      setViewport(tester, const Size(360, 800));
      await pump(
        tester,
        const FocusModeState(
          capability: _noAccess,
          dnd: DndStatus.cleanupFailed,
          cleanupFailure: DndFailureKind.accessDenied,
        ),
        theme: theme,
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    });
  }
}
