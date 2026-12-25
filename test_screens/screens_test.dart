// Renders the main screens with sample data into test_screens/goldens/*.png
// (run with --update-goldens). Used to review the design in CI without a
// device; not part of the regular `flutter test` run.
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
import 'package:showtime/models/library_item.dart';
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

class _FakeLibraryService implements LibraryService {
  final List<LibraryItem> items;
  _FakeLibraryService(this.items);
  @override
  Stream<List<LibraryItem>> watchLibrary(String uid) => Stream.value(items);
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

final _now = DateTime.now();
String _day(int offset) => _now.add(Duration(days: offset)).toIso8601String().substring(0, 10);

class _Show {
  final int id;
  final String name;
  final List<int> seasons; // episode count per season
  final int watched; // episodes watched, in order
  final int lastActivityDaysAgo;
  final String status;
  final int? nextAirsInDays;
  final bool favorite;
  const _Show(this.id, this.name, this.seasons, this.watched, this.lastActivityDaysAgo,
      {this.status = 'Returning Series', this.nextAirsInDays, this.favorite = false});
}

const _shows = [
  _Show(101, 'The Bear', [8, 10, 10], 22, 1, nextAirsInDays: 6, favorite: true),
  _Show(102, 'Severance', [9, 10], 16, 3, nextAirsInDays: 4),
  _Show(103, 'Arcane', [9, 9], 11, 20, status: 'Ended'),
  _Show(104, 'Slow Horses', [6, 6, 6, 6], 18, 2, nextAirsInDays: 1),
  _Show(105, 'Shōgun', [10], 0, 40),
  _Show(106, 'Dark', [10, 8, 8], 26, 200, status: 'Ended', favorite: true),
  _Show(107, 'Lupin', [5, 5, 7], 17, 90, status: 'Returning Series'),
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

List<LibraryItem> _libraryItems() {
  final items = <LibraryItem>[];
  for (final s in _shows) {
    final watched = <String, bool>{};
    final watchedAt = <String, DateTime>{};
    var n = 0;
    for (var season = 1; season <= s.seasons.length; season++) {
      for (var e = 1; e <= s.seasons[season - 1]; e++) {
        if (n < s.watched) {
          watched['s${season}e$e'] = true;
          watchedAt['s${season}e$e'] = _now.subtract(Duration(days: s.lastActivityDaysAgo, hours: s.watched - n));
        }
        n++;
      }
    }
    items.add(LibraryItem(
      docId: 'tv_${s.id}',
      tmdbId: s.id,
      type: 'tv',
      status: 'watching',
      addedAt: _now.subtract(const Duration(days: 300)),
      watchedEpisodes: watched,
      watched: false,
      watchedAt: null,
      favorite: s.favorite,
      lastActivityAt: s.watched > 0 ? _now.subtract(Duration(days: s.lastActivityDaysAgo)) : null,
      episodeWatchedAt: watchedAt,
    ));
  }
  for (final m in _movies) {
    items.add(LibraryItem(
      docId: 'movie_${m.id}',
      tmdbId: m.id,
      type: 'movie',
      status: 'watching',
      addedAt: _now.subtract(Duration(days: m.id - 8990)),
      watchedEpisodes: const {},
      watched: m.watched,
      watchedAt: m.watched ? _now.subtract(Duration(days: m.id - 8995)) : null,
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

Future<void> _loadFonts() async {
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

Widget _app({required bool dark}) {
  final library = LibraryProvider(_FakeLibraryService(_libraryItems()))..watch('u1');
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
      Provider<LibraryService>.value(value: _FakeLibraryService(const [])),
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
        theme: buildAppTheme(isDark: false),
        darkTheme: buildAppTheme(isDark: true),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        home: const HomeShell(),
      ),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  // Network images fail in tests (no plugins, no network); their error
  // reports aren't what is being reviewed here.
  tester.takeException();
  await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/$name.png'));
}

void main() {
  setUpAll(_loadFonts);

  // The whole profile in one tall picture.
  testWidgets('profile, full height', (tester) async {
    SharedPreferences.setMockInitialValues({
      'recap_shown_${_now.year}': true,
      'recap_shown_${_now.year - 1}': true,
      'settings_theme_mode': 1,
    });
    tester.view.physicalSize = const Size(390 * 1.5, 2000 * 1.5);
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(dark: true));
    await _settle(tester);
    await _shot(tester, '0-profil-complet-dark');
    await tester.pump(const Duration(seconds: 10));
    tester.takeException();
  });

  for (final dark in [true, false]) {
    final mode = dark ? 'dark' : 'light';
    testWidgets('screens ($mode)', (tester) async {
      SharedPreferences.setMockInitialValues({
        'recap_shown_${_now.year}': true,
        'recap_shown_${_now.year - 1}': true,
        'settings_theme_mode': dark ? 1 : 0,
      });
      tester.view.physicalSize = const Size(390 * 1.5, 844 * 1.5);
      tester.view.devicePixelRatio = 1.5;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_app(dark: dark));
      await _settle(tester);
      await _shot(tester, '1-profil-$mode');

      await tester.tap(find.text('Séries').last);
      await _settle(tester);
      await _shot(tester, '2-series-$mode');

      await tester.tap(find.textContaining('VENIR').first);
      await _settle(tester);
      await _shot(tester, '3-a-venir-$mode');

      await tester.tap(find.text('Films').last);
      await _settle(tester);
      await _shot(tester, '4-films-$mode');

      // A show page, opened from the Séries list.
      await tester.tap(find.text('Séries').last);
      await _settle(tester);
      await tester.tap(find.textContaining('EN COURS').first);
      await _settle(tester);
      await tester.tap(find.text('SEVERANCE').first);
      await _settle(tester);
      await _shot(tester, '5-fiche-serie-$mode');

      // Let the TMDB background-refresh timers run out before teardown.
      await tester.pump(const Duration(seconds: 10));
      tester.takeException();
    });
  }
}
