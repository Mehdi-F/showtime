import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showtime/screens/show_detail_screen.dart';
import 'package:showtime/widgets/round_check.dart';

import '../../test_screens/harness.dart';

// Sample library: Dark (106) is being rewatched, 12 episodes out of 26;
// Lupin (107, seasons of 5, 5 and 7) is up to date; Chernobyl (109) has one
// season of 5 and was rewatched once.
void main() {
  setUpAll(loadTestFonts);

  late FakeLibraryService service;

  // [marked]: episodes already "+1 Revue" before the show is opened.
  Future<void> open(WidgetTester tester, {int? show, List<String> marked = const []}) async {
    SharedPreferences.setMockInitialValues({
      'recap_shown_${sampleNow.year}': true,
      'recap_shown_${sampleNow.year - 1}': true,
    });
    service = FakeLibraryService(sampleLibrary());
    if (marked.isNotEmpty) await service.incrementRewatch(uid: 'u1', tmdbId: show!, episodeKeys: marked);
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(sampleApp(dark: true, service: service));
    await settle(tester);
    if (show == null) {
      await tester.tap(find.text('Séries').last);
    } else {
      tester.state<NavigatorState>(find.byType(Navigator).first).push(
            MaterialPageRoute<void>(builder: (_) => ShowDetailScreen(libraryItem: service.show(show))),
          );
      await settle(tester);
      await tester.tap(find.text('ÉPISODES'));
    }
    await settle(tester);
  }

  // Lets the background timers and the celebration run out.
  Future<void> close(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  Finder checkOf(String episodeRow) => find.descendant(
        of: find.widgetWithText(ListTile, episodeRow).first,
        matching: find.byType(RoundCheck),
      );

  testWidgets('Séries lists the rewatch, and its check moves on to the next episode', (tester) async {
    await open(tester);
    expect(find.text('EN REVISIONNAGE'), findsOneWidget);
    expect(find.text('2E VISIONNAGE'), findsOneWidget);
    expect(find.text('12/26'), findsOneWidget);

    // The badge's own row first, then the card's.
    final cardRow = find.ancestor(of: find.text('12/26'), matching: find.byType(Row)).at(1);
    await tester.tap(find.descendant(of: cardRow, matching: find.byType(RoundCheck)));
    await settle(tester);

    expect(find.text('13/26'), findsOneWidget);
    expect(service.show(106).rewatch!.done.length, 13);
    expect(service.show(106).episodeRewatchCounts['s2e3'], 1);
    expect(service.show(106).watchedEpisodes.values.every((w) => w), isTrue);
    await close(tester);
  });

  testWidgets('starting a rewatch, then ticking episode 3 along with 1 and 2', (tester) async {
    await open(tester, show: 107);
    await tester.tap(find.text('Revoir la série'));
    await settle(tester);
    await tester.tap(find.text('Le début'));
    await settle(tester);
    expect(find.text('2E VISIONNAGE'), findsOneWidget);
    expect(service.show(107).rewatch!.left.length, 17);

    await tester.tap(checkOf('3. Épisode 3'));
    await settle(tester);
    expect(find.text('Marquer les épisodes précédents ?'), findsOneWidget);
    await tester.tap(find.text('OUI'));
    await settle(tester);
    expect(service.show(107).rewatch!.done.keys.toSet(), {'s1e1', 's1e2', 's1e3'});
    expect(find.text('3 épisodes revus sur 17'), findsOneWidget);

    // Unticking one gives it back its place and its count.
    await tester.tap(checkOf('2. Épisode 2'));
    await settle(tester);
    expect(service.show(107).rewatch!.done.keys.toSet(), {'s1e1', 's1e3'});
    expect(service.show(107).episodeRewatchCounts['s1e2'], 0);
    await close(tester);
  });

  testWidgets('starting from a later season', (tester) async {
    await open(tester, show: 107);
    await tester.tap(find.text('Revoir la série'));
    await settle(tester);
    await tester.tap(find.text('Saison 3').last);
    await settle(tester);
    expect(find.text('REVISIONNAGE'), findsOneWidget);
    expect(service.show(107).rewatch!.left.length, 7);
    expect(service.show(107).rewatch!.full, isFalse);
    await close(tester);
  });

  testWidgets('a whole season in one tap', (tester) async {
    await open(tester, show: 106);
    final season = find.ancestor(of: find.text('Saison 2'), matching: find.byType(Row)).first;
    await tester.tap(find.descendant(of: season, matching: find.byType(GestureDetector)).last);
    await settle(tester);
    expect(service.show(106).rewatch!.done.length, 18);
    expect(service.show(106).rewatch!.left.every((k) => k.startsWith('s3')), isTrue);
    await close(tester);
  });

  testWidgets('finishing: watched twice, and no rewatch left', (tester) async {
    await open(tester, show: 106);
    final all = find.ancestor(of: find.text('TOUS LES ÉPISODES'), matching: find.byType(Row)).first;
    await tester.tap(find.descendant(of: all, matching: find.byType(GestureDetector)).last);
    await settle(tester);
    expect(find.textContaining('Il reste 14 épisodes'), findsOneWidget);
    await tester.tap(find.text('Tout marquer'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Revisionnage terminé !'), findsOneWidget);
    await settle(tester);
    expect(service.show(106).rewatch, isNull);
    expect(service.show(106).completedRewatches, 1);
    expect(find.textContaining('Vue 2 fois'), findsOneWidget);
    await close(tester);
  });

  testWidgets('stopping keeps what was already rewatched', (tester) async {
    await open(tester, show: 106);
    await tester.tap(find.text('Arrêter'));
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Arrêter'));
    await settle(tester);
    expect(service.show(106).rewatch, isNull);
    expect(service.show(106).episodeRewatchCounts['s1e1'], 1);
    expect(service.show(106).completedRewatches, 0);
    expect(find.text('Revoir la série'), findsOneWidget);
    await close(tester);
  });

  testWidgets('"+1 Revue" on one episode offers to follow the rewatch from there', (tester) async {
    await open(tester, show: 107);
    await tester.tap(find.text('Saison 2'));
    await settle(tester);
    await tester.tap(checkOf('1. Épisode 1'));
    await settle(tester);
    await tester.tap(find.text('+1 Revue'));
    await settle(tester);
    expect(find.text('Tu revois cette série ?'), findsOneWidget);
    await tester.tap(find.text('SUIVRE'));
    await settle(tester);
    final run = service.show(107).rewatch!;
    expect(run.done.length, 1);
    expect(service.show(107).episodeRewatchCounts[run.done.keys.single], 1);
    await close(tester);
  });

  testWidgets('episodes marked "+1 Revue" before tracking existed are picked up', (tester) async {
    await open(tester, show: 107, marked: ['s1e1', 's1e2', 's1e3']);
    await tester.tap(checkOf('4. Épisode 4'));
    await settle(tester);
    await tester.tap(find.text('+1 Revue'));
    await settle(tester);
    await tester.tap(find.text('SUIVRE'));
    await settle(tester);
    final item = service.show(107);
    expect(item.rewatch!.done.keys.toSet(), {'s1e1', 's1e2', 's1e3', 's1e4'});
    expect(item.episodeRewatchCounts['s1e1'], 1); // not counted twice
    expect(find.text('4 épisodes revus sur 17'), findsOneWidget);
    expect(find.text('2E VISIONNAGE'), findsOneWidget);
    await close(tester);
  });

  testWidgets('"Revoir la série" offers to go on from there, or to start over', (tester) async {
    await open(tester, show: 107, marked: ['s1e1', 's1e2']);
    await tester.tap(find.text('Revoir la série'));
    await settle(tester);
    expect(find.text('2 épisodes déjà marqués comme revus'), findsOneWidget);
    await tester.tap(find.text('Là où tu en es'));
    await settle(tester);
    expect(service.show(107).rewatch!.done.length, 2);
    expect(find.text('S01 | E03'), findsOneWidget);
    await close(tester);
  });

  testWidgets('"+1 Revue" on the only season of a series counts a whole viewing', (tester) async {
    await open(tester, show: 109);
    expect(find.textContaining('Vue 2 fois'), findsOneWidget);
    final season = find.ancestor(of: find.text('Saison 1'), matching: find.byType(Row)).first;
    await tester.tap(find.descendant(of: season, matching: find.byType(GestureDetector)).last);
    await settle(tester);
    await tester.tap(find.text('+1 Revue'));
    await settle(tester);
    expect(find.textContaining('Vue 3 fois'), findsOneWidget);
    expect(find.text('Tu revois cette série ?'), findsNothing); // nothing left to follow
    await close(tester);
  });

  testWidgets('the profile lists rewatched series and counts the time', (tester) async {
    await open(tester);
    await tester.tap(find.text('Profil').last);
    await settle(tester);
    expect(find.text('Séries revues'), findsOneWidget);
    expect(find.text('×2'), findsOneWidget); // Chernobyl
    expect(find.text('×3'), findsOneWidget); // Breaking Bad
    // (12 + 5 + 62 × 2) episodes × 42 min = 5922 min
    expect(find.text('Dont 4 j 2 h de revisionnage'), findsOneWidget);
    await close(tester);
  });
}
