import 'dart:math';

import 'package:flutter/material.dart';

import '../recap/recap_scenes.dart' show disc, fill, glow, polygon;
import 'ambiance.dart';

/// The little shapes the decors are made of, drawn around (0, 0).

void flake(Canvas c, double r, Color color) {
  final p = Paint()
    ..color = color
    ..strokeWidth = r * .2
    ..strokeCap = StrokeCap.round;
  for (var i = 0; i < 6; i++) {
    final a = i * pi / 3, ux = cos(a), uy = sin(a);
    c.drawLine(Offset.zero, Offset(ux * r, uy * r), p);
    for (final side in [-1, 1]) {
      final b = a + side * .6;
      c.drawLine(Offset(ux * r * .55, uy * r * .55), Offset(ux * r * .55 + cos(b) * r * .35, uy * r * .55 + sin(b) * r * .35), p);
    }
  }
}

Path heartPath(double r) => Path()
  ..moveTo(0, r * .95)
  ..cubicTo(-r * 1.5, -r * .1, -r * .75, -r * 1.15, 0, -r * .4)
  ..cubicTo(r * .75, -r * 1.15, r * 1.5, -r * .1, 0, r * .95)
  ..close();

void petal(Canvas c, double r, Color color) => c.drawPath(
      Path()
        ..moveTo(0, -r)
        ..quadraticBezierTo(r * .95, -r * .2, 0, r)
        ..quadraticBezierTo(-r * .95, -r * .2, 0, -r),
      fill(color),
    );

void spark(Canvas c, double r, Color color) => c.drawPath(
      polygon([
        for (var i = 0; i < 8; i++)
          Offset(cos(i * pi / 4) * (i.isOdd ? r * .35 : r), sin(i * pi / 4) * (i.isOdd ? r * .35 : r)),
      ]),
      fill(color),
    );

/// [flap] from -1 (wings down) to 1 (wings up).
void bat(Canvas c, double scale, double flap, Color color) {
  final u = flap * 9;
  c.save();
  c.scale(scale);
  c.drawPath(
    Path()
      ..moveTo(0, -3)
      ..quadraticBezierTo(8, -10 - u, 22, -6 - u)
      ..quadraticBezierTo(17, -1, 18, 5 - u * .4)
      ..quadraticBezierTo(12, 0, 9, 6)
      ..quadraticBezierTo(5, 2, 0, 8)
      ..quadraticBezierTo(-5, 2, -9, 6)
      ..quadraticBezierTo(-12, 0, -18, 5 - u * .4)
      ..quadraticBezierTo(-17, -1, -22, -6 - u)
      ..quadraticBezierTo(-8, -10 - u, 0, -3),
    fill(color),
  );
  c.drawPath(polygon(const [Offset(-4, -2), Offset(-4, -9), Offset(-1, -5), Offset(1, -5), Offset(4, -9), Offset(4, -2)]), fill(color));
  c.restore();
}

/// The pink ribbon of the breast cancer awareness month, [r] its half height.
void ribbon(Canvas c, double r, Color color, Color shade) {
  Path strand(double side) => Path()
    ..moveTo(-side * r * .14, -r * .98)
    ..cubicTo(side * r * .75, -r * 1.02, side * r * .5, -r * .2, -side * r * .32, r)
    ..lineTo(-side * r * .72, r * .78)
    ..cubicTo(-side * r * .1, -r * .05, side * r * .25, -r * .5, side * r * .12, -r * .66)
    ..quadraticBezierTo(side * r * .05, -r * .74, -side * r * .14, -r * .66)
    ..close();
  c.drawPath(strand(-1), fill(shade));
  c.drawPath(strand(1), fill(color));
}

void pumpkin(Canvas c, double r) {
  for (final d in [-.55, .55, .0]) {
    c.drawOval(
      Rect.fromCenter(center: Offset(d * r, 0), width: r * 1.24, height: r * 1.6),
      fill(d == 0 ? const Color(0xFFF0812A) : const Color(0xFFD9661A)),
    );
  }
  c.drawRect(Rect.fromLTWH(-r * .12, -r * 1.1, r * .24, r * .38), fill(const Color(0xFF4E6B24)));
  final light = fill(const Color(0xFFFFE27A));
  for (final s in [-1.0, 1.0]) {
    c.drawPath(polygon([Offset(s * r * .55, -r * .08), Offset(s * r * .32, -r * .42), Offset(s * r * .1, -r * .08)]), light);
  }
  c.drawPath(
    polygon([
      Offset(-r * .6, r * .15),
      Offset(-r * .2, r * .26),
      Offset(0, r * .16),
      Offset(r * .2, r * .26),
      Offset(r * .6, r * .15),
      Offset(0, r * .55),
    ]),
    light,
  );
}

/// The thing that falls or bursts for this ambiance. White ones turn blue
/// when drawn [onLight] pages, where they'd vanish.
void piece(Canvas c, Ambiance ambiance, double r, int index, double t, double alpha, {bool onLight = false}) {
  final colors = ambiance.sparks;
  if (colors.isEmpty) return;
  final own = colors[index % colors.length];
  final color = (onLight && own.computeLuminance() > .75 ? const Color(0xFF7FB0E0) : own).withValues(alpha: alpha);
  switch (ambiance) {
    case Ambiance.none:
      break;
    case Ambiance.christmas:
      flake(c, r, color);
    case Ambiance.halloween:
      bat(c, r / 14, sin(t * 14 + index), color);
    case Ambiance.valentine:
      c.drawPath(heartPath(r * .8), fill(color));
    case Ambiance.pinkOctober:
      petal(c, r, color);
    case Ambiance.newYear || Ambiance.pride || Ambiance.bastilleDay:
      if (index.isEven) {
        spark(c, r, color);
      } else {
        c.drawRect(Rect.fromCenter(center: Offset.zero, width: r * .7, height: r * 1.2), fill(color));
      }
  }
}

/// A string hung between points, sagging, with something every so often.
void garland(
  Canvas c,
  double width,
  double top, {
  required int swags,
  required double sag,
  required int perSwag,
  required Color string,
  required void Function(int index) hang,
}) {
  final span = width / swags;
  final path = Path()..moveTo(0, top);
  for (var i = 0; i < swags; i++) {
    path.quadraticBezierTo((i + .5) * span, top + sag * 2, (i + 1) * span, top);
  }
  c.drawPath(
    path,
    Paint()
      ..color = string
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8,
  );
  for (var i = 0; i < swags; i++) {
    for (var j = 0; j < perSwag; j++) {
      final k = (j + .5) / perSwag;
      c.save();
      c.translate((i + k) * span, top + 4 * k * (1 - k) * sag);
      // Leans with the string.
      c.rotate((1 - 2 * k) * sag * 4 / span * .5);
      hang(i * perSwag + j);
      c.restore();
    }
  }
}

void bulb(Canvas c, Color color, double on) {
  glow(c, 0, 9, 16, color, .6 * on);
  c.drawRect(const Rect.fromLTWH(-2.5, -1, 5, 5), fill(const Color(0xFF17301F)));
  c.drawOval(
    Rect.fromCenter(center: const Offset(0, 9), width: 9, height: 13),
    fill(Color.lerp(const Color(0xFF3A2A2A), color, .55 + .45 * on)!),
  );
  disc(c, -1.4, 6.5, 1.2, Colors.white.withValues(alpha: .5 * on));
}

void firework(Canvas c, double x, double y, double radius, double k, Color color) {
  if (k < 0 || k > 1) return;
  final e = Curves.easeOutCubic.transform(k), alpha = 1 - k * k;
  for (var ring = 0; ring < 2; ring++) {
    final p = Paint()
      ..color = (ring == 0 ? color : const Color(0xFFFFF3C9)).withValues(alpha: alpha)
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 26; i++) {
      final a = i / 26 * 2 * pi + ring * .12, d = radius * e * (ring == 0 ? 1 : .62), from = .35 + .5 * k;
      c.drawLine(
        Offset(x + cos(a) * d * from, y + sin(a) * d * from + k * k * 12),
        Offset(x + cos(a) * d, y + sin(a) * d + k * k * 18),
        p,
      );
    }
  }
}
