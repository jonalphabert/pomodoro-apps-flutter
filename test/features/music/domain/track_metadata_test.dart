import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/features/music/domain/playlist.dart';
import 'package:focusflow/features/music/domain/track.dart';
import 'package:focusflow/features/music/domain/track_metadata.dart';

Track _stored({int? durationMs, int? sizeBytes, String title = 'Song'}) =>
    Track(
      id: 'a',
      sourceKind: SourceKind.mediastore,
      sourceKey: 'external_primary:1',
      locator: 'content://media/external_primary/audio/media/1',
      title: title,
      availability: TrackAvailability.available,
      lastSeenAtMs: 0,
      durationMs: durationMs,
      sizeBytes: sizeBytes,
    );

TrackCandidate _next({
  int? durationMs,
  int? sizeBytes,
  String title = 'Song',
}) => TrackCandidate(
  sourceKind: SourceKind.mediastore,
  sourceKey: 'external_primary:1',
  locator: 'content://media/external_primary/audio/media/1',
  title: title,
  durationMs: durationMs,
  sizeBytes: sizeBytes,
);

void main() {
  group('sanitize', () {
    test('null, blank and <unknown> become null', () {
      expect(TrackMetadata.sanitize(null), isNull);
      expect(TrackMetadata.sanitize('   '), isNull);
      expect(TrackMetadata.sanitize('<unknown>'), isNull);
    });

    test('removes control and bidi characters, collapses spaces', () {
      expect(
        TrackMetadata.sanitize(' a\u0000b\n\tc\u202Ed\u2066e '),
        'a b c d e',
      );
    });

    test('bounds length in code points without splitting surrogates', () {
      final emoji = '\u{1F3B5}' * 250; // each is a surrogate pair
      final out = TrackMetadata.sanitize(emoji)!;
      expect(out.runes.length, TrackMetadata.maxTextLength);
      expect(out.runes.every((r) => r == 0x1F3B5), isTrue);
    });

    test('keeps non-Latin text intact', () {
      expect(
        TrackMetadata.sanitize('Lagu Cinta 東京 Ünïcødé'),
        'Lagu Cinta 東京 Ünïcødé',
      );
    });
  });

  group('MP3 candidate rule', () {
    test('accepts MP3 MIME types regardless of name', () {
      for (final m in TrackMetadata.mp3MimeTypes) {
        expect(TrackMetadata.isMp3Candidate(mimeType: m.toUpperCase()), isTrue);
      }
    });

    test('accepts .mp3 suffix (any case) only with generic or absent MIME', () {
      expect(TrackMetadata.isMp3Candidate(displayName: 'a.MP3'), isTrue);
      expect(
        TrackMetadata.isMp3Candidate(
          mimeType: 'application/octet-stream',
          displayName: 'a.mp3',
        ),
        isTrue,
      );
      expect(
        TrackMetadata.isMp3Candidate(
          mimeType: 'audio/flac',
          displayName: 'a.mp3',
        ),
        isFalse,
      );
    });

    test('rejects other formats', () {
      expect(
        TrackMetadata.isMp3Candidate(
          mimeType: 'audio/ogg',
          displayName: 'a.ogg',
        ),
        isFalse,
      );
      expect(TrackMetadata.isMp3Candidate(displayName: 'mp3'), isFalse);
      expect(TrackMetadata.isMp3Candidate(), isFalse);
    });
  });

  group('title and numbers', () {
    test('falls back to display name without extension, then Untitled', () {
      expect(
        TrackMetadata.titleFor(title: ' Real ', displayName: 'x.mp3'),
        'Real',
      );
      expect(TrackMetadata.titleFor(displayName: 'My Song.mp3'), 'My Song');
      expect(TrackMetadata.titleFor(displayName: '.mp3'), '.mp3');
      expect(TrackMetadata.titleFor(), TrackMetadata.untitled);
    });

    test('unknown duration stays null, never a fabricated zero', () {
      expect(TrackMetadata.durationOrNull(null), isNull);
      expect(TrackMetadata.durationOrNull(0), isNull);
      expect(TrackMetadata.durationOrNull(-5), isNull);
      expect(TrackMetadata.durationOrNull(1234), 1234);
    });

    test('MediaStore seconds become milliseconds', () {
      expect(TrackMetadata.secondsToMs(1700000000), 1700000000000);
      expect(TrackMetadata.secondsToMs(null), isNull);
      expect(TrackMetadata.secondsToMs(-1), isNull);
    });
  });

  group('identity', () {
    test('MediaStore key is lower-case volume plus media ID', () {
      expect(
        TrackMetadata.mediaStoreKey('External_Primary', 42),
        'external_primary:42',
      );
      expect(TrackMetadata.mediaStoreVolumePrefix('1A2B-3C4D'), '1a2b-3c4d:');
    });

    test('volume names are restricted so prefixes cannot overlap', () {
      expect(TrackMetadata.isValidVolumeName('external_primary'), isTrue);
      expect(TrackMetadata.isValidVolumeName('1a2b-3c4d'), isTrue);
      expect(TrackMetadata.isValidVolumeName('a:b'), isFalse);
      expect(TrackMetadata.isValidVolumeName(''), isFalse);
      expect(TrackMetadata.isValidVolumeName('../x'), isFalse);
    });

    test('only content URIs are accepted as locators', () {
      expect(TrackMetadata.isContentUri('content://media/x/1'), isTrue);
      expect(TrackMetadata.isContentUri('file:///sdcard/a.mp3'), isFalse);
      expect(TrackMetadata.isContentUri('/storage/emulated/0/a.mp3'), isFalse);
      expect(TrackMetadata.isContentUri(null), isFalse);
    });
  });

  group('suspicious ID reuse (T15 identity)', () {
    test('title change alone is not a replacement', () {
      expect(
        TrackMetadata.looksLikeDifferentAudio(
          _stored(durationMs: 200000, sizeBytes: 10),
          _next(durationMs: 200500, sizeBytes: 11, title: 'Renamed'),
        ),
        isFalse,
      );
    });

    test('duration differing by more than 2 s is suspicious', () {
      expect(
        TrackMetadata.looksLikeDifferentAudio(
          _stored(durationMs: 200000),
          _next(durationMs: 120000),
        ),
        isTrue,
      );
    });

    test('unknown duration: size and title must both differ', () {
      expect(
        TrackMetadata.looksLikeDifferentAudio(
          _stored(sizeBytes: 10),
          _next(sizeBytes: 99),
        ),
        isFalse,
      );
      expect(
        TrackMetadata.looksLikeDifferentAudio(
          _stored(sizeBytes: 10),
          _next(sizeBytes: 99, title: 'Other'),
        ),
        isTrue,
      );
    });
  });

  group('playlist names (T16 names)', () {
    test('trim and length in code points (1–80)', () {
      expect(PlaylistName.validate(''), isNotNull);
      expect(PlaylistName.validate('    '), isNotNull);
      expect(PlaylistName.validate('a' * 80), isNull);
      expect(PlaylistName.validate('a' * 81), isNotNull);
      expect(PlaylistName.validate('\u{1F3B5}' * 80), isNull);
      expect(PlaylistName.validate('\u{1F3B5}' * 81), isNotNull);
      expect(PlaylistName.display('  Deep Work \n'), 'Deep Work');
    });

    test('key folds case and Unicode forms consistently', () {
      expect(PlaylistName.key('Deep Work'), PlaylistName.key(' deep WORK '));
      // Precomposed vs decomposed é.
      expect(PlaylistName.key('Café'), PlaylistName.key('Café'));
      // Full-width letters (NFKC) and sharp s.
      expect(PlaylistName.key('ＤＥＥＰ'), PlaylistName.key('deep'));
      expect(PlaylistName.key('Straße'), PlaylistName.key('STRASSE'));
      expect(
        PlaylistName.key('Deep Work'),
        isNot(PlaylistName.key('Deep Works')),
      );
    });
  });
}
