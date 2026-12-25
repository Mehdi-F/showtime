import '../utils/date_utils.dart';
import 'rewatch_run.dart';

class LibraryItem {
  final String docId;
  final int tmdbId;
  final String type; // "tv" | "movie"
  final String status; // "watching" | "completed" | "plan_to_watch"
  final DateTime addedAt;
  final Map<String, bool> watchedEpisodes; // tv only, key = "s{season}e{episode}"
  final bool watched; // movie only
  final DateTime? watchedAt; // movie only
  final bool favorite;
  final DateTime? favoritedAt; // bumped whenever favorite is turned on, so "préférés" can sort by it
  final DateTime? lastActivityAt; // tv only, bumped on episode/season watch toggles
  final bool skipGapPrompt; // tv only, "never ask again" for the previous-episodes dialog
  final Map<String, int> episodeRewatchCounts; // tv only, key = "s{season}e{episode}"
  final Map<String, DateTime> episodeWatchedAt; // tv only, key = "s{season}e{episode}"
  final int movieRewatchCount; // movie only
  final bool notificationsEnabled; // tv only, reminder the evening before next episode airs
  final RewatchRun? rewatch; // tv only, the rewatch in progress, if any
  final int completedRewatches; // tv only, see fullRewatches() for the number to show

  LibraryItem({
    required this.docId,
    required this.tmdbId,
    required this.type,
    required this.status,
    required this.addedAt,
    required this.watchedEpisodes,
    required this.watched,
    required this.watchedAt,
    this.favorite = false,
    this.favoritedAt,
    this.lastActivityAt,
    this.skipGapPrompt = false,
    this.episodeRewatchCounts = const {},
    this.episodeWatchedAt = const {},
    this.movieRewatchCount = 0,
    this.notificationsEnabled = false,
    this.rewatch,
    this.completedRewatches = 0,
  });

  LibraryItem copyWith({bool? skipGapPrompt, bool? notificationsEnabled}) => LibraryItem(
        docId: docId,
        tmdbId: tmdbId,
        type: type,
        status: status,
        addedAt: addedAt,
        watchedEpisodes: watchedEpisodes,
        watched: watched,
        watchedAt: watchedAt,
        favorite: favorite,
        favoritedAt: favoritedAt,
        lastActivityAt: lastActivityAt,
        skipGapPrompt: skipGapPrompt ?? this.skipGapPrompt,
        episodeRewatchCounts: episodeRewatchCounts,
        episodeWatchedAt: episodeWatchedAt,
        movieRewatchCount: movieRewatchCount,
        notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
        rewatch: rewatch,
        completedRewatches: completedRewatches,
      );

  static String buildDocId({required int tmdbId, required String type}) => '${type}_$tmdbId';

  factory LibraryItem.fromMap(String docId, Map<String, dynamic> map) {
    try {
      return LibraryItem(
        docId: docId,
        tmdbId: map['tmdbId'] as int? ?? 0,
        type: map['type'] as String? ?? 'tv',
        status: map['status'] as String? ?? 'watching',
        addedAt: tryParseDateTime(map['addedAt']) ?? DateTime.now(),
        watchedEpisodes: Map<String, bool>.from(map['watchedEpisodes'] as Map? ?? {}),
        watched: map['watched'] as bool? ?? false,
        watchedAt: tryParseDateTime(map['watchedAt']),
        favorite: map['favorite'] as bool? ?? false,
        favoritedAt: tryParseDateTime(map['favoritedAt']),
        lastActivityAt: tryParseDateTime(map['lastActivityAt']),
        skipGapPrompt: map['skipGapPrompt'] as bool? ?? false,
        episodeRewatchCounts: (map['episodeRewatchCounts'] as Map? ?? {})
            .map((k, v) => MapEntry(k as String, (v as num).toInt())),
        episodeWatchedAt: (map['episodeWatchedAt'] as Map? ?? {}).map((k, v) {
          final parsed = tryParseDateTime(v);
          return MapEntry(k as String, parsed ?? DateTime.now());
        }),
        movieRewatchCount: (map['movieRewatchCount'] as num?)?.toInt() ?? 0,
        notificationsEnabled: map['notificationsEnabled'] as bool? ?? false,
        rewatch: RewatchRun.tryParse(map['rewatch']),
        completedRewatches: (map['completedRewatches'] as num?)?.toInt() ?? 0,
      );
    } catch (e) {
      throw FormatException('Invalid library item format for docId=$docId: $e');
    }
  }

  Map<String, dynamic> toMap() => {
        'tmdbId': tmdbId,
        'type': type,
        'status': status,
        'addedAt': addedAt.toIso8601String(),
        'watchedEpisodes': watchedEpisodes,
        'watched': watched,
        'watchedAt': watchedAt?.toIso8601String(),
        'favorite': favorite,
        'favoritedAt': favoritedAt?.toIso8601String(),
        'lastActivityAt': lastActivityAt?.toIso8601String(),
        'skipGapPrompt': skipGapPrompt,
        'episodeRewatchCounts': episodeRewatchCounts,
        'episodeWatchedAt': episodeWatchedAt.map((k, v) => MapEntry(k, v.toIso8601String())),
        'movieRewatchCount': movieRewatchCount,
        'notificationsEnabled': notificationsEnabled,
        if (rewatch != null) 'rewatch': rewatch!.toMap(),
        if (completedRewatches > 0) 'completedRewatches': completedRewatches,
      };
}
