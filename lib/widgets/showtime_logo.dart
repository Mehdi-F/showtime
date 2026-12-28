import 'dart:math';

import 'package:flutter/material.dart';

import '../ambiance/ambiance.dart';
import '../theme/app_theme.dart';

/// The logo: an S traced by rays of light, in the colours of the moment.
/// Same drawing as tool/logo/make_logo.py and web/index.html.
class ShowtimeLogo extends StatelessWidget {
  final double size;

  /// On its dark tile, as on the home screen. The rays alone need a dark
  /// ground.
  final bool tile;
  final Ambiance? ambiance;

  const ShowtimeLogo({super.key, required this.size, this.tile = false, this.ambiance});

  @override
  Widget build(BuildContext context) {
    final logo = Semantics(
      image: true,
      label: 'Showtime',
      child: CustomPaint(
        size: Size.square(size),
        painter: ShowtimeLogoPainter(colors: (ambiance ?? context.ambiance).rays),
      ),
    );
    if (!tile) return logo;
    return DecoratedBox(
      decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(size * .26)),
      child: logo,
    );
  }
}

class ShowtimeLogoPainter extends CustomPainter {
  final List<Color> colors;

  /// From 0, nothing yet, to 1, the whole S. The rays set off one after the
  /// other.
  final double drawn;
  final double opacity;

  const ShowtimeLogoPainter({required this.colors, this.drawn = 1, this.opacity = 1});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.shortestSide / 100);
    final n = colors.length;
    for (var i = 0; i < n; i++) {
      final late = n == 1 ? 0.0 : .25 * i / (n - 1);
      final k = _ease(((drawn - late) / .75).clamp(0.0, 1.0));
      if (k == 0) continue;
      var path = _ray(i, n);
      if (k < 1) {
        final metric = path.computeMetrics().first;
        path = metric.extractPath(0, metric.length * k);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = colors[i].withValues(alpha: opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = n > 3 ? 4.3 : 6.4,
      );
    }
    canvas.restore();
  }

  // Written out, because web/index.html has to do exactly the same.
  static double _ease(double k) => k < .5 ? 4 * k * k * k : 1 - pow(2 - 2 * k, 3) / 2;

  /// Ray [i] of [n]: over the top circle, then under the bottom one. More
  /// than three share the same width.
  static Path _ray(int i, int n) {
    final radius = n > 3 ? 16.0 : 15.0, offset = (i - (n - 1) / 2) * (n > 3 ? 4.1 : 7.6);
    return Path()
      ..arcTo(Rect.fromCircle(center: Offset(50, 50 - radius), radius: radius + offset), -pi / 6, -pi * 4 / 3, true)
      ..arcTo(Rect.fromCircle(center: Offset(50, 50 + radius), radius: radius - offset), -pi / 2, pi * 4 / 3, false);
  }

  @override
  bool shouldRepaint(ShowtimeLogoPainter oldDelegate) =>
      oldDelegate.colors != colors || oldDelegate.drawn != drawn || oldDelegate.opacity != opacity;
}
