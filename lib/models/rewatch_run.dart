/// A tracked rewatch of a series: its own little to-do list, separate from
/// the first viewing. [LibraryItem.watchedEpisodes] is never touched by it,
/// so stopping a rewatch, or a new episode airing in the middle of one,
/// leaves the normal progress exactly where it was.
class RewatchRun {
  final DateTime startedAt;

  /// The season it started from (1 = from the beginning).
  final int startSeason;

  /// Covers the whole series, i.e. finishing it means "watched once more".
  /// A rewatch started from a later season doesn't.
  final bool full;

  /// Episodes ("s{season}e{episode}") still to rewatch.
  final Set<String> left;

  /// Episodes already rewatched, each with the watched date it had before
  /// ('' if none), so that unticking one can put that date back.
  final Map<String, String> done;

  const RewatchRun({
    required this.startedAt,
    required this.startSeason,
    required this.full,
    required this.left,
    this.done = const {},
  });

  bool covers(String key) => left.contains(key) || done.containsKey(key);

  bool isDone(String key) => done.containsKey(key);

  /// Moves [keys] to the rewatched side. [watchedAt] is where their current
  /// watched dates are read from. Keys outside this rewatch are ignored.
  RewatchRun tick(Iterable<String> keys, Map<String, DateTime> watchedAt) {
    final moved = keys.where(left.contains).toSet();
    return _copy(
      left: left.difference(moved),
      done: {
        ...done,
        for (final k in moved) k: watchedAt[k]?.toIso8601String() ?? '',
      },
    );
  }

  /// Puts [keys] back among the episodes to rewatch.
  RewatchRun untick(Iterable<String> keys) {
    final moved = keys.where(done.containsKey).toSet();
    return _copy(
      left: {...left, ...moved},
      done: {
        for (final e in done.entries)
          if (!moved.contains(e.key)) e.key: e.value,
      },
    );
  }

  RewatchRun _copy({required Set<String> left, required Map<String, String> done}) => RewatchRun(
        startedAt: startedAt,
        startSeason: startSeason,
        full: full,
        left: left,
        done: done,
      );

  Map<String, dynamic> toMap() => {
        'startedAt': startedAt.toIso8601String(),
        'startSeason': startSeason,
        'full': full,
        'left': left.toList(),
        'done': done,
      };

  /// Null for anything unreadable: a damaged rewatch must not take the show
  /// (or the whole library) down with it.
  static RewatchRun? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final startedAt = DateTime.tryParse('${raw['startedAt']}');
    final left = raw['left'];
    final done = raw['done'];
    if (startedAt == null || left is! List) return null;
    return RewatchRun(
      startedAt: startedAt,
      startSeason: (raw['startSeason'] as num?)?.toInt() ?? 1,
      full: raw['full'] == true,
      left: left.whereType<String>().toSet(),
      done: {
        if (done is Map)
          for (final e in done.entries) '${e.key}': e.value is String ? e.value as String : '',
      },
    );
  }
}
