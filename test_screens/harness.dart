// The app with sample data and in-memory services, shared by the design
// screenshots (test_screens/) and the interaction tests (test/screens/).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart' show User, UserCredential;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showtime/ambiance/ambiance.dart';
import 'package:showtime/sound/app_sounds.dart';
import 'package:showtime/logic/rewatch.dart';
import 'package:showtime/models/library_item.dart';
import 'package:showtime/models/rewatch_run.dart';
import 'package:showtime/models/watch_list.dart';
import 'package:showtime/providers/auth_provider.dart';
import 'package:showtime/providers/connectivity_provider.dart';
import 'package:showtime/providers/library_provider.dart';
import 'package:showtime/providers/lists_provider.dart';
import 'package:showtime/providers/settings_provider.dart';
import 'package:showtime/screens/home_shell.dart';
import 'package:showtime/services/auth_service.dart';
import 'package:showtime/services/body_store.dart';
import 'package:showtime/services/library_service.dart';
import 'package:showtime/services/link_service.dart';
import 'package:showtime/services/lists_service.dart';
import 'package:showtime/services/tmdb_service.dart';
import 'package:showtime/theme/app_theme.dart';

class _FakeUser implements User {
  @override
  String get uid => 'u1';
  @override
  String? get displayName => 'Mehdi';
  @override
  String? get email => 'mehdi@example.com';
  @override
  String? get photoURL => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthService implements AuthService {
  final User user = _FakeUser();
  @override
  Stream<User?> get authStateChanges => Stream.value(user);
  @override
  User? get currentUser => user;
  @override
  Future<UserCredential?> signInWithGoogle() async => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Keeps the library in memory and pushes an update after each write, like
/// Firestore does.
class FakeLibraryService implements LibraryService {
  List<LibraryItem> items;
  final _updates = StreamController<List<LibraryItem>>.broadcast();

  FakeLibraryService(this.items);

  LibraryItem show(int tmdbId) => items.firstWhere((i) => i.type == 'tv' && i.tmdbId == tmdbId);

  void _edit(int tmdbId, void Function(Map<String, dynamic> map) edit) {
    items = [
      for (final i in items)
        if (i.type == 'tv' && i.tmdbId == tmdbId) _edited(i, edit) else i,
    ];
    _updates.add(items);
  }

  LibraryItem _edited(LibraryItem item, void Function(Map<String, dynamic> map) edit) {
    final map = jsonDecode(jsonEncode(item.toMap())) as Map<String, dynamic>;
    edit(map);
    return LibraryItem.fromMap(item.docId, map);
  }

  @override
  Stream<List<LibraryItem>> watchLibrary(String uid) async* {
    yield items;
    yield* _updates.stream;
  }

  @override
  Future<void> markEpisodeWatched({
    required String uid,
    required int tmdbId,
    required int season,
    required int episode,
    required bool watched,
  }) async =>
      _edit(tmdbId, (m) {
        final key = 's${season}e$episode', now = DateTime.now().toIso8601String();
        (m['watchedEpisodes'] as Map)[key] = watched;
        watched ? (m['episodeWatchedAt'] as Map)[key] = now : (m['episodeWatchedAt'] as Map).remove(key);
        m['lastActivityAt'] = now;
      });

  @override
  Future<void> startRewatch({required String uid, required int tmdbId, required RewatchRun run}) async =>
      _edit(tmdbId, (m) => m['rewatch'] = run.toMap());

  @override
  Future<void> stopRewatch({required String uid, required int tmdbId}) async =>
      _edit(tmdbId, (m) => m.remove('rewatch'));

  @override
  Future<void> applyRewatchChange({
    required String uid,
    required int tmdbId,
    required RewatchChange change,
  }) async =>
      _edit(tmdbId, (m) {
        m['rewatch'] = change.run?.toMap();
        (m['episodeRewatchCounts'] as Map).addAll(change.counts);
        for (final e in change.watchedAt.entries) {
          final dates = m['episodeWatchedAt'] as Map;
          e.value == null ? dates.remove(e.key) : dates[e.key] = e.value!.toIso8601String();
        }
        if (change.completedRewatches != null) m['completedRewatches'] = change.completedRewatches;
      });

  @override
  Future<void> incrementRewatch({
    required String uid,
    required int tmdbId,
    required List<String> episodeKeys,
  }) async =>
      _edit(tmdbId, (m) {
        final counts = m['episodeRewatchCounts'] as Map;
        for (final k in episodeKeys) {
          counts[k] = ((counts[k] as int?) ?? 0) + 1;
        }
      });

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeListsService implements ListsService {
  @override
  Stream<List<WatchList>> watchLists(String uid) => Stream.value([
        WatchList(
          id: 'l1',
          name: 'Soirées ciné',
          items: [ListItemRef(tmdbId: 9001, type: 'movie'), ListItemRef(tmdbId: 9002, type: 'movie')],
          createdAt: DateTime(2026, 9, 1),
        ),
      ]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLinkService implements LinkService {
  @override
  Stream<List<String>> watchFriendUids(String uid) => Stream.value(const []);
  @override
  Future<void> ensureProfile({required String uid, String? displayName, String? email, String? photoUrl}) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final sampleNow = DateTime.now();
String _day(int offset) => sampleNow.add(Duration(days: offset)).toIso8601String().substring(0, 10);

class _Show {
  final int id;
  final String name;
  final List<int> seasons; // episode count per season
  final int watched; // episodes watched, in order
  final int lastActivityDaysAgo;
  final String status;
  final int? nextAirsInDays;
  final bool favorite;
  final int? rewatching; // episodes done in the rewatch in progress
  final int rewatches; // complete rewatches
  const _Show(this.id, this.name, this.seasons, this.watched, this.lastActivityDaysAgo,
      {this.status = 'Returning Series',
      this.nextAirsInDays,
      this.favorite = false,
      this.rewatching,
      this.rewatches = 0});
}

const _shows = [
  _Show(101, 'The Bear', [8, 10, 10], 22, 1, nextAirsInDays: 6, favorite: true),
  _Show(102, 'Severance', [9, 10], 16, 3, nextAirsInDays: 4),
  _Show(103, 'Arcane', [9, 9], 11, 20, status: 'Ended'),
  _Show(104, 'Slow Horses', [6, 6, 6, 6], 18, 2, nextAirsInDays: 1),
  _Show(105, 'Shōgun', [10], 0, 40),
  _Show(106, 'Dark', [10, 8, 8], 26, 5, status: 'Ended', favorite: true, rewatching: 12),
  _Show(107, 'Lupin', [5, 5, 7], 17, 90, status: 'Returning Series'),
  _Show(109, 'Chernobyl', [5], 5, 60, status: 'Ended', rewatches: 1),
  _Show(110, 'Breaking Bad', [7, 13, 13, 13, 16], 62, 120, status: 'Ended', rewatches: 2),
  _Show(108, 'The Office', [6, 22, 25, 19, 28, 26, 26, 24, 25], 60, 12, status: 'Ended'),
];

class _Movie {
  final int id;
  final String title;
  final int runtime;
  final bool watched;
  const _Movie(this.id, this.title, this.runtime, this.watched);
}

const _movies = [
  _Movie(9001, 'Dune : Deuxième partie', 166, false),
  _Movie(9002, 'Oppenheimer', 180, true),
  _Movie(9003, 'Past Lives', 106, false),
  _Movie(9004, 'Anatomie d\'une chute', 151, true),
  _Movie(9005, 'Le Comte de Monte-Cristo', 178, false),
  _Movie(9006, 'Perfect Days', 124, false),
];

List<LibraryItem> sampleLibrary() {
  final items = <LibraryItem>[];
  for (final s in _shows) {
    final watched = <String, bool>{};
    final watchedAt = <String, DateTime>{};
    var n = 0;
    for (var season = 1; season <= s.seasons.length; season++) {
      for (var e = 1; e <= s.seasons[season - 1]; e++) {
        if (n < s.watched) {
          watched['s${season}e$e'] = true;
          watchedAt['s${season}e$e'] = sampleNow.subtract(Duration(days: s.lastActivityDaysAgo, hours: s.watched - n));
        }
        n++;
      }
    }
    items.add(LibraryItem(
      docId: 'tv_${s.id}',
      tmdbId: s.id,
      type: 'tv',
      status: 'watching',
      addedAt: sampleNow.subtract(const Duration(days: 300)),
      watchedEpisodes: watched,
      watched: false,
      watchedAt: null,
      favorite: s.favorite,
      lastActivityAt: s.watched > 0 ? sampleNow.subtract(Duration(days: s.lastActivityDaysAgo)) : null,
      episodeWatchedAt: watchedAt,
      episodeRewatchCounts: {
        for (final (i, k) in watched.keys.indexed)
          if (s.rewatches > 0 || i < (s.rewatching ?? 0)) k: s.rewatches + (i < (s.rewatching ?? 0) ? 1 : 0),
      },
      completedRewatches: s.rewatches,
      rewatch: s.rewatching == null
          ? null
          : RewatchRun(
              startedAt: sampleNow.subtract(const Duration(days: 12)),
              startSeason: 1,
              full: true,
              left: watched.keys.skip(s.rewatching!).toSet(),
              done: {for (final k in watched.keys.take(s.rewatching!)) k: watchedAt[k]!.toIso8601String()},
            ),
    ));
  }
  for (final m in _movies) {
    items.add(LibraryItem(
      docId: 'movie_${m.id}',
      tmdbId: m.id,
      type: 'movie',
      status: 'watching',
      addedAt: sampleNow.subtract(Duration(days: m.id - 8990)),
      watchedEpisodes: const {},
      watched: m.watched,
      watchedAt: m.watched ? sampleNow.subtract(Duration(days: m.id - 8995)) : null,
    ));
  }
  return items;
}

MemoryBodyStore _tmdbFixtures() {
  final store = MemoryBodyStore();
  void put(String key, Object json) => store.entries[key] = StoredBody(jsonEncode(json), DateTime.now());
  for (final s in _shows) {
    // Episodes: aired in the past, except the last one of a returning show,
    // which airs in `nextAirsInDays`.
    var total = 0;
    for (final c in s.seasons) {
      total += c;
    }
    var index = 0;
    Map<String, dynamic>? next;
    for (var season = 1; season <= s.seasons.length; season++) {
      final episodes = <Map<String, dynamic>>[];
      for (var e = 1; e <= s.seasons[season - 1]; e++) {
        final isLast = index == total - 1;
        final airs = isLast && s.nextAirsInDays != null ? _day(s.nextAirsInDays!) : _day(-(total - index) * 7);
        final ep = {
          'episode_number': e,
          'name': 'Épisode $e',
          'air_date': airs,
          'overview': '',
          'still_path': null,
        };
        if (isLast && s.nextAirsInDays != null) {
          next = {'season_number': season, 'episode_number': e, 'name': 'Épisode $e', 'air_date': airs};
        }
        episodes.add(ep);
        index++;
      }
      put('season:${s.id}:$season', {'season_number': season, 'episodes': episodes});
    }
    put('tv:${s.id}', {
      'id': s.id,
      'name': s.name,
      'poster_path': null,
      'backdrop_path': null,
      'seasons': [
        for (var season = 1; season <= s.seasons.length; season++)
          {'season_number': season, 'episode_count': s.seasons[season - 1], 'name': 'Saison $season'},
      ],
      'next_episode_to_air': next,
      'status': s.status,
      'episode_run_time': [42],
      'genres': [
        {'name': 'Drame'},
      ],
      'overview': '',
      'vote_average': 8.2,
      'first_air_date': '2019-01-01',
      'last_air_date': '2026-01-01',
    });
  }
  for (final m in _movies) {
    put('movie:${m.id}', {
      'id': m.id,
      'title': m.title,
      'poster_path': null,
      'backdrop_path': null,
      'release_date': '2024-03-01',
      'runtime': m.runtime,
      'genres': [
        {'name': 'Drame'},
      ],
      'overview': '',
      'vote_average': 7.9,
    });
  }
  return store;
}

Future<void> loadTestFonts() async {
  final inter = FontLoader('Inter');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    inter.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Inter-$w.ttf').readAsBytesSync())));
  }
  await inter.load();
  final root = Platform.environment['FLUTTER_ROOT'];
  final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (root != null && icons.existsSync()) {
    final loader = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await loader.load();
  }
}

/// Notes what would be heard instead of playing it.
class FakeSoundOutput implements SoundOutput {
  final played = <String>[];
  final decks = <FakeSoundDeck>[];

  @override
  void prepare(String file) {}

  @override
  void effect(String file) => played.add(file);

  @override
  SoundDeck deck() {
    final deck = FakeSoundDeck(played);
    decks.add(deck);
    return deck;
  }
}

class FakeSoundDeck implements SoundDeck {
  final List<String> played;
  String? loaded;
  bool playing = false;
  bool disposed = false;
  double volume = 1;
  double from = -1;

  FakeSoundDeck(this.played);

  @override
  Future<void> load(SceneTrack track) async => loaded = track.file ?? 'wav of ${track.wav!.length} bytes';

  @override
  Future<void> play({double from = 0}) async {
    this.from = from;
    playing = true;
    played.add(loaded!);
  }

  @override
  Future<void> pause() async => playing = false;

  @override
  Future<void> setVolume(double volume) async => this.volume = volume;

  @override
  Future<void> dispose() async {
    playing = false;
    disposed = true;
  }
}

/// What the last [sampleApp] played.
late FakeSoundOutput sounds;

/// [ambiance] is fixed, whatever the date: pictures and tests must not change
/// at Christmas.
Widget sampleApp({
  required bool dark,
  FakeLibraryService? service,
  double textScale = 1,
  Ambiance ambiance = Ambiance.none,
}) {
  AppSounds.output = sounds = FakeSoundOutput();
  final fakeLibrary = service ?? FakeLibraryService(sampleLibrary());
  final library = LibraryProvider(fakeLibrary)..watch('u1');
  final lists = ListsProvider(_FakeListsService())..watch('u1');
  final tmdb = TmdbService(
    client: MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/watch/providers')) return http.Response('{"results":{}}', 200);
      if (path.endsWith('/credits')) return http.Response('{"cast":[]}', 200);
      if (path.endsWith('/images')) return http.Response('{"backdrops":[],"posters":[]}', 200);
      return http.Response('{"results":[]}', 200);
    }),
    store: _tmdbFixtures(),
  );
  return MultiProvider(
    providers: [
      Provider.value(value: tmdb),
      Provider<LibraryService>.value(value: fakeLibrary),
      Provider<ListsService>.value(value: _FakeListsService()),
      Provider<LinkService>.value(value: _FakeLinkService()),
      ChangeNotifierProvider(create: (_) => AuthProvider(_FakeAuthService())),
      ChangeNotifierProvider(create: (_) => ConnectivityProvider()),
      ChangeNotifierProvider(create: (_) => SettingsProvider()),
      ChangeNotifierProvider.value(value: library),
      ChangeNotifierProvider.value(value: lists),
    ],
    child: RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(isDark: false, ambiance: ambiance),
        darkTheme: buildAppTheme(isDark: true, ambiance: ambiance),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const HomeShell(),
      ),
    ),
  );
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

