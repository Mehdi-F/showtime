import 'package:flutter_test/flutter_test.dart';
import 'package:showtime/logic/last_watched.dart';
import 'package:showtime/models/library_item.dart';

LibraryItem _show(int id, {required DateTime added, DateTime? activity, Map<String, DateTime?> seen = const {}}) => LibraryItem(
      docId: 'tv_$id',
      tmdbId: id,
      type: 'tv',
      status: 'watching',
      addedAt: added,
      watchedEpisodes: {for (final k in seen.keys) k: true},
      episodeWatchedAt: {
        for (final e in seen.entries)
          if (e.value != null) e.key: e.value!,
      },
      lastActivityAt: activity,
      watched: false,
      watchedAt: null,
    );

LibraryItem _movie(int id, {required DateTime added, DateTime? watchedAt}) => LibraryItem(
      docId: 'movie_$id',
      tmdbId: id,
      type: 'movie',
      status: 'watching',
      addedAt: added,
      watchedEpisodes: const {},
      watched: watchedAt != null,
      watchedAt: watchedAt,
    );

void main() {
  final monday = DateTime(2026, 12, 21, 21), friday = DateTime(2026, 12, 25, 21), today = DateTime(2026, 12, 26, 12);

  test('adding a title does not count as watching it', () {
    final seen = _show(1, added: DateTime(2026), activity: monday, seen: {'s1e1': monday});
    expect(lastWatchedItem([seen, _show(2, added: today), _movie(3, added: today)]), seen);
  });

  test('the latest of episodes and films wins', () {
    final show = _show(1, added: DateTime(2026), activity: monday, seen: {'s1e1': monday});
    final film = _movie(3, added: DateTime(2025), watchedAt: friday);
    expect(lastWatchedItem([film, show]), film);
    expect(lastWatchedItem([show, film]), film);
  });

  test('unticking an episode or starting a rewatch does not count', () {
    final film = _movie(3, added: DateTime(2025), watchedAt: friday);
    final touched = _show(1, added: DateTime(2026), activity: today, seen: {'s1e1': monday});
    final emptied = _show(2, added: DateTime(2026), activity: today);
    expect(lastWatchedItem([touched, emptied, film]), film);
  });

  test('episodes ticked before dates were kept fall back to the activity date', () {
    final old = _show(1, added: DateTime(2024), activity: friday, seen: {'s1e1': null});
    expect(lastWatchedAt(old), friday);
  });

  test('imported shows only count when nothing has a date', () {
    final imported = _show(1, added: today, seen: {'s1e1': null});
    final film = _movie(3, added: DateTime(2025), watchedAt: monday);
    expect(lastWatchedItem([imported, film]), film);
    expect(lastWatchedItem([imported, _movie(4, added: today)]), imported);
    expect(lastWatchedItem([_movie(4, added: today)]), isNull);
  });
}
