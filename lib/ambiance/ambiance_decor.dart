import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import '../recap/recap_scenes.dart' show disc, fill, glow, polygon;
import '../theme/app_theme.dart';
import 'ambiance.dart';
import 'ambiance_shapes.dart';

/// The festive layer over the profile's cover photo: hung from the top and
/// falling through, never hiding the photo itself. Nothing outside of the
/// festive periods.
class AmbianceCover extends StatefulWidget {
  /// Height taken by the status bar, which the garland hangs below.
  final double topInset;

  const AmbianceCover({super.key, required this.topInset});

  @override
  State<AmbianceCover> createState() => _AmbianceCoverState();
}

class _AmbianceCoverState extends State<AmbianceCover> with SingleTickerProviderStateMixin {
  // Starts mid-scene: the still version (reduced motion) is this instant.
  final _time = ValueNotifier<double>(2);
  late final Ticker _ticker = createTicker((elapsed) => _time.value = 2 + elapsed.inMicroseconds / 1e6);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final run = context.ambiance != Ambiance.none && !MediaQuery.disableAnimationsOf(context);
    if (run && !_ticker.isActive) _ticker.start();
    if (!run && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ambiance = context.ambiance;
    if (ambiance == Ambiance.none) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _CoverPainter(ambiance: ambiance, top: widget.topInset, time: _time),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _CoverPainter extends CustomPainter {
  final Ambiance ambiance;
  final double top;
  final ValueNotifier<double> time;

  _CoverPainter({required this.ambiance, required this.top, required this.time}) : super(repaint: time);

  @override
  void paint(Canvas c, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height, t = time.value;
    c.save();
    c.clipRect(Offset.zero & size);
    // Wide screens get more swags rather than stretched ones.
    final swags = max(3, (w / 130).round());
    switch (ambiance) {
      case Ambiance.none:
        break;
      case Ambiance.christmas:
        _falling(c, size, 40, speed: 30);
        const colors = [Color(0xFFFF5A52), Color(0xFFFFD35A), Color(0xFF54C77E), Color(0xFF6BB8FF)];
        garland(c, w, top, swags: swags, sag: 18, perSwag: 5, string: const Color(0xFF2C5A3A),
            hang: (i) => bulb(c, colors[i % 4], .5 + .5 * sin(t * 2.4 + i * 1.9)));
      case Ambiance.newYear:
        _fireworks(c, size, const [Color(0xFFFF6B6B), Color(0xFFFFD45C), Color(0xFF6BE0FF), Color(0xFFFF8AE0), Color(0xFF9DFF8A)]);
        _falling(c, size, 18, speed: 26);
      case Ambiance.bastilleDay:
        const flag = [Color(0xFF3F6BFF), Colors.white, Color(0xFFFF4D55)];
        _fireworks(c, size, flag);
        garland(c, w, top, swags: swags, sag: 14, perSwag: 6, string: Colors.white70, hang: (i) => _pennant(c, flag[i % 3]));
      case Ambiance.pride:
        garland(c, w, top, swags: swags, sag: 14, perSwag: 6, string: Colors.white70, hang: (i) => _pennant(c, prideColors[i % 6]));
        _falling(c, size, 20, speed: 24);
      case Ambiance.valentine:
        garland(c, w, top, swags: swags, sag: 16, perSwag: 4, string: const Color(0xFFFFC9D3), hang: (i) {
          c.translate(0, 9);
          c.drawPath(heartPath(8), fill(ambiance.sparks[i % 3]));
        });
        _falling(c, size, 14, speed: -20);
      case Ambiance.pinkOctober:
        garland(c, w, top, swags: swags, sag: 16, perSwag: 3, string: const Color(0xFFFFB3D3), hang: (i) {
          c.translate(0, 13);
          ribbon(c, 12, const Color(0xFFFF7DB5), const Color(0xFFD94C8C));
        });
        _falling(c, size, 16, speed: 24);
      case Ambiance.halloween:
        glow(c, w * .62, top + 46, 70, const Color(0xFFFF9A3A), .35);
        disc(c, w * .62, top + 46, 25, const Color(0xFFFFD88A));
        disc(c, w * .62 - 8, top + 40, 4.5, const Color(0xFFF0BE6A));
        disc(c, w * .62 + 9, top + 54, 3.4, const Color(0xFFF0BE6A));
        for (var i = 0; i < 5; i++) {
          final k = (t * .045 + i * .23) % 1;
          c.save();
          c.translate(w * (1.12 - k * 1.28), top + 26 + i * 21 + sin(t * 1.5 + i * 2) * 9);
          bat(c, .8 - i * .08, sin(t * 11 + i), const Color(0xFF7752AB));
          c.restore();
        }
        _web(c, t);
    }
    c.restore();
  }

  void _pennant(Canvas c, Color color) =>
      c.drawPath(polygon(const [Offset(-8, 0), Offset(8, 0), Offset(0, 17)]), fill(color));

  void _fireworks(Canvas c, Size size, List<Color> colors) {
    const bursts = [(.2, .4, 62.0, .0), (.62, .3, 74.0, .7), (.42, .5, 50.0, 1.4), (.88, .5, 46.0, 1.9), (.08, .6, 42.0, 2.5), (.5, .26, 56.0, 2.9)];
    for (var i = 0; i < bursts.length; i++) {
      final (x, y, radius, offset) = bursts[i];
      final k = ((time.value - offset) % 3.6) / 1.9;
      firework(c, size.width * x, top + (size.height - top) * y * .8, radius, k, colors[i % colors.length]);
    }
  }

  /// Drifts through the picture, forever and without keeping any state.
  void _falling(Canvas c, Size size, int count, {required double speed}) {
    final random = Random(11), t = time.value, h = size.height + 24;
    for (var i = 0; i < count; i++) {
      final x0 = random.nextDouble(), y0 = random.nextDouble(), z = random.nextDouble(), spin = random.nextDouble() - .5;
      final x = x0 * size.width + sin(t * (.5 + z * .6) + i * 2) * 14;
      final y = (y0 * h + t * speed * (.5 + z)) % h - 12;
      final edge = (min(y + 12, h - 12 - y) / 30).clamp(0.0, 1.0);
      final alpha = (.35 + .55 * z) * edge;
      if (ambiance == Ambiance.christmas && z < .82) {
        disc(c, x, y, 1 + z * 2.2, Colors.white.withValues(alpha: alpha));
        continue;
      }
      c.save();
      c.translate(x, y);
      if (ambiance != Ambiance.valentine) {
        c.rotate(t * spin * 2 + i);
        c.scale(1, .45 + .55 * sin(t * 1.6 + i).abs());
      }
      piece(c, ambiance, 4 + z * 3.5, i, t, alpha);
      c.restore();
    }
  }

  /// A cobweb in the corner opposite the menu, with its owner.
  void _web(Canvas c, double t) {
    const rays = 6, radius = 96.0;
    final thread = Paint()
      ..color = const Color(0x99E4D8F5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    c.save();
    c.translate(0, top - 6);
    for (var i = 0; i <= rays; i++) {
      final a = i / rays * pi / 2;
      c.drawLine(Offset.zero, Offset(cos(a) * radius, sin(a) * radius), thread);
    }
    for (var q = 1; q < 5; q++) {
      final d = radius * q / 4.6;
      final path = Path()..moveTo(d, 0);
      for (var i = 1; i <= rays; i++) {
        final a = i / rays * pi / 2, m = a - pi / rays / 4;
        path.quadraticBezierTo(cos(m) * d * .88, sin(m) * d * .88, cos(a) * d, sin(a) * d);
      }
      c.drawPath(path, thread);
    }
    const x = 118.0;
    final y = 52 + sin(t * .9) * 12;
    c.drawLine(const Offset(x, -40), Offset(x, y), thread);
    const body = Color(0xFF9C7DCB);
    disc(c, x, y + 5, 5.5, body);
    disc(c, x, y - 2, 3.2, body);
    final leg = Paint()
      ..color = body
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final s in [-1, 1]) {
      for (var i = 0; i < 4; i++) {
        c.drawPath(
          Path()
            ..moveTo(x, y + 2 + i * 1.6)
            ..quadraticBezierTo(x + s * 9, y - 5 + i * 4, x + s * 11, y + 4 + i * 4),
          leg,
        );
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_CoverPainter oldDelegate) => oldDelegate.ambiance != ambiance || oldDelegate.top != top;
}

/// What the profile picture wears: a hat, a ribbon, a rainbow ring…
class AmbianceAvatar extends StatelessWidget {
  final double size;
  final Widget child;

  const AmbianceAvatar({super.key, required this.size, required this.child});

  @override
  Widget build(BuildContext context) {
    final ambiance = context.ambiance;
    if (ambiance == Ambiance.none) return child;
    return CustomPaint(
      foregroundPainter: _AvatarPainter(ambiance, context.colorBackground),
      child: child,
    );
  }
}

class _AvatarPainter extends CustomPainter {
  final Ambiance ambiance;
  final Color background;

  _AvatarPainter(this.ambiance, this.background);

  @override
  void paint(Canvas c, Size size) {
    final r = size.width / 2, center = Offset(r, r);
    switch (ambiance) {
      case Ambiance.none:
        break;
      case Ambiance.christmas:
        _hat(c, r, () {
          c.drawPath(
            Path()
              ..moveTo(-26, 0)
              ..quadraticBezierTo(-20, -34, 10, -40)
              ..quadraticBezierTo(30, -40, 36, -18)
              ..quadraticBezierTo(24, -26, 18, -24)
              ..quadraticBezierTo(24, -12, 26, 0)
              ..close(),
            fill(const Color(0xFFD8343A)),
          );
          c.drawPath(
            Path()
              ..moveTo(18, -24)
              ..quadraticBezierTo(24, -12, 26, 0)
              ..lineTo(8, 0)
              ..quadraticBezierTo(16, -14, 18, -24),
            fill(const Color(0xFFB3242C)),
          );
          c.drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTWH(-31, -5, 62, 13), const Radius.circular(6.5)),
            fill(Colors.white),
          );
          disc(c, 37, -14, 7.5, Colors.white);
        });
      case Ambiance.halloween:
        _hat(c, r, () {
          const felt = Color(0xFF2A1740);
          c.drawOval(Rect.fromCenter(center: const Offset(0, 2), width: 82, height: 15), fill(felt));
          c.drawPath(
            Path()
              ..moveTo(-22, 1)
              ..quadraticBezierTo(-8, -20, -2, -46)
              ..quadraticBezierTo(8, -44, 17, -36)
              ..quadraticBezierTo(8, -34, 9, -28)
              ..quadraticBezierTo(14, -12, 22, 1)
              ..close(),
            fill(felt),
          );
          c.drawPath(polygon(const [Offset(-22, 1), Offset(-16, -8), Offset(17, -8), Offset(22, 1)]), fill(ambiance.accent));
          c.drawRect(
            const Rect.fromLTWH(-5, -8, 9, 8),
            Paint()
              ..color = const Color(0xFFFFE27A)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
        });
      case Ambiance.newYear:
        _hat(c, r, () {
          final cone = polygon(const [Offset(-20, 4), Offset(2, -44), Offset(22, 4)]);
          c.drawPath(cone, fill(const Color(0xFF3F4FD6)));
          c.save();
          c.clipPath(cone);
          for (var i = 0; i < 4; i++) {
            c.drawLine(
              Offset(-30, 2.0 - i * 15),
              Offset(30, -12.0 - i * 15),
              Paint()
                ..color = ambiance.accent
                ..strokeWidth = 5,
            );
          }
          c.restore();
          c.translate(2, -45);
          spark(c, 9, const Color(0xFFFF6B6B));
        });
      case Ambiance.pride:
        final ring = Rect.fromCircle(center: center, radius: r + 1);
        for (var i = 0; i < 6; i++) {
          c.drawArc(
            ring,
            -pi / 2 + i * pi / 3,
            pi / 3 + .02,
            false,
            Paint()
              ..color = prideColors[i]
              ..style = PaintingStyle.stroke
              ..strokeWidth = 5,
          );
        }
      case Ambiance.valentine:
        _badge(c, r, () => c.drawPath(heartPath(11), fill(const Color(0xFFFF4D72))));
      case Ambiance.pinkOctober:
        _badge(c, r, () => ribbon(c, 13, const Color(0xFFFF7DB5), const Color(0xFFD94C8C)));
      case Ambiance.bastilleDay:
        _badge(c, r, () {
          disc(c, 0, 0, 13, const Color(0xFFE8343C));
          disc(c, 0, 0, 9, Colors.white);
          disc(c, 0, 0, 5, const Color(0xFF2B50D8));
        });
    }
  }

  /// On the upper left of the picture, tilted.
  void _hat(Canvas c, double r, VoidCallback draw) {
    c.save();
    c.translate(r - r * .42, r - r * .82);
    c.rotate(-.42);
    c.scale(r / 42);
    draw();
    c.restore();
  }

  /// Pinned to the lower right, cut out from the picture.
  void _badge(Canvas c, double r, VoidCallback draw) {
    c.save();
    c.translate(r + r * .72, r + r * .68);
    disc(c, 0, 0, 17, background);
    draw();
    c.restore();
  }

  @override
  bool shouldRepaint(_AvatarPainter oldDelegate) => oldDelegate.ambiance != ambiance || oldDelegate.background != background;
}

/// At Christmas, a little snow settles on top of the profile's cards.
class AmbianceCard extends StatelessWidget {
  final Widget child;

  const AmbianceCard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    if (context.ambiance != Ambiance.christmas) return child;
    // On the light theme, white snow needs an edge to be seen.
    final light = Theme.of(context).brightness == Brightness.light;
    return CustomPaint(
      foregroundPainter: _SnowPainter(light ? const Color(0xFFD3E4F5) : const Color(0xFFF2F8FF)),
      child: child,
    );
  }
}

class _SnowPainter extends CustomPainter {
  final Color color;

  _SnowPainter(this.color);

  @override
  void paint(Canvas c, Size size) {
    final w = size.width, random = Random(2), steps = max(4, (w / 42).round());
    final path = Path()
      ..moveTo(5, 5)
      ..quadraticBezierTo(4, -4, 16, -4);
    for (var i = 1; i <= steps; i++) {
      final x = 16 + (w - 32) * i / steps;
      path.quadraticBezierTo(x - (w - 32) / steps / 2, -5 - random.nextDouble() * 4, x, -3.5);
    }
    path.quadraticBezierTo(w - 4, -4, w - 5, 5);
    for (var i = steps; i >= 0; i--) {
      final x = 9 + (w - 18) * i / (steps + 1);
      path.quadraticBezierTo(x + (w - 18) / (steps + 1) / 2, 4 + random.nextDouble() * 8, x, 2.5);
    }
    c.drawPath(path..close(), fill(color));
  }

  @override
  bool shouldRepaint(_SnowPainter oldDelegate) => oldDelegate.color != color;
}

/// A thin festive edge on top of the navigation bar, visible on every tab.
/// Still, so it costs nothing.
class AmbianceStrip extends StatelessWidget {
  const AmbianceStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final ambiance = context.ambiance;
    if (ambiance == Ambiance.none) return const SizedBox.shrink();
    final flat = ambiance == Ambiance.pride || ambiance == Ambiance.bastilleDay;
    return ExcludeSemantics(
      child: ColoredBox(
        color: context.colorBackground,
        child: SizedBox(
          height: flat ? 4 : 20,
          width: double.infinity,
          child: ClipRect(child: CustomPaint(painter: _StripPainter(ambiance))),
        ),
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  final Ambiance ambiance;

  _StripPainter(this.ambiance);

  @override
  void paint(Canvas c, Size size) {
    final w = size.width, swags = max(4, (w / 95).round());
    void bands(List<Color> colors) {
      final band = w / colors.length;
      for (var i = 0; i < colors.length; i++) {
        c.drawRect(Rect.fromLTWH(i * band, 0, band + 1, size.height), fill(colors[i]));
      }
    }

    switch (ambiance) {
      case Ambiance.none:
        break;
      case Ambiance.pride:
        bands(prideColors);
      case Ambiance.bastilleDay:
        bands(const [Color(0xFF2B50D8), Colors.white, Color(0xFFE8343C)]);
      case Ambiance.christmas:
        const colors = [Color(0xFFFF5A52), Color(0xFFFFD35A), Color(0xFF54C77E), Color(0xFF6BB8FF)];
        garland(c, w, 1, swags: swags, sag: 5, perSwag: 3, string: const Color(0xFF2C5A3A), hang: (i) {
          c.scale(.62);
          bulb(c, colors[i % 4], .8);
        });
      case Ambiance.newYear:
        garland(c, w, 1, swags: swags, sag: 6, perSwag: 3, string: const Color(0xFF9A7A2A), hang: (i) {
          c.translate(0, 5);
          spark(c, 5, ambiance.sparks[i % 3]);
        });
      case Ambiance.valentine:
        garland(c, w, 1, swags: swags, sag: 6, perSwag: 3, string: const Color(0xFFB0566A), hang: (i) {
          c.translate(0, 5);
          c.drawPath(heartPath(5), fill(ambiance.sparks[i % 3]));
        });
      case Ambiance.pinkOctober:
        garland(c, w, 1, swags: swags, sag: 5, perSwag: 2, string: const Color(0xFFB0567F), hang: (i) {
          c.translate(0, 6);
          ribbon(c, 6.5, const Color(0xFFFF7DB5), const Color(0xFFD94C8C));
        });
      case Ambiance.halloween:
        garland(c, w, 1, swags: swags, sag: 5, perSwag: 2, string: const Color(0xFF6B4A8A), hang: (i) {
          c.translate(0, 6);
          if (i.isEven) {
            pumpkin(c, 5);
          } else {
            bat(c, .38, .3, const Color(0xFFA86BFF));
          }
        });
    }
  }

  @override
  bool shouldRepaint(_StripPainter oldDelegate) => oldDelegate.ambiance != ambiance;
}

/// A burst of the season's shapes around [context]'s widget, when something
/// is ticked as watched.
void playAmbianceBurst(BuildContext context) {
  final ambiance = context.ambiance;
  if (ambiance == Ambiance.none || MediaQuery.disableAnimationsOf(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  final box = context.findRenderObject();
  if (overlay == null || box is! RenderBox || !box.hasSize) return;
  final center = box.localToGlobal(box.size.center(Offset.zero));
  final light = Theme.of(context).brightness == Brightness.light;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned.fill(
      child: _Burst(ambiance: ambiance, center: center, light: light, onDone: () => entry.remove()),
    ),
  );
  overlay.insert(entry);
}

class _Burst extends StatefulWidget {
  final Ambiance ambiance;
  final Offset center;
  final bool light;
  final VoidCallback onDone;

  const _Burst({required this.ambiance, required this.center, required this.light, required this.onDone});

  @override
  State<_Burst> createState() => _BurstState();
}

class _BurstState extends State<_Burst> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
    // Only built when animations are wanted: see playAmbianceBurst.
    animationBehavior: AnimationBehavior.preserve,
  )
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onDone();
    })
    ..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(painter: _BurstPainter(widget.ambiance, widget.center, widget.light, _controller)),
    );
  }
}

class _BurstPainter extends CustomPainter {
  final Ambiance ambiance;
  final Offset center;
  final bool light;
  final Animation<double> animation;

  _BurstPainter(this.ambiance, this.center, this.light, this.animation) : super(repaint: animation);

  @override
  void paint(Canvas c, Size size) {
    final random = Random(17), k = animation.value, t = k * 1.2;
    for (var i = 0; i < 24; i++) {
      final a = random.nextDouble() * 2 * pi, speed = 60 + random.nextDouble() * 170, r = 5 + random.nextDouble() * 5;
      // Slows down in the air, then falls.
      final d = speed * (1 - exp(-2.2 * t)) / 2.2 * 1.6;
      c.save();
      c.translate(center.dx + cos(a) * d, center.dy + sin(a) * d - 46 * t + 130 * t * t);
      if (ambiance != Ambiance.halloween) c.rotate(a + t * 3);
      piece(c, ambiance, r, i, t, 1 - k * k, onLight: light);
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_BurstPainter oldDelegate) => false;
}
