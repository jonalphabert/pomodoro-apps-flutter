import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../domain/track.dart';
import '../domain/track_repository.dart';
import 'library_controller.dart';

class SongListState {
  const SongListState({
    this.query = '',
    this.items = const [],
    this.total = 0,
    this.libraryTotal = 0,
    this.unavailable = 0,
    this.loaded = false,
    this.loading = false,
    this.failed = false,
  });

  final String query;
  final List<Track> items;

  /// Matches for [query].
  final int total;

  /// All catalogued tracks (drives the first-use explanation).
  final int libraryTotal;
  final int unavailable;
  final bool loaded;
  final bool loading;
  final bool failed;

  bool get hasMore => items.length < total;

  SongListState copyWith({
    String? query,
    List<Track>? items,
    int? total,
    int? libraryTotal,
    int? unavailable,
    bool? loaded,
    bool? loading,
    bool? failed,
  }) => SongListState(
    query: query ?? this.query,
    items: items ?? this.items,
    total: total ?? this.total,
    libraryTotal: libraryTotal ?? this.libraryTotal,
    unavailable: unavailable ?? this.unavailable,
    loaded: loaded ?? this.loaded,
    loading: loading ?? this.loading,
    failed: failed ?? this.failed,
  );
}

/// Searchable, paged song list. Search is debounced ([debounce]); every
/// load carries a token so a slower, older query can never overwrite a
/// newer result. Pages are reset whenever the query or catalog changes.
class SongListController extends Notifier<SongListState> {
  static const debounce = Duration(milliseconds: 200);

  Timer? _timer;
  int _token = 0;
  bool _loadingMore = false;

  TrackRepository get _repo => ref.read(trackRepositoryProvider);

  @override
  SongListState build() {
    ref.listen(musicRevisionProvider, (_, _) => unawaited(reload()));
    ref.onDispose(() => _timer?.cancel());
    scheduleMicrotask(() {
      if (ref.mounted) unawaited(reload());
    });
    return const SongListState(loading: true);
  }

  void setQuery(String query) {
    if (query == state.query) return;
    state = state.copyWith(query: query);
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(reload()));
  }

  void clearQuery() {
    _timer?.cancel();
    state = state.copyWith(query: '');
    unawaited(reload());
  }

  Future<void> reload() async {
    final token = ++_token;
    final query = state.query;
    state = state.copyWith(loading: true, failed: false);
    try {
      final items = await _repo.page(query: query);
      final total = query.trim().isEmpty
          ? null
          : await _repo.count(query: query);
      final stats = await _repo.stats();
      if (!ref.mounted || token != _token) return; // stale result
      state = state.copyWith(
        items: items,
        total: total ?? stats.total,
        libraryTotal: stats.total,
        unavailable: stats.unavailable,
        loaded: true,
        loading: false,
      );
    } catch (e) {
      ref.read(appLoggerProvider).warning('music', 'song list load failed', e);
      if (ref.mounted && token == _token) {
        state = state.copyWith(loading: false, failed: true, loaded: true);
      }
    }
  }

  /// Next page (offset paging, deterministic order). Ignored while a load
  /// is running or when everything is shown.
  Future<void> loadMore() async {
    if (_loadingMore || state.loading || !state.hasMore) return;
    _loadingMore = true;
    final token = _token;
    try {
      final more = await _repo.page(
        query: state.query,
        offset: state.items.length,
      );
      if (!ref.mounted || token != _token) return;
      state = state.copyWith(items: [...state.items, ...more]);
    } catch (e) {
      ref.read(appLoggerProvider).warning('music', 'page load failed', e);
    } finally {
      _loadingMore = false;
    }
  }
}

final songListControllerProvider =
    NotifierProvider<SongListController, SongListState>(SongListController.new);

/// Separate, screen-scoped query for the "Add songs" picker so it never
/// disturbs the library's search.
final trackPickerProvider =
    NotifierProvider.autoDispose<SongListController, SongListState>(
      SongListController.new,
    );
