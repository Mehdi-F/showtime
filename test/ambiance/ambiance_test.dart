import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showtime/ambiance/ambiance.dart';

void main() {
  test('each period covers its dates, ends included', () {
    Ambiance on(int month, int day) => ambianceOn(DateTime(2026, month, day, 23, 59));
    expect(on(12, 1), Ambiance.christmas);
    expect(on(12, 26), Ambiance.christmas);
    expect(on(12, 27), Ambiance.newYear);
    expect(on(12, 31), Ambiance.newYear);
    expect(on(1, 1), Ambiance.newYear);
    expect(on(1, 2), Ambiance.newYear);
    expect(on(1, 3), Ambiance.none);
    expect(on(2, 14), Ambiance.valentine);
    expect(on(2, 15), Ambiance.none);
    expect(on(6, 1), Ambiance.pride);
    expect(on(6, 30), Ambiance.pride);
    expect(on(7, 14), Ambiance.bastilleDay);
    expect(on(7, 15), Ambiance.none);
    expect(on(10, 1), Ambiance.pinkOctober);
    expect(on(10, 23), Ambiance.pinkOctober);
    expect(on(10, 31), Ambiance.halloween);
    expect(on(11, 1), Ambiance.halloween);
    expect(on(11, 2), Ambiance.none);
    expect(on(8, 15), Ambiance.none);
  });

  test('every ambiance has its dates, and its colours stay readable', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
    }

    for (final a in Ambiance.values) {
      if (a != Ambiance.none) expect(ambiancePeriods.where((p) => p.ambiance == a), hasLength(1), reason: a.name);
      expect(contrast(a.accent, Colors.black), greaterThan(7), reason: '${a.name}: black on the accent');
      expect(contrast(a.accent, const Color(0xFF0D0D0D)), greaterThan(4.5), reason: '${a.name}: accent on the dark page');
      expect(contrast(a.ink, const Color(0xFFFAFAFA)), greaterThan(4.5), reason: '${a.name}: ink on the light page');
    }
  });
}
