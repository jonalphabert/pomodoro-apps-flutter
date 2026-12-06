import 'package:unorm_dart/unorm_dart.dart' as unorm;

import 'track.dart';

/// Playlist name rules (PRD §6, Database_local.md §5).
///
/// * Display name: Dart `trim()` (all Unicode white space), 1–80 Unicode
///   code points. Code points are what SQLite `length()` counts, so the
///   Dart check and the SQL CHECK agree.
/// * `name_key`: NFKC → `toUpperCase().toLowerCase()` → NFKC. The double
///   case mapping plus an explicit `ß` → `ss` approximate Unicode full
///   case folding (final sigma, capital sharp s); it is locale-independent (Turkish dotted/dotless i are
///   not merged). SQLite NOCASE is never relied on for uniqueness; the
///   UNIQUE index on `name_key` is the final concurrency guard.
abstract final class PlaylistName {
  static const maxLength = 80;

  static String display(String raw) => raw.trim();

  static int lengthOf(String raw) => display(raw).runes.length;

  /// `null` when valid, otherwise the reason shown under the field.
  static String? validate(String raw) {
    final n = lengthOf(raw);
    if (n == 0) return 'Enter a name.';
    if (n > maxLength) return 'Use $maxLength characters or fewer.';
    return null;
  }

  static String key(String raw) {
    final folded = unorm
        .nfkc(display(raw))
        .toUpperCase()
        .toLowerCase()
        // Dart keeps sharp s under case mapping; full folding maps it to ss.
        .replaceAll('ß', 'ss');
    return unorm.nfkc(folded);
  }
}

class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  final String id;
  final String name;
  final int createdAtMs;
  final int updatedAtMs;

  @override
  bool operator ==(Object other) =>
      other is Playlist &&
      other.id == id &&
      other.name == name &&
      other.createdAtMs == createdAtMs &&
      other.updatedAtMs == updatedAtMs;

  @override
  int get hashCode => Object.hash(id, name, createdAtMs, updatedAtMs);
}

/// Aggregates for list rows and the focus-music selector (one query).
class PlaylistSummary {
  const PlaylistSummary({
    required this.id,
    required this.name,
    required this.trackCount,
    required this.availableCount,
    required this.knownDurationMs,
    required this.unknownDurationCount,
    required this.updatedAtMs,
  });

  final String id;
  final String name;
  final int trackCount;
  final int availableCount;

  /// Sum over *available* tracks with a known duration.
  final int knownDurationMs;

  /// Available tracks whose duration is unknown (shown as "+").
  final int unknownDurationCount;
  final int updatedAtMs;

  int get unavailableCount => trackCount - availableCount;
  bool get isEmpty => trackCount == 0;
  bool get hasPlayable => availableCount > 0;
}

class PlaylistDetail {
  const PlaylistDetail({required this.playlist, required this.tracks});

  final Playlist playlist;

  /// Members in persisted order (positions 0..n-1).
  final List<Track> tracks;

  List<String> get trackIds => [for (final t in tracks) t.id];
}

enum PlaylistFailureKind {
  invalidName,
  duplicateName,
  notFound,

  /// The requested order no longer matches the stored membership.
  staleOrder,

  /// A track to add no longer exists in the library.
  unknownTrack,
  storage,
}

class PlaylistFailure implements Exception {
  const PlaylistFailure(this.kind, {this.detail});

  final PlaylistFailureKind kind;

  /// Technical context for logs only (never names or metadata).
  final String? detail;

  String get userMessage => switch (kind) {
    PlaylistFailureKind.invalidName => 'Use a name of 1–80 characters.',
    PlaylistFailureKind.duplicateName =>
      'A playlist with this name already exists (names ignore case).',
    PlaylistFailureKind.notFound => 'This playlist no longer exists.',
    PlaylistFailureKind.staleOrder =>
      'The playlist changed. The latest order is shown; try again.',
    PlaylistFailureKind.unknownTrack =>
      'Some songs are no longer in the library.',
    PlaylistFailureKind.storage =>
      'The playlist could not be saved. Your music files are not affected.',
  };

  @override
  String toString() =>
      'PlaylistFailure(${kind.name}${detail == null ? '' : ': $detail'})';
}
