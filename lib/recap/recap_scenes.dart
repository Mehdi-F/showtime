import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'ticket_pile.dart';

/// The drawings behind the yearly recap, told as an evening at the movies.
/// Each scene is a pure function of the time since it started, so it can be
/// paused, replayed or shown finished (reduced motion).

typedef SceneDrawing = void Function(Canvas canvas, Size size, double t);

class ScenePainter extends CustomPainter {
  final ValueListenable<double> time;
  final SceneDrawing draw;

  ScenePainter({required this.time, required this.draw}) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    draw(canvas, size, time.value);
    canvas.restore();
  }

  @override
  bool shouldRepaint(ScenePainter oldDelegate) => oldDelegate.draw != draw || oldDelegate.time != time;
}

// ---------------------------------------------------------------------------
// Small drawing helpers, shared with the festive decors.

double segment(double t, double from, double to) => ((t - from) / (to - from)).clamp(0.0, 1.0);
double easeOut(double k) => Curves.easeOutCubic.transform(k.clamp(0.0, 1.0));
double easeInOut(double k) => Curves.easeInOutSine.transform(k.clamp(0.0, 1.0));

Paint fill(Color color) => Paint()..color = color;

void disc(Canvas c, double x, double y, double r, Color color) => c.drawCircle(Offset(x, y), r, fill(color));

void glow(Canvas c, double x, double y, double r, Color color, [double strength = .66]) {
  final center = Offset(x, y);
  c.drawCircle(
    center,
    r,
    Paint()..shader = ui.Gradient.radial(center, r, [color.withValues(alpha: strength), color.withValues(alpha: 0)]),
  );
}

Path polygon(List<Offset> points) => Path()..addPolygon(points, true);

Paint vertical(double top, double bottom, List<Color> colors) => Paint()
  ..shader = ui.Gradient.linear(
    Offset(0, top),
    Offset(0, bottom),
    colors,
    [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)],
  );

void stars(Canvas c, double w, double h, int count, int seed, double t, [double alpha = 1]) {
  final random = Random(seed);
  for (var i = 0; i < count; i++) {
    final x = random.nextDouble() * w, y = random.nextDouble() * h, z = random.nextDouble();
    final a = alpha * (.35 + .5 * sin(t * (.5 + z) + z * 9).abs());
    disc(c, x, y, .6 + z * 1.1, Colors.white.withValues(alpha: a));
  }
}

final _textCache = <(String, double, FontWeight, Color), TextPainter>{};

/// Text painted inside a drawing, centred on (x, y).
void label(Canvas c, String text, double x, double y, double size, FontWeight weight, Color color) {
  final painter = _textCache.putIfAbsent(
    (text, size, weight, color),
    () => TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontFamily: 'Inter', fontSize: size, fontWeight: weight, color: color, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout(),
  );
  painter.paint(c, Offset(x - painter.width / 2, y - painter.height / 2));
}

// ---------------------------------------------------------------------------
// 1. Film leader: 3, 2, 1, then the projector lights up.

const leaderCount = 3.36;

void drawLeader(Canvas c, Size s, double t) {
  final w = s.width, h = s.height;
  if (t < leaderCount) {
    final beat = t / (leaderCount / 3);
    final number = 3 - beat.floor(), turn = beat % 1;
    final random = Random((t * 18).floor() + 1);
    final cx = w / 2 + (random.nextDouble() - .5) * 2.4, cy = h / 2 + (random.nextDouble() - .5) * 2.4;
    final center = Offset(cx, cy);
    final r = min(w, h) * .4;
    const ink = Color(0xFF1C1B18);
    c.drawRect(Offset.zero & s, fill(const Color(0xFFC9C3B2)));
    c.drawArc(Rect.fromCircle(center: center, radius: w + h), -pi / 2, turn * 2 * pi, true, fill(const Color(0xFF8F8A7C)));
    final line = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    c.drawLine(Offset(0, cy), Offset(w, cy), line);
    c.drawLine(Offset(cx, 0), Offset(cx, h), line);
    line.strokeWidth = 5;
    c.drawCircle(center, r, line);
    c.drawCircle(center, r * .86, line);
    label(c, '$number', cx, cy, (r * 1.35).roundToDouble(), FontWeight.w800, ink);
    final dust = fill(ink.withValues(alpha: .35));
    for (var i = 0; i < 5; i++) {
      c.drawRect(Rect.fromLTWH(random.nextDouble() * w, 0, 1, h), dust);
    }
    for (var i = 0; i < 14; i++) {
      c.drawCircle(Offset(random.nextDouble() * w, random.nextDouble() * h), random.nextDouble() * 2.2, dust);
    }
    return;
  }
  final u = t - leaderCount;
  c.drawRect(Offset.zero & s, fill(AppColors.background));
  final spread = w * .62 * easeOut(u / 1.1), bottom = h * .86;
  c.drawPath(
    polygon([Offset(w / 2 - 14, -30), Offset(w / 2 + 14, -30), Offset(w / 2 + spread, bottom), Offset(w / 2 - spread, bottom)]),
    vertical(0, bottom, const [Color(0x8CFFECAA), Color(0x00F6C945)]),
  );
  final random = Random(4);
  for (var i = 0; i < 46; i++) {
    final y = (random.nextDouble() * bottom + u * (6 + random.nextDouble() * 12)) % bottom;
    final x = w / 2 + (random.nextDouble() * 2 - 1) * spread * (y / bottom) * .9 + sin(u + i) * 5;
    disc(c, x, y, .7 + random.nextDouble() * 1.3, const Color(0xFFFFE9A8).withValues(alpha: .25 + .5 * random.nextDouble()));
  }
  if (u < .35) c.drawRect(Offset.zero & s, fill(Colors.white.withValues(alpha: 1 - u / .35)));
}

// ---------------------------------------------------------------------------
// 2. A block of flats at night: one column a month, a lit window for every
// few episodes.

const _monthLetters = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];

SceneDrawing building(List<int> monthlyEpisodes) {
  const floors = 13;
  final busiest = monthlyEpisodes.reduce(max);
  final perWindow = max(1, (busiest / 12).ceil());
  final best = monthlyEpisodes.indexOf(busiest);

  return (c, s, t) {
    final w = s.width, h = s.height;
    c.drawRect(Offset.zero & s, vertical(0, h, const [Color(0xFF0A1030), Color(0xFF1C1D4A), Color(0xFF4A2F5E)]));
    stars(c, w, h * .45, 50, 7, t);
    // Between the text and the roof.
    final moonX = w * .82, moonY = h * .36;
    glow(c, moonX, moonY, 80, const Color(0xFFF3E6C0));
    disc(c, moonX, moonY, 24, const Color(0xFFF7ECD0));
    disc(c, moonX + 7, moonY - 4, 4, const Color(0xFFE3D5B0));

    final skyline = Random(12);
    for (var x = -10.0; x < w;) {
      final width = 24 + skyline.nextDouble() * 30, height = h * (.24 + skyline.nextDouble() * .16);
      c.drawRect(Rect.fromLTWH(x, h - height, width, height), fill(const Color(0xFF171A3D)));
      x += width + 3;
    }

    final left = w * .06, width = w * .88, top = h * .44;
    final cell = (width - 20) / 12, floor = (h - top - 46) / floors;
    const wall = Color(0xFF0B0C1C);
    c.drawRect(Rect.fromLTWH(left, top, width, h - top), fill(wall));
    c.drawRect(Rect.fromLTWH(left - 5, top - 7, width + 10, 9), fill(const Color(0xFF151732)));
    c.drawRect(Rect.fromLTWH(left + width * .14, top - 30, 34, 24), fill(wall));
    c.drawRect(Rect.fromLTWH(left + width * .17, top - 52, 2, 24), fill(wall));
    disc(c, left + width * .17 + 1, top - 53, 2.4, sin(t * 4) > 0 ? const Color(0xFFFF5A52) : const Color(0xFF5B1E22));

    final done = segment(t, 4.4, 5.2);
    final random = Random(3);
    for (var m = 0; m < 12; m++) {
      final lit = (monthlyEpisodes[m] / perWindow).ceil();
      for (var f = 0; f < floors; f++) {
        final z = random.nextDouble();
        final x = left + 10 + m * cell + cell * .14, y = top + 12 + (floors - 1 - f) * floor;
        final ww = cell * .72, hh = floor * .7;
        final window = Rect.fromLTWH(x, y, ww, hh);
        c.drawRect(window, fill(const Color(0xFF1C1F3F)));
        if (f >= lit) continue;
        final on = easeOut((t - (.5 + m * .27 + f * .05)) / .25);
        if (on <= 0) continue;
        final alpha = on * (m == best ? 1 : 1 - .42 * done) * (z > .93 ? .72 + .28 * sin(t * 9 + z * 40) : 1);
        final light = z > .75 ? const Color(0xFFFFE08A) : (z > .5 ? AppColors.accent : const Color(0xFFFFD05A));
        c.drawRect(window, fill(light.withValues(alpha: alpha)));
        final shade = fill(const Color(0xFF3A2A12).withValues(alpha: alpha));
        if (z < .16) {
          // Someone watching.
          c.drawCircle(Offset(x + ww * .5, y + hh * .62), ww * .17, shade);
          c.drawRect(Rect.fromLTWH(x + ww * .24, y + hh * .78, ww * .52, hh * .22), shade);
        } else if (z < .24) {
          c.drawRect(Rect.fromLTWH(x + ww * .6, y + hh * .45, ww * .24, hh * .55), shade);
          c.drawRect(Rect.fromLTWH(x + ww * .3, y + hh * .7, ww * .4, hh * .3), shade);
        }
      }
      label(c, _monthLetters[m], left + 10 + m * cell + cell / 2, h - 18, 13, FontWeight.w700,
          m == best && done > 0 ? AppColors.accent : const Color(0xFF9A9CC4));
    }
  };
}

// ---------------------------------------------------------------------------
// 3. The sofa in front of the window, while days go by outside.

const _skies = <(double, Color, Color)>[
  (0.0, Color(0xFF0A1030), Color(0xFF1D2352)),
  (.2, Color(0xFF2A2A68), Color(0xFFF08A5D)),
  (.3, Color(0xFF58B0EA), Color(0xFFD6EEFB)),
  (.62, Color(0xFF4AA3E2), Color(0xFFC9E8FB)),
  (.75, Color(0xFF4B3A86), Color(0xFFFF7A4D)),
  (.86, Color(0xFF0E1438), Color(0xFF2C2A63)),
  (1.0, Color(0xFF0A1030), Color(0xFF1D2352)),
];

const daysSceneRun = 6.4;

/// How many times the sun and moon go round. Three at most, however many days
/// there are: past that they would only flicker. The counter tells the rest.
int sofaTurns(double days) => days < 1 ? 1 : (days < 2 ? 2 : 3);

SceneDrawing sofaDays(double days) {
  final turns = sofaTurns(days);
  return (c, s, t) {
    final phase = .78 + (turns - .3) * easeInOut(segment(t, .3, daysSceneRun)) + max(0.0, t - daysSceneRun) * .004;
    drawSofa(c, s, phase, t);
  };
}

/// Dusk, for the final poster.
void drawSofaAtDusk(Canvas c, Size s, double t) {
  drawSofa(c, s, .755, t);
  final w = s.width, h = s.height;
  c.drawRect(
    Rect.fromLTRB(0, h * .77, w, h),
    vertical(h * .77, h, const [Color(0x00280812), Color(0xCC280812), Color(0xF218050C)]),
  );
}

void drawSofa(Canvas c, Size s, double phase, double t) {
  final w = s.width, h = s.height, p = phase % 1;
  var i = 0;
  while (_skies[i + 1].$1 < p) {
    i++;
  }
  final from = _skies[i], to = _skies[i + 1];
  final k = (p - from.$1) / (to.$1 - from.$1);
  final high = Color.lerp(from.$2, to.$2, k)!, low = Color.lerp(from.$3, to.$3, k)!;
  final sill = h * .7;
  c.drawRect(Offset.zero & s, vertical(0, sill, [high, low]));
  final night = p < .2 ? 1 - p / .2 : (p > .76 ? (p - .76) / .24 : 0.0);
  if (night > 0) stars(c, w, sill * .8, 60, 21, t, night);

  final angle = (p - .25) * 2 * pi, reach = w * .48;
  final sunX = w / 2 - cos(angle) * reach, sunY = sill - sin(angle) * sill * .44;
  glow(c, sunX, sunY, 120, const Color(0xFFFFD873));
  disc(c, sunX, sunY, 34, const Color(0xFFFFE28A));
  final moonX = w / 2 + cos(angle) * reach, moonY = sill + sin(angle) * sill * .44;
  c.drawPath(
    Path()
      ..addArc(Rect.fromCircle(center: Offset(moonX, moonY), radius: 24), pi / 2, pi)
      ..quadraticBezierTo(moonX - 16, moonY, moonX, moonY + 24),
    fill(const Color(0xFFF4ECD6)),
  );

  final day = .25 + .75 * (1 - min(1, night + .15));
  void hill(double y, double height, Color dark, Color light, double shift) {
    final path = Path()..moveTo(0, h);
    for (var x = 0.0; x <= w + 8; x += 8) {
      path.lineTo(x, y + sin(x / w * 4 + shift) * height + sin(x / w * 9 + shift) * height * .3);
    }
    path
      ..lineTo(w + 8, h)
      ..close();
    c.drawPath(path, fill(Color.lerp(dark, light, day * .7)!));
  }

  hill(sill * .86, 16, const Color(0xFF12163A), const Color(0xFF6C9CC0), 1);
  hill(sill * .94, 12, const Color(0xFF0C0F2A), const Color(0xFF3D7A5C), 3.4);

  final frame = fill(const Color(0xFF120F16));
  c.drawRect(Rect.fromLTRB(0, sill, w, h), frame);
  c.drawRect(Rect.fromLTWH(0, 0, 10, h), frame);
  c.drawRect(Rect.fromLTWH(w - 10, 0, 10, h), frame);
  c.drawRect(Rect.fromLTWH(0, sill - 6, w, 10), frame);
  // Keeps the text readable at noon.
  c.drawRect(
    Rect.fromLTRB(10, 0, w - 10, h * .45),
    vertical(0, h * .45, const [Color(0x9E080A28), Color(0x66080A28), Color(0x00080A28)]),
  );

  final y = sill;
  const dark = Color(0xFF1B1518), seat = Color(0xFF7C2330), cushion = Color(0xFF9A2F3D);
  RRect round(double l, double t, double w, double h, double r) =>
      RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), Radius.circular(r));
  disc(c, w * .41, y - 18, 21, const Color(0xFF2A1B1A));
  c.drawRRect(round(w * .41 - 30, y - 2, 60, 60, 20), fill(const Color(0xFFD9A53A)));
  final cat = w * .64;
  c.drawOval(Rect.fromCenter(center: Offset(cat, y + 4), width: 34, height: 42), fill(dark));
  disc(c, cat, y - 18, 12, dark);
  c.drawPath(polygon([Offset(cat - 12, y - 20), Offset(cat - 9, y - 37), Offset(cat - 1, y - 27)]), fill(dark));
  c.drawPath(polygon([Offset(cat + 12, y - 20), Offset(cat + 9, y - 37), Offset(cat + 1, y - 27)]), fill(dark));
  c.drawPath(
    Path()
      ..moveTo(cat + 14, y + 14)
      ..quadraticBezierTo(cat + 38, y + 6, cat + 30 + sin(t * 3) * 5, y - 16),
    Paint()
      ..color = dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round,
  );
  c.drawRRect(round(w * .12, y + 12, w * .76, h, 26), fill(seat));
  c.drawRRect(round(w * .12, y + 12, w * .76, 22, 11), fill(cushion));
  c.drawRRect(round(w * .05, y + 44, w * .15, h, 22), fill(cushion));
  c.drawRRect(round(w * .8, y + 44, w * .15, h, 22), fill(cushion));
  c.drawLine(
    Offset(w / 2, y + 38),
    Offset(w / 2, h),
    Paint()
      ..color = const Color(0xFF5F1823)
      ..strokeWidth = 3,
  );
}

// ---------------------------------------------------------------------------
// 4. The curtain opens on the show of the year. Drawn in two parts, with the
// real poster in between.

double curtainOpening(double t) => easeInOut(segment(t, .7, 2.5));

Rect posterRect(Size s) {
  final width = min(s.width * .56, s.height * .34);
  return Rect.fromLTWH((s.width - width) / 2, s.height * .17, width, width * 1.5);
}

void drawStage(Canvas c, Size s, double t) {
  final w = s.width, h = s.height, open = curtainOpening(t);
  c.drawRect(Offset.zero & s, vertical(0, h, const [Color(0xFF1A0508), Color(0xFF3A0B12)]));
  const light = Color(0xFFFFE6A0);
  c.drawPath(
    polygon([Offset(w / 2 - 20, -10), Offset(w / 2 + 20, -10), Offset(w * .95, h * .83), Offset(w * .05, h * .83)]),
    fill(light.withValues(alpha: .2 * open)),
  );
  c.drawRect(Rect.fromLTRB(0, h * .8, w, h), fill(const Color(0xFF120306)));
  c.drawOval(
    Rect.fromCenter(center: Offset(w / 2, h * .8 + 6), width: w * .8, height: 32),
    fill(light.withValues(alpha: .22 * open)),
  );
}

void drawCurtains(Canvas c, Size s, double t) {
  final w = s.width, h = s.height, open = curtainOpening(t);
  const folds = 7;
  const reds = [Color(0xFF8F1420), Color(0xFFB51D2B), Color(0xFFA01825), Color(0xFF6F0E18)];
  final cover = ui.lerpDouble(w / 2 + 2, w * .09, open)!, fold = cover / folds;
  for (final side in [-1, 1]) {
    for (var i = 0; i < folds; i++) {
      final x = side < 0 ? i * fold : w - (i + 1) * fold;
      final sway = sin(t * 2 + i) * 2 * (1 - (open - .5).abs());
      final bottom = h * .86 + (i % 2) * 5;
      c.drawPath(
        Path()
          ..moveTo(x, 0)
          ..lineTo(x + fold + 1, 0)
          ..quadraticBezierTo(x + fold + sway, h * .5, x + fold + 1, bottom)
          ..lineTo(x, bottom)
          ..quadraticBezierTo(x + sway, h * .5, x, 0),
        fill(reds[i % 4]),
      );
    }
  }
  // Tall enough to hang below the status bar.
  final drop = h * .075, scallop = w / 5;
  for (var i = 0; i < 5; i++) {
    final l = i * scallop, r = l + scallop;
    c.drawPath(
      Path()
        ..moveTo(l, 0)
        ..lineTo(r, 0)
        ..lineTo(r, drop)
        ..quadraticBezierTo((l + r) / 2, drop + 42, l, drop)
        ..close(),
      fill(i.isOdd ? reds[2] : reds[1]),
    );
    c.drawPath(
      Path()
        ..moveTo(r, drop)
        ..quadraticBezierTo((l + r) / 2, drop + 42, l, drop),
      Paint()
        ..color = const Color(0xFFE0B040)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }
}

// ---------------------------------------------------------------------------
// 5. The films, as cinema tickets.

const _ticketColors = <(Color, Color)>[
  (Color(0xFFC8372D), Color(0xFFFFF1D6)),
  (Color(0xFFFFF6E0), Color(0xFF7A1C17)),
  (Color(0xFF16213F), Color(0xFFF6C945)),
  (Color(0xFF1D6B72), Color(0xFFFFF1D6)),
];

void drawTicketRays(Canvas c, Size s, double t) {
  final w = s.width, h = s.height;
  c.drawRect(Offset.zero & s, fill(AppColors.accent));
  final ray = Paint()..color = const Color(0xFFF0BB2A);
  final rays = Rect.fromCircle(center: Offset(w / 2, h * 1.02), radius: h * 1.3);
  for (var i = 0; i < 12; i++) {
    c.drawArc(rays, i / 6 * pi + t * .05, pi / 12, true, ray);
  }
}

/// The tickets alone: they fall in front of the figure. [pile] is asked for
/// once the drawing size is known.
SceneDrawing tickets({
  required TicketPile Function(Size size) pile,
  required String title,
  required String subtitle,
  required String year,
}) {
  return (c, s, t) {
    final p = pile(s)..moveTo(t);
    final ordered = [...p.tickets]..sort((a, b) => a.layer != b.layer ? a.layer - b.layer : a.index - b.index);
    for (final ticket in ordered) {
      final (paper, ink) = _ticketColors[ticket.index % 4];
      final angle = p.isTurned(ticket) ? ticket.angle + pi : ticket.angle;
      _drawTicket(c, ticket, angle, p.ticketWidth, paper, ink, title, subtitle, year);
    }
  };
}

void _drawTicket(Canvas c, Ticket ticket, double angle, double width, Color paper, Color ink, String title, String subtitle, String year) {
  // Drawn at a fixed size and scaled, so every label is laid out only once.
  const w = 170.0, h = 78.0;
  c.save();
  c.translate(ticket.x, ticket.y);
  c.rotate(angle);
  c.scale(width / w);
  final shape = Path()
    ..moveTo(-w / 2, -h / 2)
    ..lineTo(w / 2, -h / 2)
    ..lineTo(w / 2, -9)
    ..arcToPoint(const Offset(w / 2, 9), radius: const Radius.circular(9), clockwise: false)
    ..lineTo(w / 2, h / 2)
    ..lineTo(-w / 2, h / 2)
    ..lineTo(-w / 2, 9)
    ..arcToPoint(const Offset(-w / 2, -9), radius: const Radius.circular(9), clockwise: false)
    ..close();
  c.drawPath(shape.shift(const Offset(2, 4)), fill(const Color(0x33000000)));
  c.drawPath(shape, fill(paper));
  final line = Paint()
    ..color = ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;
  c.drawRect(Rect.fromLTRB(-w / 2 + 16, -h / 2 + 8, w / 2 - 16, h / 2 - 8), line);
  for (var y = -h / 2 + 10; y < h / 2 - 10; y += 8) {
    c.drawLine(Offset(w / 2 - 46, y), Offset(w / 2 - 46, y + 4), line);
  }
  label(c, title, -15, -6, 25, FontWeight.w800, ink);
  label(c, subtitle, -15, 16, 13, FontWeight.w600, ink);
  c.translate(w / 2 - 31, 0);
  c.rotate(pi / 2);
  label(c, year, 0, 0, 14, FontWeight.w800, ink);
  c.restore();
}
