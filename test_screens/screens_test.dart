// Renders the main screens with sample data into test_screens/goldens/*.png
// (run with --update-goldens). Used to review the design in CI without a
// device; not part of the regular `flutter test` run.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showtime/ambiance/ambiance.dart';
import 'package:showtime/models/library_item.dart';
import 'package:showtime/screens/login_screen.dart';
import 'package:showtime/screens/settings_screen.dart';
import 'package:showtime/screens/show_detail_screen.dart';
import 'package:showtime/screens/year_recap_screen.dart';
import 'package:showtime/widgets/launch_intro.dart';
import 'package:showtime/widgets/round_check.dart';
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

  // The yearly recap, scene by scene.
  testWidgets('recap', (tester) async {
    SharedPreferences.setMockInitialValues({'recap_shown_2026': true, 'settings_theme_mode': 1});
    recapClock = () => DateTime(2026, 12, 27);
    addTearDown(() => recapClock = DateTime.now);
    tester.view.physicalSize = const Size(390 * 1.2, 844 * 1.2);
    tester.view.devicePixelRatio = 1.2;
    addTearDown(tester.view.reset);
    final films = [for (final i in sampleLibrary()) if (i.type == 'movie') i];
    final items = [
      for (var n = 0; n < 34; n++)
        LibraryItem.fromMap('movie_x$n', {
          ...films[n % films.length].toMap(),
          'watched': true,
          'watchedAt': DateTime(2026, 1 + n % 12, 3).toIso8601String(),
        }),
      for (final i in sampleLibrary())
        if (i.type == 'tv')
          LibraryItem.fromMap(i.docId, {
            ...i.toMap(),
            'episodeWatchedAt': {
              for (final (n, key) in i.watchedEpisodes.keys.indexed)
                key: DateTime(2026, 1 + (n * 7 + n ~/ 5) % 12, 1 + n % 28, 21).toIso8601String(),
            },
          }),
    ];
    await tester.pumpWidget(sampleApp(dark: true, service: FakeLibraryService(items)));
    await settle(tester);
    tester.state<NavigatorState>(find.byType(Navigator).first).push(
          MaterialPageRoute<void>(builder: (_) => const YearRecapScreen(year: 2026)),
        );
    await settle(tester);
    Future<void> play(double seconds) async {
      for (var i = 0; i < seconds * 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> next() async {
      await tester.tapAt(const Offset(330, 420));
      await tester.pump();
    }

    await _shot(tester, 'recap-1-compte-a-rebours');
    await play(3);
    await _shot(tester, 'recap-1-titre');
    for (final (name, first, then) in [
      ('2-immeuble', 2.4, 4.2),
      ('3-canape', 2.2, 5.0),
      ('4-rideau', 1.6, 3.0),
      ('5-tickets', 2.2, 4.4),
      ('6-generique', 4.0, 4.0),
    ]) {
      await next();
      await play(first);
      await _shot(tester, 'recap-$name-a');
      await play(then);
      await _shot(tester, 'recap-$name-b');
    }
    await next();
    await play(3);
    await _shot(tester, 'recap-7-affiche');
    await tester.pump(const Duration(seconds: 10));
    tester.takeException();
  });

  // The top of the profile and a list in each festive look.
  for (final (ambiance, dark) in [
    for (final a in Ambiance.values)
      if (a != Ambiance.none) (a, true),
    (Ambiance.christmas, false),
  ]) {
    testWidgets('ambiance ${ambiance.name} ${dark ? 'dark' : 'light'}', (tester) async {
      SharedPreferences.setMockInitialValues({
        'recap_shown_2026': true,
        'settings_theme_mode': dark ? 1 : 0,
        'settings_ambiance': ambiance.name,
      });
      recapClock = () => DateTime(2026, 12, 27);
      addTearDown(() => recapClock = DateTime.now);
      tester.view.physicalSize = const Size(390 * 1.3, 760 * 1.3);
      tester.view.devicePixelRatio = 1.3;
      tester.view.padding = const FakeViewPadding(top: 32 * 1.3);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(sampleApp(dark: dark, ambiance: ambiance));
      await settle(tester);
      final name = 'ambiance-${ambiance.name}-${dark ? 'dark' : 'light'}';
      await _shot(tester, name);
      if (ambiance == Ambiance.christmas) {
        await tester.tap(find.text('Séries').last);
        await settle(tester);
        await _shot(tester, '$name-series');
        await tester.tap(find.byType(RoundCheck).at(1));
        await tester.pump(const Duration(milliseconds: 60));
        await tester.pump(const Duration(milliseconds: 340));
        await _shot(tester, '$name-coche');
        await settle(tester);
        tester.state<NavigatorState>(find.byType(Navigator).first).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            );
        await settle(tester);
        await _shot(tester, '$name-reglages');
      }
      await tester.pump(const Duration(seconds: 10));
      tester.takeException();
    });
  }

  // The opening screen, from the first ray to the iris.
  for (final ambiance in [Ambiance.none, Ambiance.newYear, Ambiance.pride]) {
    testWidgets('intro ${ambiance.name}', (tester) async {
      SharedPreferences.setMockInitialValues({'settings_ambiance': ambiance.name, 'recap_shown_2026': true, 'recap_shown_2027': true});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = sampleApp(dark: ambiance != Ambiance.pride, ambiance: ambiance);
      await tester.pumpWidget(LaunchIntro(app: Future.value(app), alreadyDrawn: false));
      await tester.pump();
      var at = 0;
      for (final ms in [600, 1000, 1275, 1425, 1500, 1575]) {
        while (at < ms) {
          await tester.pump(const Duration(milliseconds: 25));
          at += 25;
        }
        await expectLater(find.byType(LaunchIntro), matchesGoldenFile('goldens/intro-${ambiance.name}-${'$ms'.padLeft(4, '0')}.png'));
      }
      await tester.pump(const Duration(seconds: 10));
      if (ambiance != Ambiance.newYear) {
        tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => const LoginScreen()));
        await settle(tester);
        await _shot(tester, 'connexion-${ambiance.name}');
      }
      tester.takeException();
    });
  }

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
