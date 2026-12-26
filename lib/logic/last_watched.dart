import '../models/library_item.dart';

/// When something in [item] was last actually watched, or null if never.
///
/// Not `lastActivityAt`: that one also moves when an episode is unticked or a
/// rewatch is started, and `addedAt` has nothing to do with watching.
DateTime? lastWatchedAt(LibraryItem item) {
  if (item.type == 'movie') return item.watched ? item.watchedAt : null;
  DateTime? latest;
  for (final date in item.episodeWatchedAt.values) {
    if (latest == null || date.isAfter(latest)) latest = date;
  }
  if (latest != null) return latest;
  // Ticked before watch dates were recorded: the activity date is all there is.
  return item.watchedEpisodes.values.any((w) => w) ? item.lastActivityAt : null;
}

/// The title watched most recently. Titles only added to the library never
/// count; ones watched on an unknown date (TV Time import) come last.
LibraryItem? lastWatchedItem(Iterable<LibraryItem> items) {
  LibraryItem? best;
  DateTime? bestDate;
  LibraryItem? undated;
  for (final item in items) {
    final date = lastWatchedAt(item);
    if (date != null) {
      if (bestDate == null || date.isAfter(bestDate)) {
        best = item;
        bestDate = date;
      }
    } else if (item.watched || item.watchedEpisodes.values.any((w) => w)) {
      if (undated == null || item.addedAt.isAfter(undated.addedAt)) undated = item;
    }
  }
  return best ?? undated;
}
