import 'package:flutter/material.dart';

/// The festive decors Showtime puts on around certain dates. Outside of
/// them, and when they're turned off, the app keeps its usual look.
enum Ambiance { none, newYear, valentine, pride, bastilleDay, pinkOctober, halloween, christmas }

/// Today's date; tests set their own.
@visibleForTesting
DateTime Function() ambianceClock = DateTime.now;

/// The dates each one covers, both included.
class AmbiancePeriod {
  final Ambiance ambiance;
  final int fromMonth, fromDay, toMonth, toDay;

  const AmbiancePeriod(this.ambiance, this.fromMonth, this.fromDay, this.toMonth, this.toDay);

  bool contains(DateTime date) {
    final day = date.month * 100 + date.day;
    final from = fromMonth * 100 + fromDay, to = toMonth * 100 + toDay;
    // The New Year one runs over the end of the year.
    return from <= to ? day >= from && day <= to : day >= from || day <= to;
  }
}

const ambiancePeriods = [
  AmbiancePeriod(Ambiance.newYear, 12, 27, 1, 2),
  AmbiancePeriod(Ambiance.valentine, 2, 10, 2, 14),
  AmbiancePeriod(Ambiance.pride, 6, 1, 6, 30),
  AmbiancePeriod(Ambiance.bastilleDay, 7, 13, 7, 14),
  AmbiancePeriod(Ambiance.pinkOctober, 10, 1, 10, 23),
  AmbiancePeriod(Ambiance.halloween, 10, 24, 11, 1),
  AmbiancePeriod(Ambiance.christmas, 12, 1, 12, 26),
];

Ambiance ambianceOn(DateTime date) {
  for (final period in ambiancePeriods) {
    if (period.contains(date)) return period.ambiance;
  }
  return Ambiance.none;
}

extension AmbianceLook on Ambiance {
  /// Replaces the yellow accent: buttons, progress bars, selected tab.
  /// Always light enough for the black text drawn on top of it.
  Color get accent => switch (this) {
        Ambiance.none => const Color(0xFFF6C945),
        Ambiance.newYear => const Color(0xFFFFD45C),
        Ambiance.valentine => const Color(0xFFFF7A96),
        Ambiance.pride => const Color(0xFFBE9BFF),
        Ambiance.bastilleDay => const Color(0xFF86B6FF),
        Ambiance.pinkOctober => const Color(0xFFFF93C2),
        Ambiance.halloween => const Color(0xFFFF8F26),
        Ambiance.christmas => const Color(0xFFFF7166),
      };

  /// The same, for text on the light theme's white pages.
  Color get ink => switch (this) {
        Ambiance.none => const Color(0xFF7A5600),
        Ambiance.newYear => const Color(0xFF7A5600),
        Ambiance.valentine => const Color(0xFFB3264A),
        Ambiance.pride => const Color(0xFF6A35C9),
        Ambiance.bastilleDay => const Color(0xFF1F4FB8),
        Ambiance.pinkOctober => const Color(0xFFB02468),
        Ambiance.halloween => const Color(0xFF9A4400),
        Ambiance.christmas => const Color(0xFFB3261E),
      };

  /// The logo's rays of light, from the first to the last.
  List<Color> get rays => switch (this) {
        Ambiance.none => const [Color(0xFFFFF3CF), Color(0xFFF6C945), Color(0xFFFF8A2B)],
        Ambiance.newYear => const [Color(0xFFFFFFFF), Color(0xFFFFD45C), Color(0xFF6BE0FF)],
        Ambiance.valentine => const [Color(0xFFFFC9D3), Color(0xFFFF9DB0), Color(0xFFFF4D72)],
        Ambiance.pride => prideColors,
        Ambiance.bastilleDay => const [Color(0xFF4D7DFF), Color(0xFFFFFFFF), Color(0xFFFF4D55)],
        Ambiance.pinkOctober => const [Color(0xFFFF6FAE), Color(0xFFFFB3D3), Color(0xFFFFFFFF)],
        Ambiance.halloween => const [Color(0xFFA86BFF), Color(0xFFFF8F26), Color(0xFFFFD88A)],
        Ambiance.christmas => const [Color(0xFFFF5A52), Color(0xFFFFFFFF), Color(0xFF3DB55B)],
      };

  /// What bursts out when something is ticked as watched.
  List<Color> get sparks => switch (this) {
        Ambiance.none => const [],
        Ambiance.newYear => const [Color(0xFFFFD45C), Color(0xFFFF6B6B), Color(0xFF6BE0FF), Colors.white],
        Ambiance.valentine => const [Color(0xFFFF5D7E), Color(0xFFFF9DB0), Color(0xFFFFC9D3)],
        Ambiance.pride => prideColors,
        Ambiance.bastilleDay => const [Color(0xFF4D7DFF), Colors.white, Color(0xFFFF4D55)],
        Ambiance.pinkOctober => const [Color(0xFFFF6FAE), Color(0xFFFFB3D3), Colors.white],
        Ambiance.halloween => const [Color(0xFFFF8F26), Color(0xFFA86BFF)],
        Ambiance.christmas => const [Colors.white, Color(0xFFDDEEFF)],
      };

  String get labelKey => 'ambiance.$name';
}

const prideColors = [
  Color(0xFFE8413C),
  Color(0xFFFF9A2E),
  Color(0xFFFFE04A),
  Color(0xFF3DB55B),
  Color(0xFF3F74F0),
  Color(0xFF9A4DD6),
];

/// Carries the current ambiance down the tree with the theme, so whatever
/// depends on it is redrawn when it changes.
class AmbianceTheme extends ThemeExtension<AmbianceTheme> {
  final Ambiance ambiance;

  const AmbianceTheme(this.ambiance);

  @override
  AmbianceTheme copyWith({Ambiance? ambiance}) => AmbianceTheme(ambiance ?? this.ambiance);

  @override
  AmbianceTheme lerp(AmbianceTheme? other, double t) => t < .5 ? this : other ?? this;
}

extension AmbianceContext on BuildContext {
  Ambiance get ambiance => Theme.of(this).extension<AmbianceTheme>()?.ambiance ?? Ambiance.none;
}
