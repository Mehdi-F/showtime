import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showtime/ambiance/ambiance.dart';
import 'package:showtime/widgets/launch_intro.dart';

int _built = 0;

class _FakeApp extends StatefulWidget {
  const _FakeApp();

  @override
  State<_FakeApp> createState() => _FakeAppState();
}

class _FakeAppState extends State<_FakeApp> {
  int taps = 0;

  @override
  void initState() {
    super.initState();
    _built++;
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(body: Center(child: TextButton(onPressed: () => setState(() => taps++), child: Text('taps $taps')))),
      );
}

void main() {
  setUp(() {
    _built = 0;
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> start(WidgetTester tester, {Future<Widget>? app, double from = 0}) async {
    await tester.pumpWidget(LaunchIntro(app: app ?? Future.value(const _FakeApp()), startFrom: () => from));
    await tester.pump();
  }

  Future<bool> covered(WidgetTester tester) async {
    var over = false;
    unawaited(LaunchIntro.finished.then((_) => over = true));
    await tester.pump(Duration.zero);
    return !over;
  }

  Future<void> run(WidgetTester tester, int milliseconds) async {
    for (var i = 0; i < milliseconds; i += 20) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  testWidgets('traces the logo, then opens onto the app built behind it', (tester) async {
    await start(tester);
    expect(_built, 1);
    LaunchIntro.firstScreenReady();
    await run(tester, 900);
    expect(await covered(tester), isTrue);
    await run(tester, 900);
    expect(await covered(tester), isFalse);
    // The same app, not a new one, and it answers.
    expect(_built, 1);
    await tester.tap(find.text('taps 0'));
    await tester.pump();
    expect(find.text('taps 1'), findsOneWidget);
  });

  testWidgets('gives a slow first screen a little time, not more', (tester) async {
    await start(tester);
    await run(tester, 2000);
    expect(await covered(tester), isTrue);
    await run(tester, 900);
    expect(await covered(tester), isFalse);
  });

  testWidgets('a tap skips it, without pressing what is behind', (tester) async {
    await start(tester);
    await run(tester, 200);
    await tester.tapAt(tester.getCenter(find.byType(LaunchIntro)));
    await run(tester, 700);
    expect(await covered(tester), isFalse);
    expect(find.text('taps 0'), findsOneWidget);
  });

  testWidgets('stays while the app cannot be built yet, even when tapped', (tester) async {
    final app = Completer<Widget>();
    await start(tester, app: app.future);
    await tester.tapAt(const Offset(200, 200));
    await run(tester, 4000);
    expect(await covered(tester), isTrue);
    app.complete(const _FakeApp());
    await run(tester, 800);
    expect(await covered(tester), isFalse);
  });

  double drawn(WidgetTester tester) {
    final paint = tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).firstWhere(
          (p) => '${p.runtimeType}' == '_IntroPainter',
        );
    return ((paint as dynamic).drawn as double Function())();
  }

  testWidgets('on the site, carries on from where the page got', (tester) async {
    await start(tester, from: .6);
    LaunchIntro.firstScreenReady();
    expect(drawn(tester), closeTo(.6, .05));
    await run(tester, 200);
    expect(drawn(tester), closeTo(.8, .06));
    await run(tester, 900);
    expect(await covered(tester), isFalse);
  });

  testWidgets('waits through a freeze instead of jumping to the end', (tester) async {
    await start(tester);
    LaunchIntro.firstScreenReady();
    await run(tester, 200);
    final before = drawn(tester);
    await tester.pump(const Duration(milliseconds: 900));
    expect(drawn(tester), lessThan(before + .06));
    await run(tester, 1700);
    expect(await covered(tester), isFalse);
  });

  testWidgets('is still traced when the device reduces animations', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await start(tester);
    LaunchIntro.firstScreenReady();
    await run(tester, 400);
    expect(drawn(tester), inInclusiveRange(.25, .5));
    await run(tester, 1500);
    expect(await covered(tester), isFalse);
  });

  // The site's page can't share the app's code.
  test("the site's opening screen has the app's dates and colours", () {
    final page = File('web/index.html').readAsStringSync();
    for (final a in Ambiance.values) {
      final line = RegExp('\\b${a.name}: \\[(.*?)\\]').firstMatch(page)!.group(1)!;
      final colors = RegExp('#([0-9A-F]{6})').allMatches(line).map((m) => int.parse('FF${m.group(1)}', radix: 16)).toList();
      expect(colors, [for (final c in a.rays) c.toARGB32()], reason: a.name);
    }
    final periods = RegExp(r"\['(\w+)', (\d+), (\d+)\]").allMatches(page).toList();
    expect(periods, hasLength(ambiancePeriods.length));
    for (final p in ambiancePeriods) {
      final m = periods.firstWhere((m) => m.group(1) == p.ambiance.name);
      expect(int.parse(m.group(2)!), p.fromMonth * 100 + p.fromDay, reason: p.ambiance.name);
      expect(int.parse(m.group(3)!), p.toMonth * 100 + p.toDay, reason: p.ambiance.name);
    }
    expect(page, contains('width: ${introLogoSize.round()}px; height: ${introLogoSize.round()}px'));
  });
}
