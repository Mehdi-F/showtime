import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showtime/services/body_store.dart';
import 'package:showtime/services/tmdb_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String tvJson(String name) =>
      jsonEncode({'id': 1, 'name': name, 'poster_path': null, 'seasons': <dynamic>[]});

  late MemoryBodyStore store;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = MemoryBodyStore();
  });

  test('caches a successful response so a second call does not refetch', () async {
    var callCount = 0;
    final client = MockClient((request) async {
      callCount++;
      return http.Response(tvJson('Test Show'), 200);
    });
    final tmdb = TmdbService(client: client, store: store);

    final first = await tmdb.getTvDetails(1);
    final second = await tmdb.getTvDetails(1);

    expect(first.name, 'Test Show');
    expect(second.name, 'Test Show');
    expect(callCount, 1);
  });

  test('a stored copy is served at once, even past its freshness window', () async {
    store.entries['tv:1'] = StoredBody(tvJson('Stored Show'), DateTime.now().subtract(const Duration(days: 3)));
    var callCount = 0;
    final client = MockClient((request) async {
      callCount++;
      return http.Response(tvJson('Fresh Show'), 200);
    });
    final tmdb = TmdbService(client: client, store: store);

    final details = await tmdb.getTvDetails(1);

    // The refresh happens later, in the background — the caller never waits on it.
    expect(details.name, 'Stored Show');
    expect(callCount, 0);
  });

  test('a stored copy survives a failing network', () async {
    store.entries['tv:1'] = StoredBody(tvJson('Stored Show'), DateTime.now().subtract(const Duration(days: 3)));
    final client = MockClient((request) async => http.Response('Service Unavailable', 503));
    final tmdb = TmdbService(client: client, store: store);

    expect((await tmdb.getTvDetails(1)).name, 'Stored Show');
  });

  test('localOnly answers from the device and never touches the network', () async {
    var callCount = 0;
    final client = MockClient((request) async {
      callCount++;
      return http.Response(tvJson('Network Show'), 200);
    });
    final tmdb = TmdbService(client: client, store: store);

    await expectLater(tmdb.getTvDetails(1, localOnly: true), throwsA(isA<NotCachedException>()));
    store.entries['tv:1'] = StoredBody(tvJson('Stored Show'), DateTime.now());
    expect((await tmdb.getTvDetails(1, localOnly: true)).name, 'Stored Show');
    expect(callCount, 0);
  });

  test('throws when the request fails and nothing is stored', () async {
    final client = MockClient((request) async => http.Response('Service Unavailable', 503));
    final tmdb = TmdbService(client: client, store: store);

    await expectLater(tmdb.getTvDetails(1), throwsException);
  });

  test('clearCache (pull-to-refresh) goes back to TMDB but keeps the stored copy', () async {
    var callCount = 0;
    var fail = false;
    final client = MockClient((request) async {
      callCount++;
      if (fail) return http.Response('Service Unavailable', 503);
      return http.Response(tvJson('Show v$callCount'), 200);
    });
    final tmdb = TmdbService(client: client, store: store);

    expect((await tmdb.getTvDetails(1)).name, 'Show v1');
    await Future<void>.delayed(Duration.zero); // let the store write land

    tmdb.clearCache();
    await expectLater(tmdb.getTvDetails(1, localOnly: true), throwsA(isA<NotCachedException>()));
    expect((await tmdb.getTvDetails(1)).name, 'Show v2');
    await Future<void>.delayed(Duration.zero);

    tmdb.clearCache();
    fail = true;
    expect((await tmdb.getTvDetails(1)).name, 'Show v2');
    expect(callCount, 3);
  });

  test('wipeCache deletes what is stored', () async {
    store.entries['tv:1'] = StoredBody(tvJson('Stored Show'), DateTime.now());
    final tmdb = TmdbService(client: MockClient((_) async => http.Response('', 503)), store: store);

    await tmdb.wipeCache();

    expect(store.entries, isEmpty);
  });

  test('a failed fetch is not remembered, so the next call retries', () async {
    var callCount = 0;
    final client = MockClient((request) async {
      callCount++;
      if (callCount == 1) return http.Response('Service Unavailable', 503);
      return http.Response(tvJson('Recovered Show'), 200);
    });
    final tmdb = TmdbService(client: client, store: store);

    await expectLater(tmdb.getTvDetails(1), throwsException);
    final details = await tmdb.getTvDetails(1);

    expect(details.name, 'Recovered Show');
    expect(callCount, 2);
  });

  test('an unreadable stored body is dropped and fetched again', () async {
    store.entries['tv:1'] = StoredBody('{"truncated', DateTime.now());
    final client = MockClient((request) async => http.Response(tvJson('Fresh Show'), 200));
    final tmdb = TmdbService(client: client, store: store);

    await expectLater(tmdb.getTvDetails(1, localOnly: true), throwsException);
    await Future<void>.delayed(Duration.zero);
    expect(store.entries.containsKey('tv:1'), isFalse);
    expect((await tmdb.getTvDetails(1)).name, 'Fresh Show');
  });

  test('season bodies are stored without crew and guest stars', () {
    final body = jsonEncode({
      'season_number': 1,
      'episodes': [
        {
          'episode_number': 1,
          'name': 'Pilot',
          'crew': [
            {'name': 'Someone'},
          ],
          'guest_stars': [
            {'name': 'Someone else'},
          ],
        },
      ],
    });

    final compact = jsonDecode(TmdbService.compactBody('season:1:1', body)) as Map<String, dynamic>;
    final episode = (compact['episodes'] as List).first as Map<String, dynamic>;

    expect(episode['name'], 'Pilot');
    expect(episode.containsKey('crew'), isFalse);
    expect(episode.containsKey('guest_stars'), isFalse);
    expect(TmdbService.compactBody('tv:1', body), body);
  });
}
