import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showtime/models/library_item.dart';
import 'package:showtime/screens/year_recap_screen.dart';

import '../../test_screens/harness.dart';

/// A library whose first snapshot arrives when [ready] completes, as on a
/// phone, where the app is already on screen by then.
class _LateLibraryService extends FakeLibraryService {
  _LateLibraryService(super.items);

  final ready = Completer<void>();

  @override
  Stream<List<LibraryItem>> watchLibrary(String uid) async* {
    await ready.future;
    yield* super.watchLibrary(uid);
  }
}

// The sample films, all watched in June of [year].
List<LibraryItem> _filmsWatchedIn(int year) => [
      for (final i in sampleLibrary())
        if (i.type == 'movie')
          LibraryItem.fromMap(i.docId, {
            ...i.toMap(),
            'watched': true,
            'watchedAt': DateTime(year, 6, 1, 20).toIso8601String(),
          }),
    ];

void main() {
  setUpAll(loadTestFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    recapClock = () => DateTime(2026, 12, 26, 11, 57);
  });
  tearDown(() => recapClock = DateTime.now);

  const empty = "Pas assez d'activité cette année pour un récap.";
  final recap = find.byType(YearRecapScreen);

  Future<_LateLibraryService> launch(WidgetTester tester, List<LibraryItem> items) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = _LateLibraryService(items);
    await tester.pumpWidget(sampleApp(dark: true, service: service));
    await settle(tester);
    return service;
  }

  Future<bool?> shown() async => (await SharedPreferences.getInstance()).getBool('recap_shown_2026');

  testWidgets('opens on its own once the library is there, with the year in it', (tester) async {
    final service = await launch(tester, _filmsWatchedIn(2026));
    expect(recap, findsNothing);
    expect(await shown(), isNull);

    service.ready.complete();
    await settle(tester);
    expect(recap, findsOneWidget);
    expect(find.text(empty), findsNothing);
    expect(find.text('Ton année'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    expect(await shown(), isTrue);
  });

  testWidgets('does not open a second time', (tester) async {
    SharedPreferences.setMockInitialValues({'recap_shown_2026': true});
    final service = await launch(tester, _filmsWatchedIn(2026));
    service.ready.complete();
    await settle(tester);
    expect(recap, findsNothing);
  });

  testWidgets('stays closed for an empty year, and its message can be closed', (tester) async {
    final service = await launch(tester, _filmsWatchedIn(2025));
    service.ready.complete();
    await settle(tester);
    expect(recap, findsNothing);
    expect(await shown(), isNull);

    await tester.tap(find.text('Récap 2026'));
    await settle(tester);
    expect(find.text(empty), findsOneWidget);
    await tester.tap(find.descendant(of: recap, matching: find.byIcon(Icons.close)));
    await settle(tester);
    expect(recap, findsNothing);
  });

  // Two episodes a day in March, one a month otherwise, and the films.
  List<LibraryItem> fullYear() => [
        ..._filmsWatchedIn(2026),
        for (final i in sampleLibrary())
          if (i.type == 'tv')
            LibraryItem.fromMap(i.docId, {
              ...i.toMap(),
              'episodeWatchedAt': {
                for (final (n, key) in i.watchedEpisodes.keys.indexed)
                  key: DateTime(2026, n.isEven ? 3 : 1 + n % 12, 1 + n % 28, 21).toIso8601String(),
              },
            }),
      ];

  for (final (scale, size) in [(1.0, const Size(390, 844)), (1.5, const Size(340, 600))]) {
    testWidgets('plays to the end by itself at ${scale}x', (tester) async {
      SharedPreferences.setMockInitialValues({'recap_shown_2026': true});
      final service = _LateLibraryService(fullYear());
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(sampleApp(dark: true, service: service, textScale: scale));
      service.ready.complete();
      await settle(tester);
      tester.state<NavigatorState>(find.byType(Navigator).first).push(
            MaterialPageRoute<void>(builder: (_) => const YearRecapScreen(year: 2026)),
          );
      final seen = <String>{};
      // Frames longer than 50 ms are cut short, so none here.
      for (var i = 0; i < 90 * 20 && find.text('Revoir').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        for (final text in ['Ton année', 'épisodes', 'films', 'Séries terminées', 'devant l\'écran, mis bout à bout.']) {
          if (find.text(text).evaluate().isNotEmpty) seen.add(text);
        }
      }
      expect(seen, hasLength(5));
      expect(find.text('Une année Showtime'), findsOneWidget);

      await settle(tester);
      await tester.tap(find.text('Revoir'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Ton année'), findsOneWidget);

      // Right side: next scene. Left side: back to the previous one.
      await tester.tapAt(Offset(size.width * .8, size.height * .5));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('épisodes'), findsOneWidget);
      await tester.tapAt(Offset(size.width * .1, size.height * .5));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Ton année'), findsOneWidget);

      await tester.tap(find.byTooltip('Fermer'));
      await settle(tester);
      expect(recap, findsNothing);
      await tester.pump(const Duration(seconds: 10));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('stays closed outside the season', (tester) async {
    recapClock = () => DateTime(2026, 12, 25, 23);
    final service = await launch(tester, _filmsWatchedIn(2026));
    service.ready.complete();
    await settle(tester);
    expect(recap, findsNothing);
  });
}
