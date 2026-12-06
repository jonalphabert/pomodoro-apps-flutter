import 'track.dart';

/// Pure rules for untrusted external media metadata (Security.md
/// "Local storage / input", docs/MUSIC_LIBRARY.md §4–§5).
abstract final class TrackMetadata {
  /// Display strings are bounded in Unicode code points (same metric as
  /// SQLite `length()`), never split inside a surrogate pair.
  static const maxTextLength = 200;

  /// Fallback when neither a title nor a usable file name exists.
  static const untitled = 'Untitled track';

  /// MIME types accepted as MP3 candidates (lower case).
  static const mp3MimeTypes = {
    'audio/mpeg',
    'audio/mp3',
    'audio/mpeg3',
    'audio/x-mpeg',
    'audio/x-mp3',
    'audio/x-mpeg-3',
  };

  /// MIME values that say nothing about the format. With one of these, a
  /// `.mp3` file name is enough to be a candidate.
  static const genericMimeTypes = {
    '',
    'application/octet-stream',
    'audio/*',
    'audio/unknown',
  };

  // C0/C1 controls and bidi embedding/override/isolate characters (used for
  // filename spoofing). Whitespace runs collapse to one space.
  static final _unsafe = RegExp(
    '[\u0000-\u001F\u007F-\u009F\u200E\u200F\u202A-\u202E\u2066-\u2069]',
  );
  static final _spaces = RegExp(r'\s+');

  /// Trims, removes control/bidi characters, collapses whitespace and bounds
  /// the length. Returns `null` for absent/blank values and for the
  /// MediaStore placeholder `<unknown>`.
  static String? sanitize(String? raw) {
    if (raw == null) return null;
    final cleaned = raw
        .replaceAll(_unsafe, ' ')
        .replaceAll(_spaces, ' ')
        .trim();
    if (cleaned.isEmpty || cleaned == '<unknown>') return null;
    final runes = cleaned.runes;
    if (runes.length <= maxTextLength) return cleaned;
    return String.fromCharCodes(runes.take(maxTextLength)).trimRight();
  }

  /// MVP format rule: MP3 MIME, or a `.mp3` name with a generic/absent MIME.
  /// A candidate is not proof of decodability (Phase 6 decodes).
  static bool isMp3Candidate({String? mimeType, String? displayName}) {
    final mime = (mimeType ?? '').trim().toLowerCase();
    if (mp3MimeTypes.contains(mime)) return true;
    final mp3Name = (displayName ?? '').trim().toLowerCase().endsWith('.mp3');
    return mp3Name && genericMimeTypes.contains(mime);
  }

  /// Title, else the display name without its extension, else [untitled].
  static String titleFor({String? title, String? displayName}) {
    final t = sanitize(title);
    if (t != null) return t;
    final name = sanitize(displayName);
    if (name == null) return untitled;
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot).trim() : name;
    return base.isEmpty ? untitled : base;
  }

  /// Unknown, negative and zero durations become `null`: MediaStore reports
  /// 0 when it could not extract a duration, and a fabricated zero would
  /// read as a real length.
  static int? durationOrNull(int? ms) => ms == null || ms <= 0 ? null : ms;

  static int? nonNegativeOrNull(int? v) => v == null || v < 0 ? null : v;

  /// MediaStore `DATE_MODIFIED` is in seconds; the schema stores ms.
  static int? secondsToMs(int? seconds) =>
      seconds == null || seconds < 0 ? null : seconds * 1000;

  /// Canonical MediaStore identity: lower-case volume name + `:` + media ID.
  static String mediaStoreKey(String volume, int mediaId) =>
      '${volume.toLowerCase()}:$mediaId';

  /// Key prefix selecting every MediaStore row of one volume.
  static String mediaStoreVolumePrefix(String volume) =>
      '${volume.toLowerCase()}:';

  /// Volume names are provider-generated (`external_primary`, `1a2b-3c4d`,
  /// `external` before API 29). Anything else is rejected, so a key prefix
  /// can never match another volume.
  static final _volumeName = RegExp(r'^[a-z0-9_\-]{1,64}$');
  static bool isValidVolumeName(String volume) =>
      _volumeName.hasMatch(volume.toLowerCase());

  /// Allowed locator shape: content URIs only (no file paths).
  static bool isContentUri(String? locator) =>
      locator != null &&
      locator.length <= 2048 &&
      locator.toLowerCase().startsWith('content://');

  /// Conservative MediaStore ID-reuse check for an existing row whose key
  /// reappears. An updated title alone never counts (tag edits are common).
  ///
  /// Suspicious when both durations are known and differ by more than
  /// [durationToleranceMs]; when a duration is unknown, when both sizes are
  /// known and differ *and* the title also changed.
  static const durationToleranceMs = 2000;

  static bool looksLikeDifferentAudio(Track stored, TrackCandidate next) {
    final a = stored.durationMs;
    final b = next.durationMs;
    if (a != null && b != null) return (a - b).abs() > durationToleranceMs;
    final sa = stored.sizeBytes;
    final sb = next.sizeBytes;
    return sa != null && sb != null && sa != sb && stored.title != next.title;
  }
}
