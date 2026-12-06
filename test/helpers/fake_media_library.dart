import 'dart:async';

import 'package:focusflow/features/music/domain/media_library_port.dart';

MediaStoreRow msRow(
  int id, {
  String? title,
  String? artist = 'Artist',
  String mime = 'audio/mpeg',
  String? displayName,
  int? durationMs = 180000,
  int? size = 4000000,
}) => MediaStoreRow(
  mediaId: id,
  title: title ?? 'Song $id',
  artist: artist,
  album: 'Album',
  displayName: displayName ?? 'song_$id.mp3',
  durationMs: durationMs,
  mimeType: mime,
  sizeBytes: size,
  modifiedSeconds: 1700000000,
);

/// Deterministic, scriptable media port for application/widget tests.
/// Never touches real media.
class FakeMediaLibrary implements MediaLibraryPort {
  FakeMediaLibrary({
    this.permission = MediaPermission.granted,
    MediaPermission? requestResult,
    Map<String, List<MediaStoreRow>>? volumes,
    this.supportsScan = true,
    this.supportsImport = true,
  }) : requestResult = requestResult ?? permission,
       volumes = volumes ?? {};

  MediaPermission permission;
  MediaPermission requestResult;
  Map<String, List<MediaStoreRow>> volumes;
  @override
  bool supportsScan;
  @override
  bool supportsImport;

  /// Volume → failure thrown by openVolume.
  final openFailures = <String, MediaFailure>{};

  /// Volume → (batch index, failure) thrown by readBatch.
  final readFailures = <String, ({int atBatch, MediaFailure failure})>{};

  /// Called before every readBatch returns (after rows are computed).
  void Function(String volume, int batchIndex)? onRead;

  /// When set, readBatch waits for it (one-shot, cleared after use).
  Completer<void>? readGate;

  /// listVolumes answers after the first scan pass (simulate unmount).
  List<String>? volumesAfterFirstList;

  ImportSelection nextPick = const ImportSelection(
    cancelled: true,
    documents: [],
  );
  final checkResults = <String, SourceCheck>{};

  int requestCount = 0;
  int settingsOpened = 0;
  int listCount = 0;
  final openHandles = <int, ({String volume, int offset, int batch})>{};
  final closed = <int>[];
  var _nextHandle = 1;

  @override
  Future<MediaPermission> permissionStatus() async => permission;

  @override
  Future<MediaPermission> requestPermission() async {
    requestCount++;
    permission = requestResult;
    return permission;
  }

  @override
  Future<bool> openAppSettings() async {
    settingsOpened++;
    return true;
  }

  @override
  Future<List<String>> listVolumes() async {
    listCount++;
    if (listCount > 1 && volumesAfterFirstList != null) {
      return volumesAfterFirstList!;
    }
    return volumes.keys.toList();
  }

  @override
  Future<int> openVolume(String volume) async {
    if (permission != MediaPermission.granted) {
      throw const MediaFailure(MediaFailureKind.denied);
    }
    final f = openFailures[volume];
    if (f != null) throw f;
    if (!volumes.containsKey(volume)) {
      throw const MediaFailure(MediaFailureKind.unavailable);
    }
    final h = _nextHandle++;
    openHandles[h] = (volume: volume, offset: 0, batch: 0);
    return h;
  }

  @override
  Future<MediaStoreBatch> readBatch(int handle, {int max = 250}) async {
    final gate = readGate;
    if (gate != null) {
      readGate = null;
      await gate.future;
    }
    final h = openHandles[handle];
    if (h == null) throw const MediaFailure(MediaFailureKind.unexpected);
    final f = readFailures[h.volume];
    if (f != null && f.atBatch == h.batch) {
      openHandles.remove(handle);
      throw f.failure;
    }
    final rows = volumes[h.volume]!;
    final end = h.offset + max >= rows.length;
    final slice = rows.sublist(h.offset, end ? rows.length : h.offset + max);
    onRead?.call(h.volume, h.batch);
    if (end) {
      openHandles.remove(handle);
      closed.add(handle);
    } else {
      openHandles[handle] = (
        volume: h.volume,
        offset: h.offset + max,
        batch: h.batch + 1,
      );
    }
    return MediaStoreBatch(rows: slice, end: end);
  }

  @override
  Future<void> closeVolume(int handle) async {
    openHandles.remove(handle);
    closed.add(handle);
  }

  @override
  Future<ImportSelection> pickDocuments() async => nextPick;

  @override
  Future<List<SourceCheck>> check(List<SourceRef> sources) async => [
    for (final s in sources) checkResults[s.locator] ?? SourceCheck.available,
  ];
}
