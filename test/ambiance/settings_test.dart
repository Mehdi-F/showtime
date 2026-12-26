import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showtime/ambiance/ambiance.dart';
import 'package:showtime/providers/settings_provider.dart';
import 'package:showtime/widgets/round_check.dart';

import '../../test_screens/harness.dart';

void main() {
  setUpAll(loadTestFonts);
  setUp(() => ambianceClock = () => DateTime(2026, 12, 26));
  tearDown(() => ambianceClock = DateTime.now);

  Future<SettingsProvider> load() async {
    final settings = SettingsProvider();
    await Future<void>.delayed(Duration.zero);
    return settings;
  }

  test('follows the calendar until one is picked, and remembers the choice', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = await load();
    expect(settings.ambianceChoice, isNull);
    expect(settings.ambiance, Ambiance.christmas);
    ambianceClock = () => DateTime(2026, 12, 31);
    expect(settings.ambiance, Ambiance.newYear);

    await settings.setAmbiance(Ambiance.none);
    expect(settings.ambiance, Ambiance.none);
    expect((await load()).ambianceChoice, Ambiance.none);

    await settings.setAmbiance(Ambiance.halloween);
    expect((await load()).ambiance, Ambiance.halloween);

    await settings.setAmbiance(null);
    expect((await load()).ambianceChoice, isNull);
  });

  for (final still in [false, true]) {
    testWidgets('ticking an episode bursts${still ? ' but not with reduced motion' : ''}', (tester) async {
      SharedPreferences.setMockInitialValues({
        'recap_shown_${sampleNow.year}': true,
        'recap_shown_${sampleNow.year - 1}': true,
      });
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      if (still) {
        tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      await tester.pumpWidget(sampleApp(dark: true, ambiance: Ambiance.christmas));
      await settle(tester);
      await tester.tap(find.text('Séries').last);
      await settle(tester);
      final burst = find.byWidgetPredicate((w) => '${w.runtimeType}' == '_Burst');
      await tester.tap(find.byType(RoundCheck).first);
      await tester.pump(const Duration(milliseconds: 50));
      expect(burst, still ? findsNothing : findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pump();
      expect(burst, findsNothing);
      await tester.pump(const Duration(seconds: 10));
      expect(tester.takeException(), isNull);
    });
  }
}
