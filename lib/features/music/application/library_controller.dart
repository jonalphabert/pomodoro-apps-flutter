import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../domain/media_library_port.dart';
import '../domain/media_mapping.dart';
import '../domain/track.dart';
import '../domain/track_metadata.dart';
import '../domain/track_repository.dart';

/// Bumped after every committed catalog/playlist change so list views can
/// reload. Never bumped per row (at most per throttled scan batch).
class MusicRevision extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final musicRevisionProvider = NotifierProvider<MusicRevision, int>(
  MusicRevision.new,
);

/// Application scan state (not persisted; Database_local has no columns
/// for it on purpose).
enum ScanPhase { idle, scanning, completed, partial, cancelled, denied, failed }

class ScanProgress {
  const ScanProgress({
    this.processed = 0,
    this.added = 0,
    this.updated = 0,
    this.restored = 0,
    this.markedMissing = 0,
    this.flagged = 0,
    this.skipped = 0,
    this.volumesCompleted = 0,
    this.volumesFailed = 0,
    this.volumesNotAttached = 0,
    this.importsChecked = 0,
    this.importsUnverified = 0,
  });

  static const zero = ScanProgress();

  /// Candidate rows received from the provider.
  final int processed;
  final int added;
  final int updated;
  final int restored;

  /// Confirmed missing after a complete, authorised volume enumeration.
  final int markedMissing;

  /// Suspected ID reuse, kept unavailable for review.
  final int flagged;

  /// Rows that were not MP3 candidates or had no usable identity.
  final int skipped;
  final int volumesCompleted;
  final int volumesFailed;

  /// Volumes known from earlier scans that are not attached now (their
  /// songs are left unchanged).
  final int volumesNotAttached;
  final int importsChecked;

  /// Imported files whose provider could not be reached (left unchanged).
  final int importsUnverified;

  ScanProgress copyWith({
    int? processed,
    int? added,
    int? updated,
    int? restored,
    int? markedMissing,
    int? flagged,
    int? skipped,
    int? volumesCompleted,
    int? volumesFailed,
    int? volumesNotAttached,
    int? importsChecked,
    int? importsUnverified,
  }) => ScanProgress(
    processed: processed ?? this.processed,
    added: added ?? this.added,
    updated: updated ?? this.updated,
    restored: restored ?? this.restored,
    markedMissing: markedMissing ?? this.markedMissing,
    flagged: flagged ?? this.flagged,
    skipped: skipped ?? this.skipped,
    volumesCompleted: volumesCompleted ?? this.volumesCompleted,
    volumesFailed: volumesFailed ?? this.volumesFailed,
    volumesNotAttached: volumesNotAttached ?? this.volumesNotAttached,
    importsChecked: importsChecked ?? this.importsChecked,
    importsUnverified: importsUnverified ?? this.importsUnverified,
  );

  ScanProgress _plus(UpsertResult r) => copyWith(
    added: added + r.added,
    updated: updated + r.updated,
    restored: restored + r.restored,
    flagged: flagged + r.flagged,
  );
}

class ImportSummary {
  const ImportSummary({
    this.added = 0,
    this.alreadyInLibrary = 0,
    this.notMp3 = 0,
    this.noDurableAccess = 0,
    this.unavailable = 0,
    this.failed = 0,
  });

  final int added;
  final int alreadyInLibrary;
  final int notMp3;
  final int noDurableAccess;
  final int unavailable;
  final int failed;

  int get rejected => notMp3 + noDurableAccess + unavailable + failed;
}

class LibraryState {
  const LibraryState({
    this.supportsScan = true,
    this.supportsImport = true,
    this.permission,
    this.permissionRevoked = false,
    this.scan = ScanPhase.idle,
    this.progress = ScanProgress.zero,
    this.cancelling = false,
    this.importing = false,
    this.lastImport,
    this.importFailed = false,
  });

  final bool supportsScan;
  final bool supportsImport;

  /// `null` until first checked (no prompt involved).
  final MediaPermission? permission;

  /// Access was granted earlier in this run and is gone now.
  final bool permissionRevoked;
  final ScanPhase scan;
  final ScanProgress progress;
  final bool cancelling;
  final bool importing;
  final ImportSummary? lastImport;
  final bool importFailed;

  bool get busy => scan == ScanPhase.scanning || importing;
  bool get hasAccess => permission == MediaPermission.granted;

  LibraryState copyWith({
    bool? supportsScan,
    bool? supportsImport,
    MediaPermission? permission,
    bool? permissionRevoked,
    ScanPhase? scan,
    ScanProgress? progress,
    bool? cancelling,
    bool? importing,
    ImportSummary? Function()? lastImport,
    bool? importFailed,
  }) => LibraryState(
    supportsScan: supportsScan ?? this.supportsScan,
    supportsImport: supportsImport ?? this.supportsImport,
    permission: permission ?? this.permission,
    permissionRevoked: permissionRevoked ?? this.permissionRevoked,
    scan: scan ?? this.scan,
    progress: progress ?? this.progress,
    cancelling: cancelling ?? this.cancelling,
    importing: importing ?? this.importing,
    lastImport: lastImport != null ? lastImport() : this.lastImport,
    importFailed: importFailed ?? this.importFailed,
  );
}

/// The single, app-scoped owner of library scanning and importing
/// (docs/MUSIC_LIBRARY.md §6). One operation at a time: a second Scan tap
/// joins the running scan; Import while busy is rejected.
///
/// Reconciliation per volume: rows are upserted in bounded batches (one
/// transaction each); only after a complete enumeration, with permission
/// and the volume re-verified, are unseen rows of *that volume* marked
/// missing. Cancellation, permission loss, cursor failure or a detached
/// volume leave every unseen row untouched.
class LibraryController extends Notifier<LibraryState> {
  static const batchSize = 250;
  static const _revisionThrottle = Duration(milliseconds: 1500);

  int _runId = 0;
  bool _cancelRequested = false;
  Future<void>? _scanFuture;
  DateTime _lastBump = DateTime.fromMillisecondsSinceEpoch(0);

  MediaLibraryPort get _port => ref.read(mediaLibraryProvider);
  TrackRepository get _tracks => ref.read(trackRepositoryProvider);

  @override
  LibraryState build() {
    final port = ref.watch(mediaLibraryProvider);
    return LibraryState(
      supportsScan: port.supportsScan,
      supportsImport: port.supportsImport,
      permission: port.supportsScan ? null : MediaPermission.unsupported,
    );
  }

  /// Reads the current permission without prompting (Music tab opened,
  /// app resumed). Detects revocation since the last known grant.
  Future<void> refreshPermission() async {
    if (!state.supportsScan) return;
    final MediaPermission now;
    try {
      now = await _port.permissionStatus();
    } on MediaFailure {
      return;
    }
    if (!ref.mounted) return;
    _setPermission(now);
  }

  void _setPermission(MediaPermission now) {
    final revoked =
        now != MediaPermission.granted &&
        (state.permission == MediaPermission.granted ||
            state.permissionRevoked);
    state = state.copyWith(permission: now, permissionRevoked: revoked);
  }

  Future<bool> openAppSettings() async {
    try {
      return await _port.openAppSettings();
    } on MediaFailure {
      return false;
    }
  }

  /// User-triggered Scan / Refresh. Requests permission only here.
  Future<void> scan() {
    final running = _scanFuture;
    if (running != null) return running; // coalesce double taps
    if (state.importing || !state.supportsScan) return Future.value();
    final f = _runScan().whenComplete(() => _scanFuture = null);
    _scanFuture = f;
    return f;
  }

  void cancelScan() {
    if (state.scan != ScanPhase.scanning) return;
    _cancelRequested = true;
    state = state.copyWith(cancelling: true);
  }

  bool _live(int run) => ref.mounted && run == _runId;
  bool _stop(int run) => !_live(run) || _cancelRequested;

  Future<void> _runScan() async {
    final logger = ref.read(appLoggerProvider);
    final run = ++_runId;
    _cancelRequested = false;
    state = state.copyWith(
      scan: ScanPhase.scanning,
      progress: ScanProgress.zero,
      cancelling: false,
      lastImport: () => null,
      importFailed: false,
    );
    var phase = ScanPhase.failed;
    try {
      var perm = await _port.permissionStatus();
      if (perm != MediaPermission.granted) {
        perm = await _port.requestPermission();
      }
      if (!_live(run)) return;
      _setPermission(perm);
      phase = perm == MediaPermission.granted
          ? await _scanMediaStore(run)
          : ScanPhase.denied;
      // Imported files are an independent scope: verified even without
      // media permission.
      if (!_stop(run)) await _verifyImports(run);
      if (_cancelRequested) phase = ScanPhase.cancelled;
    } on MediaFailure catch (e) {
      phase = e.kind == MediaFailureKind.denied
          ? ScanPhase.denied
          : ScanPhase.failed;
    } catch (e) {
      logger.warning('music', 'scan failed', e);
      phase = ScanPhase.failed;
    } finally {
      if (_live(run)) {
        state = state.copyWith(scan: phase, cancelling: false);
        _bump(force: true);
      }
    }
  }

  Future<ScanPhase> _scanMediaStore(int run) async {
    final logger = ref.read(appLoggerProvider);
    final volumes = [
      for (final v in await _port.listVolumes())
        if (TrackMetadata.isValidVolumeName(v)) v.toLowerCase(),
    ];
    final known = await _tracks.mediaStoreVolumes();
    var progress = state.progress.copyWith(
      volumesNotAttached: known.difference(volumes.toSet()).length,
    );
    state = state.copyWith(progress: progress);
    var incomplete = false;

    for (final volume in volumes) {
      if (_stop(run)) return ScanPhase.cancelled;
      final seen = <String>{};
      var complete = false;
      int? handle;
      try {
        handle = await _port.openVolume(volume);
        while (true) {
          if (_stop(run)) break;
          final batch = await _port.readBatch(handle!, max: batchSize);
          if (batch.end) handle = null; // closed natively
          if (_stop(run)) break; // stale callback: do not write
          final candidates = <TrackCandidate>[];
          var skipped = 0;
          for (final row in batch.rows) {
            final c = MediaMapping.fromMediaStore(volume, row);
            if (c == null) {
              skipped++;
            } else {
              candidates.add(c);
            }
          }
          final result = await _tracks.upsertBatch(candidates);
          // Track identities only once their batch is committed.
          seen.addAll(candidates.map((c) => c.sourceKey));
          progress = progress
              ._plus(result)
              .copyWith(
                processed: progress.processed + candidates.length,
                skipped: progress.skipped + skipped,
              );
          if (!_live(run)) break;
          state = state.copyWith(progress: progress);
          _bump();
          if (batch.end) {
            complete = true;
            break;
          }
        }
      } on MediaFailure catch (e) {
        logger.warning('music', 'volume scan stopped: ${e.kind.name}');
        if (e.kind == MediaFailureKind.denied) {
          _setPermission(MediaPermission.notGranted);
          progress = progress.copyWith(
            volumesFailed: progress.volumesFailed + 1,
          );
          state = state.copyWith(progress: progress);
          return ScanPhase.partial;
        }
        progress = progress.copyWith(volumesFailed: progress.volumesFailed + 1);
      } finally {
        if (handle != null) await _port.closeVolume(handle);
      }
      if (!_live(run)) return ScanPhase.cancelled;
      if (!complete) {
        if (_cancelRequested) return ScanPhase.cancelled;
        incomplete = true;
        state = state.copyWith(progress: progress);
        continue;
      }

      // Finalise only with authorisation and scope re-verified now.
      final verified = await _scopeStillValid(volume);
      if (_stop(run)) return ScanPhase.cancelled;
      if (!verified) {
        incomplete = true;
        progress = progress.copyWith(volumesFailed: progress.volumesFailed + 1);
        state = state.copyWith(progress: progress);
        continue;
      }
      try {
        final missing = await _tracks.markMissingExcept(
          kind: SourceKind.mediastore,
          keyPrefix: TrackMetadata.mediaStoreVolumePrefix(volume),
          seenKeys: seen,
        );
        progress = progress.copyWith(
          markedMissing: progress.markedMissing + missing,
          volumesCompleted: progress.volumesCompleted + 1,
        );
      } catch (e) {
        logger.warning('music', 'reconciliation not committed', e);
        incomplete = true;
        progress = progress.copyWith(volumesFailed: progress.volumesFailed + 1);
      }
      if (_live(run)) state = state.copyWith(progress: progress);
    }
    if (_cancelRequested) return ScanPhase.cancelled;
    if (!incomplete) return ScanPhase.completed;
    return progress.volumesCompleted > 0 || progress.processed > 0
        ? ScanPhase.partial
        : ScanPhase.failed;
  }

  Future<bool> _scopeStillValid(String volume) async {
    try {
      final perm = await _port.permissionStatus();
      if (perm != MediaPermission.granted) {
        _setPermission(perm);
        return false;
      }
      final volumes = await _port.listVolumes();
      return volumes.map((v) => v.toLowerCase()).contains(volume);
    } on MediaFailure {
      return false;
    }
  }

  /// Re-checks grants/existence of imported (SAF) files, bounded pages.
  /// Only definitive answers are written; unreachable providers leave the
  /// stored availability unchanged.
  Future<void> _verifyImports(int run) async {
    var offset = 0;
    var checked = 0;
    var unverified = 0;
    while (!_stop(run)) {
      final page = await _tracks.bySourceKind(
        SourceKind.saf,
        offset: offset,
        limit: 200,
      );
      if (page.isEmpty) break;
      offset += page.length;
      final results = await _port.check([
        for (final t in page)
          SourceRef(kind: t.sourceKind.sql, locator: t.locator),
      ]);
      if (_stop(run)) return;
      final updates = <String, TrackAvailability>{};
      for (var i = 0; i < page.length; i++) {
        final res = i < results.length ? results[i] : SourceCheck.unavailable;
        final current = page[i].availability;
        final TrackAvailability? next = switch (res) {
          // Existence is not decodability: a corrupt mark stays.
          SourceCheck.available =>
            current == TrackAvailability.corrupt
                ? null
                : TrackAvailability.available,
          SourceCheck.missing => TrackAvailability.missing,
          SourceCheck.denied => TrackAvailability.denied,
          SourceCheck.corrupt => TrackAvailability.corrupt,
          SourceCheck.unavailable => null,
        };
        if (res == SourceCheck.unavailable) unverified++;
        if (next != null && next != current) updates[page[i].id] = next;
      }
      await _tracks.setAvailability(updates);
      checked += page.length;
      if (_live(run)) {
        state = state.copyWith(
          progress: state.progress.copyWith(
            importsChecked: checked,
            importsUnverified: unverified,
          ),
        );
      }
    }
  }

  /// System document picker → validated SAF rows (one transaction).
  Future<void> importFiles() async {
    if (state.busy || !state.supportsImport) return;
    final logger = ref.read(appLoggerProvider);
    state = state.copyWith(
      importing: true,
      lastImport: () => null,
      importFailed: false,
    );
    try {
      final selection = await _port.pickDocuments();
      if (!ref.mounted) return;
      if (selection.cancelled) {
        state = state.copyWith(importing: false);
        return;
      }
      final candidates = <TrackCandidate>[];
      var notMp3 = 0, noGrant = 0, unavailable = 0, failed = 0;
      for (final d in selection.documents) {
        final r = MediaMapping.fromDocument(d);
        switch (r.status) {
          case ImportItemStatus.ok:
            candidates.add(r.candidate!);
          case ImportItemStatus.notMp3:
            notMp3++;
          case ImportItemStatus.noDurableAccess:
            noGrant++;
          case ImportItemStatus.unavailable:
            unavailable++;
          case ImportItemStatus.failed:
            failed++;
        }
      }
      final result = await _tracks.upsertBatch(candidates);
      if (!ref.mounted) return;
      state = state.copyWith(
        importing: false,
        lastImport: () => ImportSummary(
          added: result.added,
          alreadyInLibrary: result.updated + result.unchanged + result.flagged,
          notMp3: notMp3,
          noDurableAccess: noGrant,
          unavailable: unavailable,
          failed: failed,
        ),
      );
      _bump(force: true);
    } catch (e) {
      logger.warning('music', 'import failed', e);
      if (ref.mounted) {
        state = state.copyWith(importing: false, importFailed: true);
      }
    }
  }

  void dismissImportResult() =>
      state = state.copyWith(lastImport: () => null, importFailed: false);

  void _bump({bool force = false}) {
    final now = DateTime.now();
    if (!force && now.difference(_lastBump) < _revisionThrottle) return;
    _lastBump = now;
    ref.read(musicRevisionProvider.notifier).bump();
  }
}

final libraryControllerProvider =
    NotifierProvider<LibraryController, LibraryState>(LibraryController.new);
