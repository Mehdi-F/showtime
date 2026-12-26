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
    expect(find.text('Ton année 2026 sur Showtime'), findsOneWidget);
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

  testWidgets('stays closed outside the season', (tester) async {
    recapClock = () => DateTime(2026, 12, 25, 23);
    final service = await launch(tester, _filmsWatchedIn(2026));
    service.ready.complete();
    await settle(tester);
    expect(recap, findsNothing);
  });
}
