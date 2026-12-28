import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showtime/providers/settings_provider.dart';
import 'package:showtime/screens/settings_screen.dart';
import 'package:showtime/widgets/motion_setting.dart';

import '../../test_screens/harness.dart';

void main() {
  setUpAll(loadTestFonts);

  testWidgets('"always animate" overrides the device, and only shows when it matters', (tester) async {
    SharedPreferences.setMockInitialValues({'recap_shown_2025': true, 'recap_shown_2026': true, 'recap_shown_2027': true});
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(sampleApp(dark: true));
    await settle(tester);
    tester.state<NavigatorState>(find.byType(Navigator).first).push(
          MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
        );
    await settle(tester);
    expect(find.text('Toujours animer'), findsNothing);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('applies to what is below it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final settings = SettingsProvider();
    late bool reduced;
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: settings,
      child: MaterialApp(
        builder: (context, child) => MotionSetting(child: child!),
        home: Builder(builder: (context) {
          reduced = MediaQuery.disableAnimationsOf(context);
          return const SizedBox();
        }),
      ),
    ));
    await tester.pump();
    expect(reduced, isTrue);
    await settings.setAlwaysAnimate(true);
    await tester.pump();
    expect(reduced, isFalse);
    expect(SettingsProvider.savedAlwaysAnimate(await SharedPreferences.getInstance()), isTrue);
  });
}
