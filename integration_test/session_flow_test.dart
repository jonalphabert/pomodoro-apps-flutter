// On-device Pomodoro smoke test (Phase 4). Uses the real Android clock
// adapter, real timers and an in-memory database (real app data untouched).
// Run: flutter test integration_test/session_flow_test.dart -d <DEVICE_ID>
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/app/app.dart';
import 'package:focusflow/app/providers.dart';
import 'package:focusflow/core/clock/clock.dart';
import 'package:focusflow/core/database/app_database.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('start, count down in real time, pause, resume, end', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    late ProviderContainer container;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        retry: (_, _) => null,
        child: Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            return const FocusFlowApp();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final clock = container.read(sessionClockProvider);
    expect(clock.source, MonotonicSource.androidElapsedRealtime);
    expect(clock.bootToken, isNotNull);

    await tester.tap(find.text('Start focus'));
    await tester.pumpAndSettle();
    expect(find.text('25:00'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();
    expect(find.text('24:58'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('24:58'), findsOneWidget);
    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('End session'));
    await tester.pumpAndSettle();
    expect(find.text('Start focus'), findsOneWidget);
  });
}
