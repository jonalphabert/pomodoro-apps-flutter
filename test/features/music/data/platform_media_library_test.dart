import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/features/music/data/platform_media_library.dart';
import 'package:focusflow/features/music/domain/media_library_port.dart';

/// Dart side of the `focusflow/media` channel contract. The Kotlin side
/// (MediaLibraryChannel.kt) is NOT exercised here - it needs a device.
/// These tests prove that untrusted channel values are type-checked and
/// that platform errors become typed failures.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('focusflow/media');
  final calls = <MethodCall>[];
  late Object? Function(MethodCall call) reply;
  final port = AndroidMediaLibrary();

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return reply(call);
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  test('permission strings map to states; unknown is notGranted', () async {
    for (final (raw, expected) in [
      ('granted', MediaPermission.granted),
      ('denied', MediaPermission.denied),
      ('permanentlyDenied', MediaPermission.permanentlyDenied),
      ('weird', MediaPermission.notGranted),
    ]) {
      reply = (_) => raw;
      expect(await port.permissionStatus(), expected);
    }
  });

  test('listVolumes drops non-string entries', () async {
    reply = (_) => ['external_primary', 42, null, '1a2b-3c4d'];
    expect(await port.listVolumes(), ['external_primary', '1a2b-3c4d']);
  });

  test('readBatch type-checks every field and skips bad rows', () async {
    reply = (call) {
      expect(call.arguments, {'handle': 7, 'max': 250});
      return {
        'end': true,
        'rows': [
          {
            'id': 5,
            'displayName': 'a.mp3',
            'title': 'A',
            'artist': 3, // wrong type -> null
            'durationMs': 'long', // wrong type -> null
            'mime': 'audio/mpeg',
            'size': 10,
            'modifiedSec': 1700000000,
          },
          {'id': -1, 'mime': 'audio/mpeg'}, // invalid id
          {'title': 'no id'},
          'not a map',
        ],
      };
    };
    final batch = await port.readBatch(7);
    expect(batch.end, isTrue);
    expect(batch.rows, hasLength(1));
    final r = batch.rows.single;
    expect(r.mediaId, 5);
    expect(r.artist, isNull);
    expect(r.durationMs, isNull);
    expect(r.sizeBytes, 10);
  });

  test('platform error codes become typed failures', () async {
    for (final (code, kind) in [
      ('denied', MediaFailureKind.denied),
      ('unavailable', MediaFailureKind.unavailable),
      ('busy', MediaFailureKind.busy),
      ('unsupported', MediaFailureKind.unsupported),
      ('failed', MediaFailureKind.unexpected),
    ]) {
      reply = (_) => throw PlatformException(code: code);
      await expectLater(
        port.openVolume('external_primary'),
        throwsA(isA<MediaFailure>().having((f) => f.kind, 'kind', kind)),
      );
    }
  });

  test('null handle is an unexpected failure; close is best effort', () async {
    reply = (_) => null;
    await expectLater(
      port.openVolume('external_primary'),
      throwsA(isA<MediaFailure>()),
    );
    reply = (_) => throw PlatformException(code: 'failed');
    await port.closeVolume(1); // does not throw
  });

  test('picker: cancelled, statuses, and over-cap items', () async {
    reply = (_) => {'cancelled': true};
    expect((await port.pickDocuments()).cancelled, isTrue);

    reply = (_) => {
      'cancelled': false,
      'skipped': 2,
      'items': [
        {
          'status': 'ok',
          'key': 'com.android.externalstorage.documents/primary:a.mp3',
          'locator': 'content://com.android.externalstorage.documents/x',
          'mime': 'audio/mpeg',
          'modifiedMs': 1,
        },
        {'status': 'noDurableAccess'},
        {'status': 'bogus'},
      ],
    };
    final sel = await port.pickDocuments();
    expect(sel.cancelled, isFalse);
    expect(
      [for (final d in sel.documents) d.status],
      [
        ImportItemStatus.ok,
        ImportItemStatus.noDurableAccess,
        ImportItemStatus.failed,
        ImportItemStatus.failed,
        ImportItemStatus.failed,
      ],
    );
  });

  test('check is chunked at 200 and unknown answers are unavailable', () async {
    reply = (call) {
      final items = (call.arguments as Map)['items'] as List;
      return [for (var i = 0; i < items.length; i++) i == 0 ? 'missing' : 'x'];
    };
    final refs = [
      for (var i = 0; i < 450; i++)
        SourceRef(kind: 'mediastore', locator: 'content://media/e/$i'),
    ];
    final out = await port.check(refs);
    expect(calls, hasLength(3));
    expect(out, hasLength(450));
    expect(out[0], SourceCheck.missing);
    expect(out[200], SourceCheck.missing);
    expect(out[1], SourceCheck.unavailable);
  });

  test('missing plugin reports unsupported, never empty', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await expectLater(
      port.listVolumes(),
      throwsA(
        isA<MediaFailure>().having(
          (f) => f.kind,
          'kind',
          MediaFailureKind.unsupported,
        ),
      ),
    );
  });

  test('UnsupportedMediaLibrary reports capability state', () async {
    const u = UnsupportedMediaLibrary();
    expect(u.supportsScan, isFalse);
    expect(await u.permissionStatus(), MediaPermission.unsupported);
    expect(
      await u.check([const SourceRef(kind: 'saf', locator: 'content://x')]),
      [SourceCheck.unavailable],
    );
    await expectLater(u.listVolumes(), throwsA(isA<MediaFailure>()));
  });
}
