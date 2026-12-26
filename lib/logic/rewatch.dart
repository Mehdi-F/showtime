import '../models/library_item.dart';
import '../models/rewatch_run.dart';
import '../models/tmdb_models.dart';

/// Prepares a rewatch from [startSeason] on. It covers the episodes already
/// watched (you can only rewatch what you've seen), specials excluded.
/// Null when there is nothing to rewatch there.
RewatchRun? buildRewatch({
  required List<EpisodeRef> episodesInOrder,
  required Map<String, bool> watchedEpisodes,
  required int startSeason,
  required DateTime now,
}) {
  final main = episodesInOrder.where((e) => e.seasonNumber >= 1).toList();
  final left = {
    for (final e in main)
      if (e.seasonNumber >= startSeason && watchedEpisodes[e.key] == true) e.key,
  };
  if (left.isEmpty) return null;
  final fromTheStart = main.every((e) => e.seasonNumber >= startSeason);
  final caughtUp = main.every(
    (e) => watchedEpisodes[e.key] == true || (e.airDate != null && e.airDate!.isAfter(now)),
  );
  return RewatchRun(
    startedAt: now,
    startSeason: startSeason,
    full: fromTheStart && caughtUp,
    left: left,
  );
}

/// Picks up a rewatch that was only recorded with "+1 Revue" until now, so
/// those episodes don't have to be ticked a second time.
///
/// An episode belongs to it when it has been rewatched more often than the
/// series as a whole. It starts at the season of [from] (by default, the
/// last episode rewatched), or earlier when the seasons just before are
/// entirely rewatched too: one favourite episode seen again years ago in
/// season 1 must not send someone who is in season 5 back to the beginning.
///
/// Null when there is nothing to pick up, or nothing left after it.
RewatchRun? resumeRewatch({
  required List<EpisodeRef> episodesInOrder,
  required Map<String, bool> watchedEpisodes,
  required Map<String, int> counts,
  required Map<String, DateTime> watchedAt,
  required int completedRewatches,
  required DateTime now,
  String? from,
}) {
  final base = countFullRewatches(
    completed: completedRewatches,
    watchedEpisodes: watchedEpisodes,
    counts: counts,
  );
  final watched = [
    for (final e in episodesInOrder)
      if (e.seasonNumber >= 1 && watchedEpisodes[e.key] == true) e,
  ];
  bool again(EpisodeRef e) => (counts[e.key] ?? 0) > base;

  EpisodeRef? anchor;
  for (final e in watched.where(again)) {
    if (from != null) {
      if (e.key == from) anchor = e;
      continue;
    }
    final best = anchor == null ? null : watchedAt[anchor.key];
    final date = watchedAt[e.key];
    if (anchor == null || best == null || (date != null && !date.isBefore(best))) anchor = e;
  }
  if (anchor == null) return null;

  var startSeason = anchor.seasonNumber;
  final earlier = {for (final e in watched) e.seasonNumber}.where((n) => n < startSeason).toList()
    ..sort((a, b) => b.compareTo(a));
  for (final n in earlier) {
    if (!watched.where((e) => e.seasonNumber == n).every(again)) break;
    startSeason = n;
  }

  final run = buildRewatch(
    episodesInOrder: episodesInOrder,
    watchedEpisodes: watchedEpisodes,
    startSeason: startSeason,
    now: now,
  )?.tick([for (final e in watched.where(again)) e.key], watchedAt);
  return run == null || run.left.isEmpty ? null : run;
}

/// What is left to rewatch, in viewing order. Episodes that no longer exist
/// on TMDB, or that were marked as not watched since, are skipped, so they
/// can't keep a rewatch open forever.
List<EpisodeRef> remainingRewatch({
  required RewatchRun run,
  required List<EpisodeRef> episodesInOrder,
  required Map<String, bool> watchedEpisodes,
}) =>
    [
      for (final e in episodesInOrder)
        if (run.left.contains(e.key) && watchedEpisodes[e.key] == true) e,
    ];

/// How many times the whole series has been rewatched. Counts finished
/// rewatches, and also the ones recorded with "+1 Revue" alone, before
/// rewatches were tracked.
int fullRewatches(LibraryItem item) => countFullRewatches(
      completed: item.completedRewatches,
      watchedEpisodes: item.watchedEpisodes,
      counts: item.episodeRewatchCounts,
    );

/// [fullRewatches] for a screen that keeps its own, more recent copy.
int countFullRewatches({
  required int completed,
  required Map<String, bool> watchedEpisodes,
  required Map<String, int> counts,
}) {
  int? least;
  for (final e in watchedEpisodes.entries) {
    if (!e.value || e.key.startsWith('s0e')) continue;
    final count = counts[e.key] ?? 0;
    if (least == null || count < least) least = count;
    if (least == 0) break;
  }
  final fromCounts = least ?? 0;
  return fromCounts > completed ? fromCounts : completed;
}

/// Whether the next episode never seen should still show up while [run] is
/// going on: yes if it came out since, no if it was already waiting. Someone
/// who goes back to the beginning of a show they left halfway doesn't want
/// both spots suggested at once; the old one returns when the rewatch
/// catches up with it.
bool showsNewEpisodeDuring(RewatchRun run, EpisodeRef next) {
  final aired = next.airDate;
  if (aired == null) return false;
  final started = DateTime(run.startedAt.year, run.startedAt.month, run.startedAt.day);
  return !aired.isBefore(started);
}

/// Everything one tick (or untick) changes, ready to be shown and saved.
class RewatchChange {
  /// The rewatch afterwards; null once it's finished.
  final RewatchRun? run;

  /// New rewatch counts of the episodes concerned.
  final Map<String, int> counts;

  /// New watched dates of the episodes concerned; null clears the date.
  final Map<String, DateTime?> watchedAt;

  /// New number of complete rewatches, when this change finishes one.
  final int? completedRewatches;

  const RewatchChange({
    required this.run,
    required this.counts,
    required this.watchedAt,
    this.completedRewatches,
  });

  bool get finished => run == null;
}

/// Marks [keys] as rewatched. Counts are computed rather than incremented on
/// the server, so an accidental double tap can't count twice.
RewatchChange tickRewatch({
  required RewatchRun run,
  required Iterable<String> keys,
  required List<EpisodeRef> episodesInOrder,
  required Map<String, bool> watchedEpisodes,
  required Map<String, int> counts,
  required Map<String, DateTime> watchedAt,
  required int completedRewatches,
  required DateTime now,
}) {
  final concerned = keys.where(run.left.contains).toList();
  final after = run.tick(concerned, watchedAt);
  final finished = remainingRewatch(
    run: after,
    episodesInOrder: episodesInOrder,
    watchedEpisodes: watchedEpisodes,
  ).isEmpty;
  return RewatchChange(
    run: finished ? null : after,
    counts: {for (final k in concerned) k: (counts[k] ?? 0) + 1},
    watchedAt: {for (final k in concerned) k: now},
    completedRewatches: finished && run.full
        ? countFullRewatches(
              completed: completedRewatches,
              watchedEpisodes: watchedEpisodes,
              counts: counts,
            ) +
            1
        : null,
  );
}

/// Undoes [tickRewatch] for [keys], watched dates included.
RewatchChange untickRewatch({
  required RewatchRun run,
  required Iterable<String> keys,
  required Map<String, int> counts,
}) {
  final concerned = keys.where(run.isDone).toList();
  return RewatchChange(
    run: run.untick(concerned),
    counts: {
      for (final k in concerned) k: (counts[k] ?? 0) > 0 ? counts[k]! - 1 : 0,
    },
    watchedAt: {for (final k in concerned) k: DateTime.tryParse(run.done[k]!)},
  );
}
