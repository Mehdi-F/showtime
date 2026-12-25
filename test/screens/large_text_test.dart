import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test_screens/harness.dart';

/// Android's larger text setting on a narrow phone: an overflow in any of
/// the main tabs fails the test.
void main() {
  setUpAll(loadTestFonts);

  for (final scale in [1.0, 1.3, 1.5]) {
    testWidgets('no overflow with text at ${scale}x', (tester) async {
      SharedPreferences.setMockInitialValues({
        'recap_shown_${sampleNow.year}': true,
        'recap_shown_${sampleNow.year - 1}': true,
      });
      tester.view.physicalSize = const Size(360, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(sampleApp(dark: true, textScale: scale));
      await settle(tester);
      expect(tester.takeException(), isNull, reason: 'Profil');
      for (final tab in ['Séries', 'Films']) {
        await tester.tap(find.text(tab).last);
        await settle(tester);
        expect(tester.takeException(), isNull, reason: tab);
      }
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });
  }
}
