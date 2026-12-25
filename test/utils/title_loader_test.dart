import 'package:flutter_test/flutter_test.dart';
import 'package:showtime/exceptions/app_exception.dart';
import 'package:showtime/services/tmdb_service.dart' show NotCachedException;
import 'package:showtime/utils/title_loader.dart';

void main() {
  test('everything stored: ready after one local pass, no network, one repaint', () async {
    final remote = <int>[];
    final results = <int, String>{};
    var repaints = 0;

    final load = loadTitles<int, String>(
      items: [1, 2, 3],
      resolve: (item, localOnly) async {
        if (!localOnly) remote.add(item);
        return 'title $item';
      },
      onResult: (item, r) => results[item] = r,
      onFailure: (_) {},
      repaint: () => repaints++,
    );
    await load.readyToShow;

    expect(results.length, 3);
    expect(remote, isEmpty);
    expect(repaints, 1);
    await load.done;
  });

  test('missing titles are fetched in the screen order before revealing', () async {
    final remote = <int>[];
    final results = <int, String>{};

    final load = loadTitles<int, String>(
      items: [1, 2, 3, 4],
      resolve: (item, localOnly) async {
        if (localOnly && item.isEven) throw const NotCachedException();
        if (!localOnly) remote.add(item);
        return 'title $item';
      },
      onResult: (item, r) => results[item] = r,
      onFailure: (_) {},
      repaint: () {},
      networkConcurrency: 1,
    );
    await load.readyToShow;

    expect(remote, [2, 4]);
    expect(results.keys.toSet(), {1, 2, 3, 4});
  });

  test('a failing title is retried, then reported as failed', () async {
    var attempts = 0;
    final failed = <int>[];

    final load = loadTitles<int, String>(
      items: [7],
      resolve: (item, localOnly) async {
        if (localOnly) throw const NotCachedException();
        attempts++;
        throw TmdbException('timeout');
      },
      onResult: (_, _) {},
      onFailure: failed.add,
      repaint: () {},
      retryDelay: (_) => Duration.zero,
    );
    await load.done;

    expect(attempts, 3);
    expect(failed, [7]);
  });

  test('a title TMDB no longer has (404) is not retried', () async {
    var attempts = 0;
    final failed = <int>[];

    final load = loadTitles<int, String>(
      items: [7],
      resolve: (item, localOnly) async {
        if (localOnly) throw const NotCachedException();
        attempts++;
        throw TmdbException('gone', statusCode: 404);
      },
      onResult: (_, _) {},
      onFailure: failed.add,
      repaint: () {},
      retryDelay: (_) => Duration.zero,
    );
    await load.done;

    expect(attempts, 1);
    expect(failed, [7]);
  });

  test('a retry that succeeds counts as a result', () async {
    var attempts = 0;
    final results = <int, String>{};

    final load = loadTitles<int, String>(
      items: [5],
      resolve: (item, localOnly) async {
        if (localOnly) throw const NotCachedException();
        attempts++;
        if (attempts == 1) throw TmdbException('timeout');
        return 'title $item';
      },
      onResult: (item, r) => results[item] = r,
      onFailure: (_) => fail('should not fail'),
      repaint: () {},
      retryDelay: (_) => Duration.zero,
    );
    await load.done;

    expect(results, {5: 'title 5'});
  });

  test('an empty library is ready immediately', () async {
    final load = loadTitles<int, String>(
      items: const [],
      resolve: (item, localOnly) async => '',
      onResult: (_, _) {},
      onFailure: (_) {},
      repaint: () {},
    );
    await load.readyToShow;
    await load.done;
  });
}
