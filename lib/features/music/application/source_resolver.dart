import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../domain/media_library_port.dart';
import '../domain/track.dart';
import '../domain/track_repository.dart';

/// An authorised, currently existing source. Valid only for immediate use:
/// a consumer (Phase 6 player) must resolve again before each playback.
class ResolvedSource {
  const ResolvedSource({required this.trackId, required this.uri});
  final String trackId;
  final String uri;

  @override
  String toString() => 'ResolvedSource(<uri>)';
}

/// `resolve` operation of the media contract (Architecture.md §5): checks
/// grant/permission and existence *now* and returns the content URI or a
/// typed [MediaFailure]. Definitive answers are persisted (missing, lost
/// SAF grant); transient ones (media permission currently off, provider
/// offline) are not. It never opens or decodes the file — playability is
/// Phase 6.
class SourceResolver {
  SourceResolver(this._tracks, this._port);

  final TrackRepository _tracks;
  final MediaLibraryPort _port;

  Future<ResolvedSource> resolve(String trackId) async {
    final track = await _tracks.byId(trackId);
    if (track == null) throw const MediaFailure(MediaFailureKind.missing);
    if (track.availability == TrackAvailability.corrupt) {
      throw const MediaFailure(MediaFailureKind.corrupt);
    }
    final results = await _port.check([
      SourceRef(kind: track.sourceKind.sql, locator: track.locator),
    ]);
    final result = results.isEmpty ? SourceCheck.unavailable : results.first;
    switch (result) {
      case SourceCheck.available:
        if (track.availability != TrackAvailability.available) {
          await _tracks.setAvailability({
            track.id: TrackAvailability.available,
          });
        }
        return ResolvedSource(trackId: track.id, uri: track.locator);
      case SourceCheck.missing:
        await _tracks.setAvailability({track.id: TrackAvailability.missing});
        throw const MediaFailure(MediaFailureKind.missing);
      case SourceCheck.corrupt:
        await _tracks.setAvailability({track.id: TrackAvailability.corrupt});
        throw const MediaFailure(MediaFailureKind.corrupt);
      case SourceCheck.denied:
        if (track.sourceKind == SourceKind.saf) {
          // The persisted grant is gone: durable state, re-import needed.
          await _tracks.setAvailability({track.id: TrackAvailability.denied});
          throw const MediaFailure(MediaFailureKind.revoked);
        }
        throw const MediaFailure(MediaFailureKind.denied);
      case SourceCheck.unavailable:
        throw const MediaFailure(MediaFailureKind.unavailable);
    }
  }
}

final sourceResolverProvider = Provider<SourceResolver>(
  (ref) => SourceResolver(
    ref.watch(trackRepositoryProvider),
    ref.watch(mediaLibraryProvider),
  ),
);
