import '../models/library_item.dart';
import '../services/tmdb_service.dart';
import '../utils/concurrency.dart';

class YearRecap {
  final int year;
  final int episodesWatched;
  final int moviesWatched;
  final int showsCompleted;
  final int itemsAdded;
  final Duration totalWatchTime;
  final String? topShowTitle;
  final int topShowEpisodeCount;
  final String? topShowPosterPath;
  final List<int> monthlyEpisodes; // index 0 = January
  final List<String> showTitles; // in the order they were first watched
  final List<String> movieTitles; // same
  final List<String> rewatchedTitles;

  YearRecap({
    required this.year,
    required this.episodesWatched,
    required this.moviesWatched,
    required this.showsCompleted,
    required this.itemsAdded,
    required this.totalWatchTime,
    required this.topShowTitle,
    required this.topShowEpisodeCount,
    required this.topShowPosterPath,
    required this.monthlyEpisodes,
    required this.showTitles,
    required this.movieTitles,
    required this.rewatchedTitles,
  });

  bool get isEmpty => episodesWatched == 0 && moviesWatched == 0;
}

/// Whether [year] has anything to recap. Same rule as [YearRecap.isEmpty],
/// without going to TMDB for the runtimes.
bool hasActivityInYear(List<LibraryItem> items, int year) => items.any((i) => i.type == 'tv'
    ? i.episodeWatchedAt.values.any((d) => d.year == year)
    : i.watched && i.watchedAt?.year == year);

/// Builds a "wrapped"-style recap of the given year from local library data
/// — episode/movie runtimes are fetched from TMDB (once per title) to total
/// watch time. Rewatches count once towards time (no per-rewatch timestamp
/// is kept), but every rewatch within the year still counts as an episode
/// watched via `episodeWatchedAt`.
Future<YearRecap> computeYearRecap({
  required List<LibraryItem> items,
  required TmdbService tmdb,
  required int year,
}) async {
  final tvItems = items.where((i) => i.type == 'tv').toList();
  final movieItems = items.where((i) => i.type == 'movie').toList();
  final monthly = List<int>.filled(12, 0);

  var episodesWatched = 0;
  var showsCompleted = 0;
  final episodeCountByShow = <LibraryItem, int>{};
  final firstSeen = <LibraryItem, DateTime>{};
  final rewatchedItems = <LibraryItem>{};

  for (final item in tvItems) {
    var countThisYear = 0;
    for (final entry in item.episodeWatchedAt.entries) {
      if (entry.value.year != year) continue;
      countThisYear++;
      monthly[entry.value.month - 1]++;
      final first = firstSeen[item];
      if (first == null || entry.value.isBefore(first)) firstSeen[item] = entry.value;
      // Rewatching an episode moves its date, so this one was this year.
      if ((item.episodeRewatchCounts[entry.key] ?? 0) > 0) rewatchedItems.add(item);
    }
    if (countThisYear > 0) episodeCountByShow[item] = countThisYear;
    episodesWatched += countThisYear;
  }

  var moviesWatched = 0;
  final moviesThisYear = <LibraryItem>[];
  for (final item in movieItems) {
    if (item.watched && item.watchedAt?.year == year) {
      moviesWatched++;
      moviesThisYear.add(item);
      firstSeen[item] = item.watchedAt!;
      if (item.movieRewatchCount > 0) rewatchedItems.add(item);
    }
  }

  final itemsAdded = items.where((i) => i.addedAt.year == year).length;

  LibraryItem? topShow;
  var topShowCount = 0;
  for (final entry in episodeCountByShow.entries) {
    if (entry.value > topShowCount) {
      topShow = entry.key;
      topShowCount = entry.value;
    }
  }

  var totalMinutes = 0;
  String? topShowTitle;
  String? topShowPosterPath;
  final titles = <LibraryItem, String>{};
  await forEachBounded(episodeCountByShow.keys.toList(), 6, (item) async {
    try {
      final details = await tmdb.getTvDetails(item.tmdbId);
      totalMinutes += details.episodeRunTime * episodeCountByShow[item]!;
      titles[item] = details.name;
      // Up to date, with at least one episode this year. (The stored status
      // can't tell: nothing ever sets it to "completed".)
      final total = details.seasons.fold<int>(0, (sum, s) => sum + s.episodeCount);
      if (total > 0 && item.watchedEpisodes.values.where((w) => w).length >= total) showsCompleted++;
      if (item == topShow) {
        topShowTitle = details.name;
        topShowPosterPath = details.posterPath;
      }
    } catch (_) {}
  });
  await forEachBounded(moviesThisYear, 6, (item) async {
    try {
      final details = await tmdb.getMovieDetails(item.tmdbId);
      titles[item] = details.title;
      totalMinutes += details.runtime;
    } catch (_) {}
  });

  // Titles TMDB couldn't give (offline, never cached) are left out.
  List<String> named(Iterable<LibraryItem> items) {
    final known = items.where(titles.containsKey).toList()
      ..sort((a, b) => firstSeen[a]!.compareTo(firstSeen[b]!));
    return [for (final i in known) titles[i]!];
  }

  return YearRecap(
    year: year,
    episodesWatched: episodesWatched,
    moviesWatched: moviesWatched,
    showsCompleted: showsCompleted,
    itemsAdded: itemsAdded,
    totalWatchTime: Duration(minutes: totalMinutes),
    topShowTitle: topShowTitle,
    topShowEpisodeCount: topShowCount,
    topShowPosterPath: topShowPosterPath,
    monthlyEpisodes: monthly,
    showTitles: named(episodeCountByShow.keys),
    movieTitles: named(moviesThisYear),
    rewatchedTitles: named(rewatchedItems),
  );
}
