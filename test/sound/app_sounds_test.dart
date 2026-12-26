import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showtime/ambiance/ambiance.dart';
import 'package:showtime/screens/settings_screen.dart';
import 'package:showtime/screens/year_recap_screen.dart';
import 'package:showtime/widgets/round_check.dart';

import '../../test_screens/harness.dart';

void main() {
  setUpAll(loadTestFonts);

  Future<void> open(WidgetTester tester, {bool? enabled, Ambiance ambiance = Ambiance.none}) async {
    SharedPreferences.setMockInitialValues({
      for (final y in [sampleNow.year, sampleNow.year - 1]) 'recap_shown_$y': true,
      'settings_sounds': ?enabled,
    });
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(sampleApp(dark: true, ambiance: ambiance));
    await settle(tester);
  }

  Future<void> tickAnEpisode(WidgetTester tester) async {
    await tester.tap(find.text('Séries').last);
    await settle(tester);
    await tester.tap(find.byType(RoundCheck).first);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
  }

  Future<void> push(WidgetTester tester, Widget screen) async {
    tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => screen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('ticking is heard, in the tone of the season', (tester) async {
    await open(tester);
    await tickAnEpisode(tester);
    expect(sounds.played, ['check.wav']);
    await open(tester, ambiance: Ambiance.halloween);
    await tickAnEpisode(tester);
    expect(sounds.played, ['check_halloween.wav']);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('turned off, nothing is heard; turning it on lets it hear one', (tester) async {
    await open(tester, enabled: false);
    await tickAnEpisode(tester);
    expect(sounds.played, isEmpty);
    await push(tester, const SettingsScreen());
    await tester.tap(find.text('Effets sonores'));
    await tester.pump();
    expect(sounds.played, ['check.wav']);
    expect((await SharedPreferences.getInstance()).getBool('settings_sounds'), isTrue);
    await tester.tap(find.text('Effets sonores'));
    await tester.pump();
    expect(sounds.played, ['check.wav']);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('the recap has its sound, which pauses, mutes and closes with it', (tester) async {
    await open(tester);
    await push(tester, YearRecapScreen(year: sampleNow.year));
    await settle(tester);
    expect(sounds.played.first, 'recap_leader.mp3');
    bool heard() => sounds.decks.any((d) => d.playing);
    expect(heard(), isTrue);
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    expect(heard(), isFalse);
    await tester.tap(find.byTooltip('Lecture'));
    await tester.pump();
    expect(heard(), isTrue);
    await tester.tap(find.byTooltip('Couper le son'));
    await tester.pump();
    expect(heard(), isFalse);

    // The app goes to the background and comes back.
    await tester.tap(find.byTooltip('Activer le son'));
    await tester.pump();
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(heard(), isFalse);
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(heard(), isTrue);

    await tester.tap(find.byTooltip('Fermer'));
    await settle(tester);
    expect(sounds.decks.every((d) => d.disposed), isTrue);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('opened by the app, the recap starts muted and offers the sound', (tester) async {
    await open(tester);
    await push(tester, YearRecapScreen(year: sampleNow.year, autoOpened: true));
    await tester.pump(const Duration(milliseconds: 500));
    expect(sounds.played, isEmpty);
    await tester.tap(find.text('Activer le son'));
    await tester.pump();
    expect(sounds.played, ['recap_leader.mp3']);
    await tester.tap(find.byTooltip('Fermer'));
    await settle(tester);
    await tester.pump(const Duration(seconds: 10));
  });
}
