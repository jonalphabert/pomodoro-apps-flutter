import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/clock/clock.dart';
import 'package:focusflow/core/clock/platform_session_clock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(PlatformSessionClock.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('no adapter: Stopwatch fallback, no boot token, never throws', () async {
    final clock = PlatformSessionClock();
    await clock.resync().timeout(const Duration(seconds: 5));
    expect(clock.source, MonotonicSource.stopwatchFallback);
    expect(clock.bootToken, isNull);
    final a = clock.now().monotonicMs;
    final b = clock.now().monotonicMs;
    expect(b, greaterThanOrEqualTo(a));
  });

  test(
    'Android adapter: anchors on elapsedRealtime with a boot token',
    () async {
      var elapsed = 500000;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'sample');
        return {'elapsedRealtimeMs': elapsed, 'bootCount': 42};
      });
      final clock = PlatformSessionClock();
      await clock.resync();
      expect(clock.source, MonotonicSource.androidElapsedRealtime);
      expect(clock.bootToken, 'android-boot:42');
      expect(clock.now().monotonicMs, greaterThanOrEqualTo(500000));
      expect(clock.now().monotonicMs, lessThan(500000 + 5000));

      // Device slept 10 min: the Stopwatch did not see it, the re-anchor does.
      elapsed += 600000;
      await clock.resync();
      expect(clock.now().monotonicMs, greaterThanOrEqualTo(1100000));
    },
  );

  test('re-anchoring never moves time backwards', () async {
    var elapsed = 900000;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => {'elapsedRealtimeMs': elapsed, 'bootCount': 1},
    );
    final clock = PlatformSessionClock();
    await clock.resync();
    final before = clock.now().monotonicMs;
    elapsed -= 5000; // bogus earlier reading
    await clock.resync();
    expect(clock.now().monotonicMs, greaterThanOrEqualTo(before));
  });

  test('adapter failure after a good anchor keeps the anchor', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => {'elapsedRealtimeMs': 777000, 'bootCount': null},
    );
    final clock = PlatformSessionClock();
    await clock.resync();
    expect(clock.bootToken, isNull, reason: 'no BOOT_COUNT → unknown boot');
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => throw PlatformException(code: 'x'),
    );
    await clock.resync();
    expect(clock.source, MonotonicSource.androidElapsedRealtime);
    expect(clock.now().monotonicMs, greaterThanOrEqualTo(777000));
  });

  test('malformed reply falls back instead of throwing', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => {'elapsedRealtimeMs': 'soon'},
    );
    final clock = PlatformSessionClock();
    await clock.resync();
    expect(clock.source, MonotonicSource.stopwatchFallback);
  });

  test('adapter appearing after fallback values were used keeps the origin '
      'and never claims a boot token', () async {
    final clock = PlatformSessionClock();
    final early = clock.now().monotonicMs; // fallback origin in use
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => {'elapsedRealtimeMs': 99000000, 'bootCount': 3},
    );
    await clock.resync();
    final later = clock.now().monotonicMs;
    expect(later, greaterThanOrEqualTo(early));
    expect(later - early, lessThan(5000), reason: 'no jump to the new origin');
    expect(clock.bootToken, isNull);
  });

  testWidgets('no adapter inside a widget test completes via the timeout', (
    tester,
  ) async {
    final clock = PlatformSessionClock();
    var done = false;
    unawaited(clock.resync().then((_) => done = true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(done, isTrue);
  });
}
