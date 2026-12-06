import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/media_library_port.dart';

/// Android adapter over the `focusflow/media` channel
/// (`android/.../MediaLibraryChannel.kt`). Every value coming back is
/// treated as untrusted and type-checked here; platform errors become
/// typed [MediaFailure]s with fixed category messages.
class AndroidMediaLibrary implements MediaLibraryPort {
  AndroidMediaLibrary({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('focusflow/media');

  final MethodChannel _channel;

  @override
  bool get supportsScan => true;

  @override
  bool get supportsImport => true;

  @override
  Future<MediaPermission> permissionStatus() async =>
      _permission(await _invoke<String>('permissionStatus'));

  @override
  Future<MediaPermission> requestPermission() async =>
      _permission(await _invoke<String>('requestPermission'));

  @override
  Future<bool> openAppSettings() async =>
      await _invoke<bool>('openAppSettings') ?? false;

  @override
  Future<List<String>> listVolumes() async {
    final raw = await _invoke<List<Object?>>('listVolumes') ?? const [];
    return [
      for (final v in raw)
        if (v is String) v,
    ];
  }

  @override
  Future<int> openVolume(String volume) async {
    final h = await _invoke<int>('openVolume', {'volume': volume});
    if (h == null) throw const MediaFailure(MediaFailureKind.unexpected);
    return h;
  }

  @override
  Future<MediaStoreBatch> readBatch(int handle, {int max = 250}) async {
    final raw = await _invoke<Map<Object?, Object?>>('readBatch', {
      'handle': handle,
      'max': max,
    });
    if (raw == null) throw const MediaFailure(MediaFailureKind.unexpected);
    final rows = <MediaStoreRow>[];
    for (final r in (raw['rows'] as List<Object?>?) ?? const []) {
      if (r is! Map<Object?, Object?>) continue;
      final id = _int(r['id']);
      if (id == null || id < 0) continue;
      rows.add(
        MediaStoreRow(
          mediaId: id,
          displayName: _str(r['displayName']),
          title: _str(r['title']),
          artist: _str(r['artist']),
          album: _str(r['album']),
          durationMs: _int(r['durationMs']),
          mimeType: _str(r['mime']),
          sizeBytes: _int(r['size']),
          modifiedSeconds: _int(r['modifiedSec']),
        ),
      );
    }
    return MediaStoreBatch(rows: rows, end: raw['end'] == true);
  }

  @override
  Future<void> closeVolume(int handle) async {
    try {
      await _invoke<void>('closeVolume', {'handle': handle});
    } on MediaFailure {
      // Closing is best effort and idempotent.
    }
  }

  @override
  Future<ImportSelection> pickDocuments() async {
    final raw = await _invoke<Map<Object?, Object?>>('pickDocuments');
    if (raw == null || raw['cancelled'] == true) {
      return const ImportSelection(cancelled: true, documents: []);
    }
    final docs = <ImportedDocument>[];
    for (final r in (raw['items'] as List<Object?>?) ?? const []) {
      if (r is! Map<Object?, Object?>) continue;
      docs.add(
        ImportedDocument(
          status: _importStatus(_str(r['status'])),
          sourceKey: _str(r['key']),
          locator: _str(r['locator']),
          displayName: _str(r['displayName']),
          title: _str(r['title']),
          artist: _str(r['artist']),
          album: _str(r['album']),
          durationMs: _int(r['durationMs']),
          mimeType: _str(r['mime']),
          sizeBytes: _int(r['size']),
          modifiedAtMs: _int(r['modifiedMs']),
        ),
      );
    }
    // Selections above the native cap are reported as failed items.
    final skipped = _int(raw['skipped']) ?? 0;
    for (var i = 0; i < skipped; i++) {
      docs.add(const ImportedDocument(status: ImportItemStatus.failed));
    }
    return ImportSelection(cancelled: false, documents: docs);
  }

  @override
  Future<List<SourceCheck>> check(List<SourceRef> sources) async {
    final out = <SourceCheck>[];
    // The native side caps one call at 200 items.
    for (var i = 0; i < sources.length; i += 200) {
      final chunk = sources.sublist(
        i,
        i + 200 > sources.length ? sources.length : i + 200,
      );
      final raw = await _invoke<List<Object?>>('check', {
        'items': [
          for (final s in chunk) {'kind': s.kind, 'locator': s.locator},
        ],
      });
      final values = raw ?? const [];
      for (var j = 0; j < chunk.length; j++) {
        final v = j < values.length ? values[j] : null;
        out.add(
          SourceCheck.values.where((c) => c.name == v).firstOrNull ??
              SourceCheck.unavailable,
        );
      }
    }
    return out;
  }

  Future<T?> _invoke<T>(String method, [Object? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw MediaFailure(_kind(e.code), e.code);
    } on MissingPluginException {
      throw const MediaFailure(MediaFailureKind.unsupported, 'no channel');
    }
  }

  static MediaFailureKind _kind(String code) => switch (code) {
    'denied' => MediaFailureKind.denied,
    'unavailable' => MediaFailureKind.unavailable,
    'busy' => MediaFailureKind.busy,
    'unsupported' => MediaFailureKind.unsupported,
    'cancelled' => MediaFailureKind.unavailable,
    _ => MediaFailureKind.unexpected,
  };

  static MediaPermission _permission(String? v) => switch (v) {
    'granted' => MediaPermission.granted,
    'denied' => MediaPermission.denied,
    'permanentlyDenied' => MediaPermission.permanentlyDenied,
    _ => MediaPermission.notGranted,
  };

  static ImportItemStatus _importStatus(String? v) =>
      ImportItemStatus.values.where((s) => s.name == v).firstOrNull ??
      ImportItemStatus.failed;

  static String? _str(Object? v) => v is String ? v : null;
  static int? _int(Object? v) => v is int ? v : null;
}

/// iOS / desktop / web: no shared indexed music collection in this MVP.
/// Every operation reports an explicit capability state, never "empty".
class UnsupportedMediaLibrary implements MediaLibraryPort {
  const UnsupportedMediaLibrary();

  static const _failure = MediaFailure(MediaFailureKind.unsupported);

  @override
  bool get supportsScan => false;
  @override
  bool get supportsImport => false;
  @override
  Future<MediaPermission> permissionStatus() async =>
      MediaPermission.unsupported;
  @override
  Future<MediaPermission> requestPermission() async =>
      MediaPermission.unsupported;
  @override
  Future<bool> openAppSettings() async => false;
  @override
  Future<List<String>> listVolumes() => Future.error(_failure);
  @override
  Future<int> openVolume(String volume) => Future.error(_failure);
  @override
  Future<MediaStoreBatch> readBatch(int handle, {int max = 250}) =>
      Future.error(_failure);
  @override
  Future<void> closeVolume(int handle) async {}
  @override
  Future<ImportSelection> pickDocuments() => Future.error(_failure);
  @override
  Future<List<SourceCheck>> check(List<SourceRef> sources) async => [
    for (final _ in sources) SourceCheck.unavailable,
  ];
}

/// Platform choice for the composition root.
MediaLibraryPort platformMediaLibrary() =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android
    ? AndroidMediaLibrary()
    : const UnsupportedMediaLibrary();
