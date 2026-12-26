import 'package:flutter_test/flutter_test.dart';
import 'package:showtime/logic/rewatch.dart';
import 'package:showtime/models/library_item.dart';
import 'package:showtime/models/rewatch_run.dart';
import 'package:showtime/models/tmdb_models.dart';

final _now = DateTime(2026, 12, 26, 20);

EpisodeRef _ep(int season, int episode, {DateTime? airDate}) => EpisodeRef(
      seasonNumber: season,
      episodeNumber: episode,
      name: 'S$season E$episode',
      airDate: airDate ?? DateTime(2020, season, episode),
      overview: '',
      stillPath: null,
    );

final _episodes = [_ep(1, 1), _ep(1, 2), _ep(1, 3), _ep(2, 1), _ep(2, 2)];
final _allWatched = {for (final e in _episodes) e.key: true};

LibraryItem _item({
  Map<String, bool>? watched,
  Map<String, int> counts = const {},
  int completed = 0,
  RewatchRun? run,
}) =>
    LibraryItem(
      docId: 'tv_1',
      tmdbId: 1,
      type: 'tv',
      status: 'watching',
      addedAt: DateTime(2025),
      watchedEpisodes: watched ?? _allWatched,
      watched: false,
      watchedAt: null,
      episodeRewatchCounts: counts,
      completedRewatches: completed,
      rewatch: run,
    );

RewatchRun _start({int season = 1, Map<String, bool>? watched, List<EpisodeRef>? episodes}) => buildRewatch(
      episodesInOrder: episodes ?? _episodes,
      watchedEpisodes: watched ?? _allWatched,
      startSeason: season,
      now: _now,
    )!;

RewatchChange _tick(
  RewatchRun run,
  List<String> keys, {
  Map<String, int> counts = const {},
  Map<String, DateTime> watchedAt = const {},
  Map<String, bool>? watched,
  List<EpisodeRef>? episodes,
  int completed = 0,
}) =>
    tickRewatch(
      run: run,
      keys: keys,
      episodesInOrder: episodes ?? _episodes,
      watchedEpisodes: watched ?? _allWatched,
      counts: counts,
      watchedAt: watchedAt,
      completedRewatches: completed,
      now: _now,
    );

void main() {
  test('from the beginning of a finished series: every episode, counted as full', () {
    final run = _start();
    expect(run.left, _allWatched.keys.toSet());
    expect(run.full, isTrue);
    expect(
      remainingRewatch(run: run, episodesInOrder: _episodes, watchedEpisodes: _allWatched).first.key,
      's1e1',
    );
  });

  test('from a later season: only from there on, and not a full rewatch', () {
    final run = _start(season: 2);
    expect(run.left, {'s2e1', 's2e2'});
    expect(run.full, isFalse);
  });

  test('a series left halfway: covers what was seen, not a full rewatch', () {
    final watched = {'s1e1': true, 's1e2': true};
    final run = _start(watched: watched);
    expect(run.left, {'s1e1', 's1e2'});
    expect(run.full, isFalse);
  });

  test('an episode that has not aired yet does not prevent a full rewatch', () {
    final episodes = [..._episodes, _ep(2, 3, airDate: DateTime(2027, 1, 5))];
    expect(_start(episodes: episodes).full, isTrue);
  });

  test('nothing to rewatch: no rewatch', () {
    expect(
      buildRewatch(episodesInOrder: _episodes, watchedEpisodes: const {}, startSeason: 1, now: _now),
      isNull,
    );
  });

  test('ticking moves on to the next episode and counts one rewatch', () {
    final change = _tick(_start(), ['s1e1'], counts: {'s1e1': 1});
    expect(change.finished, isFalse);
    expect(change.counts, {'s1e1': 2});
    expect(change.watchedAt, {'s1e1': _now});
    expect(
      remainingRewatch(run: change.run!, episodesInOrder: _episodes, watchedEpisodes: _allWatched).first.key,
      's1e2',
    );
  });

  test('ticking the same episode twice counts once', () {
    final first = _tick(_start(), ['s1e1']);
    final second = _tick(first.run!, ['s1e1'], counts: first.counts);
    expect(second.counts, isEmpty);
    expect(second.run!.done.length, 1);
  });

  test('unticking puts the episode, its count and its first date back', () {
    final firstSeen = DateTime(2024, 3, 2);
    final ticked = _tick(_start(), ['s1e1', 's1e2'], watchedAt: {'s1e1': firstSeen});
    final undone = untickRewatch(run: ticked.run!, keys: ['s1e1', 's1e2'], counts: ticked.counts);
    expect(undone.run!.left, _allWatched.keys.toSet());
    expect(undone.counts, {'s1e1': 0, 's1e2': 0});
    expect(undone.watchedAt, {'s1e1': firstSeen, 's1e2': null});
  });

  test('ticking the last episodes finishes it: watched once more', () {
    final change = _tick(_start(), _allWatched.keys.toList());
    expect(change.finished, isTrue);
    expect(change.completedRewatches, 1);
  });

  test('a second complete rewatch counts two', () {
    final counts = {for (final k in _allWatched.keys) k: 1};
    final change = _tick(_start(), _allWatched.keys.toList(), counts: counts, completed: 1);
    expect(change.completedRewatches, 2);
  });

  test('finishing a rewatch started from season 2 does not count as the whole series', () {
    final change = _tick(_start(season: 2), ['s2e1', 's2e2']);
    expect(change.finished, isTrue);
    expect(change.completedRewatches, isNull);
  });

  test('an episode TMDB no longer has cannot keep a rewatch open', () {
    final run = RewatchRun(startedAt: _now, startSeason: 1, full: true, left: {'s1e1', 's9e9'});
    expect(_tick(run, ['s1e1']).finished, isTrue);
  });

  test('"+1 Revue" on the whole series, before tracking existed, still counts', () {
    expect(fullRewatches(_item(counts: {for (final k in _allWatched.keys) k: 1})), 1);
    expect(fullRewatches(_item(counts: {'s1e1': 3})), 0);
    expect(fullRewatches(_item(completed: 2)), 2);
  });

  test('a rewatch in progress is not counted as a complete one', () {
    final change = _tick(_start(), ['s1e1', 's1e2']);
    expect(fullRewatches(_item(counts: change.counts, run: change.run)), 0);
  });

  test('a new release shows during a rewatch, an episode left waiting does not', () {
    final run = _start();
    expect(showsNewEpisodeDuring(run, _ep(3, 1, airDate: DateTime(2027, 1, 2))), isTrue);
    expect(showsNewEpisodeDuring(run, _ep(3, 1, airDate: DateTime(2026, 12, 26))), isTrue);
    expect(showsNewEpisodeDuring(run, _ep(2, 2)), isFalse);
  });

  group('picking up a rewatch only recorded with "+1 Revue"', () {
    RewatchRun? resume(Map<String, int> counts, {String? from, Map<String, DateTime> dates = const {}, int completed = 0}) =>
        resumeRewatch(
          episodesInOrder: _episodes,
          watchedEpisodes: _allWatched,
          counts: counts,
          watchedAt: dates,
          completedRewatches: completed,
          now: _now,
          from: from,
        );

    test('episodes already marked stay done, the next one follows', () {
      final run = resume({'s1e1': 1, 's1e2': 1}, from: 's1e2')!;
      expect(run.done.keys.toSet(), {'s1e1', 's1e2'});
      expect(run.full, isTrue);
      expect(
        remainingRewatch(run: run, episodesInOrder: _episodes, watchedEpisodes: _allWatched).first.key,
        's1e3',
      );
    });

    test('a whole first season then the second: still the full series', () {
      final run = resume({'s1e1': 1, 's1e2': 1, 's1e3': 1, 's2e1': 1}, from: 's2e1')!;
      expect(run.startSeason, 1);
      expect(run.full, isTrue);
      expect(run.left, {'s2e2'});
    });

    test('one episode seen again in season 1 does not pull season 2 back', () {
      final run = resume({'s1e2': 1, 's2e1': 1}, from: 's2e1')!;
      expect(run.startSeason, 2);
      expect(run.left, {'s2e2'});
      expect(run.done.keys, ['s2e1']);
    });

    test('without a given episode, starts from the last one rewatched', () {
      final run = resume(
        {'s1e2': 1, 's2e1': 1},
        dates: {'s1e2': DateTime(2026, 12, 20), 's2e1': DateTime(2022)},
      )!;
      expect(run.startSeason, 1);
      expect(run.done.keys.toSet(), {'s1e2', 's2e1'});
    });

    test('after a complete rewatch, only the new round counts', () {
      final counts = {for (final k in _allWatched.keys) k: 1};
      expect(resume(counts, completed: 1), isNull);
      expect(resume({...counts, 's1e1': 2}, completed: 1)!.done.keys, ['s1e1']);
    });

    test('nothing marked, or nothing left: nothing to pick up', () {
      expect(resume(const {}), isNull);
      expect(resume({'s2e1': 1, 's2e2': 1}, from: 's2e2'), isNull);
    });
  });

  test('survives a save and reload', () {
    final run = _tick(_start(), ['s1e1'], watchedAt: {'s1e1': DateTime(2024)}).run!;
    final item = _item(completed: 1, run: run);
    final restored = LibraryItem.fromMap(item.docId, item.toMap());
    expect(restored.rewatch!.left, run.left);
    expect(restored.rewatch!.done, run.done);
    expect(restored.rewatch!.startedAt, run.startedAt);
    expect(restored.rewatch!.full, isTrue);
    expect(restored.completedRewatches, 1);
  });

  test('a damaged rewatch is ignored, the series stays readable', () {
    final map = _item().toMap()..['rewatch'] = {'left': 'oops'};
    expect(LibraryItem.fromMap('tv_1', map).rewatch, isNull);
  });

  test('a series without a rewatch saves no rewatch fields', () {
    final map = _item().toMap();
    expect(map.containsKey('rewatch'), isFalse);
    expect(map.containsKey('completedRewatches'), isFalse);
  });
}
