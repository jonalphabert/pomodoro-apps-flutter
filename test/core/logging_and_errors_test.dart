import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/core/error/app_failure.dart';
import 'package:focusflow/core/logging/app_logger.dart';

void main() {
  group('AppLogger', () {
    test('redacts content/file URIs and filesystem paths', () {
      expect(
        AppLogger.redact(
          'play content://media/external/audio/media/42 | retry',
        ),
        'play <uri>| retry',
      );
      expect(
        AppLogger.redact('open file:///storage/emulated/0/Music/a.mp3'),
        'open <uri>',
      );
      expect(
        AppLogger.redact('at /storage/emulated/0/Music/My Song.mp3'),
        'at <path>',
      );
      expect(AppLogger.redact(r'at C:\Users\me\x.db'), 'at <path>');
      expect(AppLogger.redact('3 tracks scanned'), '3 tracks scanned');
    });

    test('filters below the minimum level and redacts error text', () {
      final lines = <String>[];
      final log = AppLogger(
        minLevel: LogLevel.warning,
        sink: (l, tag, m) => lines.add('${l.name}/$tag/$m'),
      );
      log.debug('t', 'hidden');
      log.info('t', 'hidden');
      log.warning('db', 'slow', Exception('content://x/1'));
      log.error('db', 'failed');
      expect(lines, ['warning/db/slow | Exception: <uri>', 'error/db/failed']);
    });
  });

  group('AppFailure', () {
    test('wraps unknown errors without leaking their message to the UI', () {
      final f = AppFailure.from(
        StateError('/data/user/0/app/db secret'),
        fallback: FailureKind.database,
      );
      expect(f.kind, FailureKind.database);
      expect(f.userMessage, isNot(contains('/data')));
      expect(f.debugDetail, 'StateError');
    });

    test('preserves an existing AppFailure', () {
      const original = AppFailure(FailureKind.permission);
      expect(AppFailure.from(original), same(original));
    });

    test('every kind has a user message', () {
      for (final k in FailureKind.values) {
        expect(AppFailure(k).userMessage, isNotEmpty);
      }
    });
  });
}
