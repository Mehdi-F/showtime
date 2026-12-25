import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/tmdb_config.dart';
import '../config/constants.dart';
import '../models/tmdb_models.dart';
import '../exceptions/app_exception.dart';
import 'body_store.dart';

/// Thrown by a `localOnly` lookup when this device has nothing stored for
/// that title yet (or a pull-to-refresh asked to go back to TMDB).
class NotCachedException implements Exception {
  const NotCachedException();

  @override
  String toString() => 'NotCachedException';
}

class _Revalidation {
  final String key;
  final Uri uri;
  final String label;

  _Revalidation(this.key, this.uri, this.label);
}

/// TMDB client with a device cache for the per-title lookups (details,
/// seasons, credits, recommendations, providers, images).
///
/// Those lookups are answered from what's stored on the device whenever
/// something is stored, however old: the screen paints at once with it, and
/// entries past their freshness window are re-fetched quietly in the
/// background. When a background refresh brings back something different,
/// [revision] ticks so screens can re-read without a loading state. Waiting
/// on the network first (what this used to do once an entry was 6 hours
/// old) is what made every launch rebuild the library title by title.
///
/// Search and the discover/trending/popular feeds are not cached here: they
/// have their own refresh affordances and should always be fresh.
class TmdbService {
  final http.Client _client;
  final BodyStore _store;

  TmdbService({http.Client? client, BodyStore? store})
      : _client = client ?? http.Client(),
        _store = store ?? createBodyStore() {
    unawaited(_purgeLegacyPrefsCache());
  }

  // Without this, a request on a slow/flaky connection could hang
  // indefinitely instead of failing fast enough to fall back to cache.
  static const _requestTimeout = AppConstants.tmdbRequestTimeout;

  /// Ticks (debounced) after background refreshes changed data already
  /// handed out this session. Screens listen to re-read quietly.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  // Bodies already read this session, keyed like the device store.
  final Map<String, String> _bodies = {};
  // Network fetches in flight, so concurrent callers share one request.
  final Map<String, Future<String>> _inflight = {};

  // Set by pull-to-refresh: for a short while, lookups go to TMDB first.
  DateTime? _networkFirstUntil;
  bool get _networkFirst {
    final until = _networkFirstUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  final Set<String> _revalidated = {};
  final List<_Revalidation> _revalidationQueue = [];
  int _activeRevalidations = 0;
  // Background refreshes wait a moment so they don't compete with the
  // launch itself (first paint, posters, titles that are truly missing).
  final Future<void> _revalidationGate = Future<void>.delayed(const Duration(seconds: 3));
  Timer? _announceTimer;

  /// Response bodies used to be cached in SharedPreferences. That store is
  /// loaded in full into memory on every launch, so a large library's worth
  /// of cached TMDB JSON grew it to ~100MB and the app started OOM'ing at
  /// startup. This deletes those leftovers on installs that still have them.
  Future<void> _purgeLegacyPrefsCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stale = prefs.getKeys().where((k) => k.startsWith('tmdb_cache:')).toList();
      for (final key in stale) {
        await prefs.remove(key);
      }
    } catch (_) {
      // Worst case the legacy entries stay until app storage is cleared.
    }
  }

  static Duration _freshFor(String key) {
    if (key.startsWith('tv:')) return const Duration(hours: 12);
    if (key.startsWith('season:')) return const Duration(hours: 24);
    return const Duration(days: 7);
  }

  /// Pull-to-refresh: forgets what this session read and goes back to TMDB
  /// for the next minute, so a refresh can surface a new episode or season.
  /// The device copy stays until it is replaced, so a refresh on a bad
  /// connection never leaves the next launch with nothing.
  void clearCache() {
    _bodies.clear();
    _networkFirstUntil = DateTime.now().add(const Duration(minutes: 1));
  }

  /// Settings → "Vider le cache": deletes everything stored on the device.
  Future<void> wipeCache() async {
    _bodies.clear();
    _revalidated.clear();
    await _store.clear();
  }

  Future<StoredBody?> _readStored(String key) async {
    try {
      return await _store.read(key);
    } catch (_) {
      return null;
    }
  }

  void _keep(String key, String body) {
    _bodies[key] = body;
    unawaited(_store.write(key, body).catchError((Object _) {}));
  }

  /// Season responses carry full crew and guest-star lists for every
  /// episode, and image responses carry metadata for hundreds of files —
  /// none of which the app reads. Dropping them before storing keeps a large
  /// library's cache a fraction of the size.
  @visibleForTesting
  static String compactBody(String key, String body) {
    final isSeason = key.startsWith('season:');
    final isImages = key.startsWith('images:');
    if (!isSeason && !isImages) return body;
    try {
      final json = jsonDecode(body);
      if (json is! Map<String, dynamic>) return body;
      if (isSeason) {
        final episodes = json['episodes'];
        if (episodes is List) {
          for (final e in episodes) {
            if (e is Map) {
              e.remove('crew');
              e.remove('guest_stars');
            }
          }
        }
      } else {
        json.remove('logos');
        for (final k in const ['backdrops', 'posters']) {
          final list = json[k];
          if (list is List) {
            json[k] = [
              for (final i in list)
                if (i is Map && i['file_path'] != null) {'file_path': i['file_path']},
            ];
          }
        }
      }
      return jsonEncode(json);
    } catch (_) {
      return body;
    }
  }

  Future<String> _fetchNetwork(String key, Uri uri, String errorLabel) async {
    final response = await _client.get(uri).timeout(_requestTimeout);
    if (response.statusCode != 200) {
      throw TmdbException('$errorLabel failed', statusCode: response.statusCode);
    }
    return compactBody(key, response.body);
  }

  Future<String> _cachedBody(String key, Uri uri, String errorLabel, {bool localOnly = false}) async {
    final known = _bodies[key];
    if (known != null) return known;

    if (localOnly) {
      if (_networkFirst) throw const NotCachedException();
      final stored = await _readStored(key);
      if (stored == null) throw const NotCachedException();
      final body = _bodies[key] ??= stored.body;
      _revalidateIfStale(key, uri, errorLabel, stored);
      return body;
    }

    // Block body on purpose: an arrow returning the removed Future would make
    // whenComplete wait on itself.
    return _inflight[key] ??= _load(key, uri, errorLabel).whenComplete(() {
      _inflight.remove(key);
    });
  }

  Future<String> _load(String key, Uri uri, String errorLabel) async {
    final stored = await _readStored(key);
    if (stored != null && !_networkFirst) {
      _bodies[key] = stored.body;
      _revalidateIfStale(key, uri, errorLabel, stored);
      return stored.body;
    }
    try {
      final body = await _fetchNetwork(key, uri, errorLabel);
      _keep(key, body);
      return body;
    } catch (e) {
      // On a slow or flaky connection, a stored copy (even past its
      // freshness window) is far more useful than an outright failure.
      if (stored != null) {
        _bodies[key] = stored.body;
        return stored.body;
      }
      if (e is TmdbException) rethrow;
      throw TmdbException('$errorLabel failed: $e');
    }
  }

  void _revalidateIfStale(String key, Uri uri, String errorLabel, StoredBody stored) {
    if (DateTime.now().difference(stored.savedAt) < _freshFor(key)) return;
    if (!_revalidated.add(key)) return;
    _revalidationQueue.add(_Revalidation(key, uri, errorLabel));
    _pumpRevalidations();
  }

  void _pumpRevalidations() {
    while (_activeRevalidations < 3 && _revalidationQueue.isNotEmpty) {
      final job = _revalidationQueue.removeAt(0);
      _activeRevalidations++;
      unawaited(_revalidate(job).whenComplete(() {
        _activeRevalidations--;
        _pumpRevalidations();
      }));
    }
  }

  Future<void> _revalidate(_Revalidation job) async {
    await _revalidationGate;
    try {
      final body = await _fetchNetwork(job.key, job.uri, job.label);
      final before = _bodies[job.key];
      _keep(job.key, body);
      if (before != null && before != body) _announceChange();
    } catch (_) {
      // The stored copy stays; the next launch tries again.
    }
  }

  void _announceChange() {
    _announceTimer ??= Timer(const Duration(seconds: 1), () {
      _announceTimer = null;
      revision.value++;
    });
  }

  /// Parses a cached body; a body that no longer parses (corrupted, or an
  /// unexpected payload) is dropped so the next call fetches a fresh one
  /// instead of failing the same way forever.
  T _parse<T>(String key, String body, T Function(Map<String, dynamic> json) parse) {
    try {
      return parse(jsonDecode(body) as Map<String, dynamic>);
    } catch (e) {
      _bodies.remove(key);
      unawaited(_store.delete(key).catchError((Object _) {}));
      throw TmdbException('Unreadable TMDB data for $key: $e');
    }
  }

  Uri _uri(String path, [Map<String, String> extra = const {}]) =>
      Uri.parse('${TmdbConfig.baseUrl}/$path').replace(queryParameters: {'api_key': TmdbConfig.apiKey, ...extra});

  Future<List<TmdbSearchResult>> search(String query) async {
    final uri = _uri('search/multi', {'query': query});

    final response = await _client.get(uri).timeout(_requestTimeout);
    if (response.statusCode != 200) {
      throw TmdbException('Search failed', statusCode: response.statusCode);
    }

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final results = body['results'] as List<dynamic>;

    return results
        .where((r) => r['media_type'] == 'tv' || r['media_type'] == 'movie')
        .map((r) => TmdbSearchResult.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  /// With [localOnly], answers only from this device (throws
  /// [NotCachedException] otherwise) — used for the instant first paint.
  Future<TvDetails> getTvDetails(int id, {bool localOnly = false}) async {
    final key = 'tv:$id';
    final body = await _cachedBody(key, _uri('tv/$id'), 'TMDB tv details', localOnly: localOnly);
    return _parse(key, body, TvDetails.fromJson);
  }

  Future<SeasonDetails> getSeasonDetails(int tvId, int seasonNumber, {bool localOnly = false}) async {
    final key = 'season:$tvId:$seasonNumber';
    final body = await _cachedBody(
      key,
      _uri('tv/$tvId/season/$seasonNumber'),
      'TMDB season details',
      localOnly: localOnly,
    );
    return _parse(key, body, SeasonDetails.fromJson);
  }

  Future<MovieDetails> getMovieDetails(int id, {bool localOnly = false}) async {
    final key = 'movie:$id';
    final body = await _cachedBody(key, _uri('movie/$id'), 'TMDB movie details', localOnly: localOnly);
    return _parse(key, body, MovieDetails.fromJson);
  }

  Future<List<CastMember>> getTvCredits(int id) => _getCredits('tv', id);

  Future<List<CastMember>> getMovieCredits(int id) => _getCredits('movie', id);

  Future<List<CastMember>> _getCredits(String mediaType, int id) async {
    final key = 'credits:$mediaType:$id';
    final body = await _cachedBody(key, _uri('$mediaType/$id/credits'), 'TMDB $mediaType credits');
    return _parse(key, body, (decoded) {
      final cast = decoded['cast'] as List<dynamic>? ?? [];
      return cast
          .take(AppConstants.maxCastMembers)
          .map((c) => CastMember.fromJson(c as Map<String, dynamic>))
          .toList();
    });
  }

  Future<List<SimilarMedia>> getSimilarTv(int id) => _getSimilar('tv', id);

  Future<List<SimilarMedia>> getSimilarMovies(int id) => _getSimilar('movie', id);

  Future<List<SimilarMedia>> _getSimilar(String mediaType, int id) async {
    final key = 'similar:$mediaType:$id';
    final body = await _cachedBody(
      key,
      _uri('$mediaType/$id/recommendations'),
      'TMDB $mediaType recommendations',
    );
    return _parse(key, body, (decoded) {
      final results = decoded['results'] as List<dynamic>? ?? [];
      return results.map((r) => SimilarMedia.fromJson(r as Map<String, dynamic>, mediaType)).toList();
    });
  }

  Future<List<SimilarMedia>> discoverMedia({
    required String mediaType,
    required int page,
    required String sortBy,
  }) async {
    final uri = _uri('discover/$mediaType', {
      'sort_by': sortBy,
      'page': '$page',
      'include_adult': 'false',
      'include_video': 'false',
      'vote_count.gte': '10',
    });
    final response = await _client.get(uri).timeout(_requestTimeout);
    if (response.statusCode != 200) {
      throw TmdbException('Discover $mediaType failed', statusCode: response.statusCode);
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final results = body['results'] as List<dynamic>? ?? [];
    return results.map((r) => SimilarMedia.fromJson(r as Map<String, dynamic>, mediaType)).toList();
  }

  Future<List<SimilarMedia>> getTrending(String mediaType, {int page = 1}) =>
      _getListEndpoint('trending/$mediaType/week', mediaType, page: page);

  Future<List<SimilarMedia>> getPopular(String mediaType, {int page = 1}) =>
      _getListEndpoint('$mediaType/popular', mediaType, page: page);

  Future<List<SimilarMedia>> getTopRatedTv({int page = 1}) => _getListEndpoint('tv/top_rated', 'tv', page: page);

  Future<List<SimilarMedia>> _getListEndpoint(String path, String mediaType, {int page = 1}) async {
    final uri = _uri(path, {'page': '$page'});
    final response = await _client.get(uri).timeout(_requestTimeout);
    if (response.statusCode != 200) {
      throw TmdbException('$path failed', statusCode: response.statusCode);
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final results = body['results'] as List<dynamic>? ?? [];
    return results.map((r) => SimilarMedia.fromJson(r as Map<String, dynamic>, mediaType)).toList();
  }

  Future<List<WatchProvider>> getTvWatchProviders(int id) => _getWatchProviders('tv', id);

  Future<List<WatchProvider>> getMovieWatchProviders(int id) => _getWatchProviders('movie', id);

  Future<List<WatchProvider>> _getWatchProviders(String mediaType, int id) async {
    final key = 'watch:$mediaType:$id';
    final body = await _cachedBody(
      key,
      _uri('$mediaType/$id/watch/providers'),
      'TMDB $mediaType watch providers',
    );
    return _parse(key, body, (decoded) {
      final results = decoded['results'] as Map<String, dynamic>? ?? {};
      final country = (results['FR'] ?? results['US']) as Map<String, dynamic>?;
      if (country == null) return <WatchProvider>[];
      final flatrate = country['flatrate'] as List<dynamic>? ?? [];
      return flatrate.map((p) => WatchProvider.fromJson(p as Map<String, dynamic>)).toList();
    });
  }

  Future<TitleImages> getTvImages(int id) => _getImages('tv', id);

  Future<TitleImages> getMovieImages(int id) => _getImages('movie', id);

  Future<TitleImages> _getImages(String mediaType, int id) async {
    final key = 'images:$mediaType:$id';
    final body = await _cachedBody(
      key,
      _uri('$mediaType/$id/images', {'include_image_language': 'en,null'}),
      'TMDB $mediaType images',
    );
    return _parse(key, body, TitleImages.fromJson);
  }
}
