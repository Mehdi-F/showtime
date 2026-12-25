// Renders the main screens with sample data into test_screens/goldens/*.png
// (run with --update-goldens). Used to review the design in CI without a
// device; not part of the regular `flutter test` run.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showtime/screens/show_detail_screen.dart';
import 'package:showtime/widgets/view_mode_toggle.dart';

import 'harness.dart';

Future<void> _shot(WidgetTester tester, String name) async {
  // Network images fail in tests (no plugins, no network); their error
  // reports aren't what is being reviewed here.
  tester.takeException();
  await expectLater(find.byKey(const ValueKey('shot')), matchesGoldenFile('goldens/$name.png'));
}

void main() {
  setUpAll(loadTestFonts);

  // The whole profile in one tall picture.
  testWidgets('profile, full height', (tester) async {
    SharedPreferences.setMockInitialValues({
      'recap_shown_${sampleNow.year}': true,
      'recap_shown_${sampleNow.year - 1}': true,
      'settings_theme_mode': 1,
    });
    tester.view.physicalSize = const Size(390 * 1.5, 2000 * 1.5);
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(sampleApp(dark: true));
    await settle(tester);
    await _shot(tester, '0-profil-complet-dark');
    await tester.pump(const Duration(seconds: 10));
    tester.takeException();
  });

  // Android's larger text setting: nothing may be cut or overflow.
  testWidgets('larger text', (tester) async {
    SharedPreferences.setMockInitialValues({
      'recap_shown_${sampleNow.year}': true,
      'recap_shown_${sampleNow.year - 1}': true,
      'settings_theme_mode': 1,
    });
    tester.view.physicalSize = const Size(360 * 1.5, 1300 * 1.5);
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(sampleApp(dark: true, textScale: 1.3));
    await settle(tester);
    await _shot(tester, '10-profil-grand-texte-dark');
    await tester.tap(find.text('Séries').last);
    await settle(tester);
    await _shot(tester, '11-series-grand-texte-dark');
    await tester.pump(const Duration(seconds: 10));
    tester.takeException();
  });

  for (final dark in [true, false]) {
    final mode = dark ? 'dark' : 'light';
    testWidgets('screens ($mode)', (tester) async {
      SharedPreferences.setMockInitialValues({
        'recap_shown_${sampleNow.year}': true,
        'recap_shown_${sampleNow.year - 1}': true,
        'settings_theme_mode': dark ? 1 : 0,
      });
      tester.view.physicalSize = const Size(390 * 1.5, 844 * 1.5);
      tester.view.devicePixelRatio = 1.5;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(sampleApp(dark: dark));
      await settle(tester);
      await _shot(tester, '1-profil-$mode');

      await tester.tap(find.text('Séries').last);
      await settle(tester);
      await _shot(tester, '2-series-$mode');

      await tester.tap(find.textContaining('VENIR').first);
      await settle(tester);
      await _shot(tester, '3-a-venir-$mode');

      await tester.tap(find.text('Films').last);
      await settle(tester);
      await _shot(tester, '4-films-$mode');

      // A show page, opened from the Séries list.
      await tester.tap(find.text('Séries').last);
      await settle(tester);
      await tester.tap(find.textContaining('EN COURS').first);
      await settle(tester);
      await tester.tap(find.text('SEVERANCE').first);
      await settle(tester);
      await _shot(tester, '5-fiche-serie-$mode');

      final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
      navigator.pop();
      await settle(tester);

      // The same tab as posters, then the page of a show being rewatched.
      await tester.tap(find.byType(ViewModeToggle).first);
      await settle(tester);
      await _shot(tester, '6-series-grille-$mode');

      final library = sampleLibrary();
      navigator.push(MaterialPageRoute<void>(
        builder: (_) => ShowDetailScreen(libraryItem: library.firstWhere((i) => i.tmdbId == 106)),
      ));
      await settle(tester);
      await tester.tap(find.text('ÉPISODES'));
      await settle(tester);
      await _shot(tester, '7-revisionnage-$mode');
      navigator.pop();
      await settle(tester);

      // Starting one, on a show that's up to date.
      navigator.push(MaterialPageRoute<void>(
        builder: (_) => ShowDetailScreen(libraryItem: library.firstWhere((i) => i.tmdbId == 107)),
      ));
      await settle(tester);
      await tester.tap(find.text('ÉPISODES'));
      await settle(tester);
      await _shot(tester, '8-revoir-$mode');
      await tester.tap(find.text('Revoir la série'));
      await settle(tester);
      await _shot(tester, '9-revoir-choix-$mode');

      // Let the TMDB background-refresh timers run out before teardown.
      await tester.pump(const Duration(seconds: 10));
      tester.takeException();
    });
  }
}
