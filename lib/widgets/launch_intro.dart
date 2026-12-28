import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:shared_preferences/shared_preferences.dart';

import '../ambiance/ambiance.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';
import '../utils/page_intro.dart';
import 'showtime_logo.dart';

/// The opening screen: the logo is traced while the app gets ready behind
/// it, then opens like an iris onto the first screen.
///
/// It fills the time loading takes anyway, and never adds more than the
/// tracing itself. A tap skips it.
class LaunchIntro extends StatefulWidget {
  /// The app, once it can be built. It is put in place right away, under the
  /// opening screen.
  final Future<Widget> app;

  /// Where to pick up the tracing, from 0 to 1: the site's page starts it
  /// while the app downloads.
  final double Function() startFrom;

  const LaunchIntro({super.key, required this.app, this.startFrom = takeOverPageIntro});

  static Completer<void>? _running;
  static final _firstScreen = ValueNotifier<bool>(false);

  /// For whatever must not start behind the opening screen.
  static Future<void> get finished => _running?.future ?? Future.value();

  /// Said by the first screen once it has something to show.
  static void firstScreenReady() => _firstScreen.value = true;

  @override
  State<LaunchIntro> createState() => _LaunchIntroState();
}

class _LaunchIntroState extends State<LaunchIntro> with SingleTickerProviderStateMixin {
  static const _trace = 1.05;
  static const _open = .55;

  /// Past this, the first screen shows its own loading state instead.
  static const _patience = 2.2;

  /// However slow the device, opens after that.
  static const _limit = 3.2;

  late final Ticker _ticker = createTicker(_tick);
  final _time = ValueNotifier<double>(0);
  Widget? _app;
  Ambiance? _ambiance;
  double? _openedAt;
  bool _skipped = false;
  bool _done = false;
  bool _still = false;
  bool _alwaysAnimate = false;
  double _drawn = 0;
  double _lastTick = 0;

  @override
  void initState() {
    super.initState();
    LaunchIntro._running = Completer<void>();
    LaunchIntro._firstScreen.value = false;
    widget.app.then((app) {
      if (mounted) setState(() => _app = app);
    });
    _prepare();
  }

  Future<void> _prepare() async {
    var ambiance = ambianceOn(ambianceClock());
    // A matter of milliseconds: what was on screen before (Android's plain
    // ground, the site's own logo) stays until the colours are known.
    final binding = WidgetsBinding.instance..deferFirstFrame();
    try {
      final prefs = await SharedPreferences.getInstance();
      ambiance = SettingsProvider.savedAmbiance(prefs);
      _alwaysAnimate = SettingsProvider.savedAlwaysAnimate(prefs);
    } catch (_) {
      // The colours of the date will do.
    } finally {
      _drawn = widget.startFrom();
      binding.allowFirstFrame();
    }
    if (!mounted) return;
    setState(() => _ambiance = ambiance);
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    _finish();
    super.dispose();
  }

  void _finish() {
    final running = LaunchIntro._running;
    if (running != null && !running.isCompleted) running.complete();
  }

  void _tick(Duration elapsed) {
    final t = elapsed.inMicroseconds / 1e6;
    // Starting up keeps the device busy: when frames are missed the tracing
    // waits, rather than jumping ahead to a finished logo.
    _drawn = min(1, _drawn + min(.05, t - _lastTick) / _trace);
    _lastTick = t;
    final opened = _openedAt;
    if (opened == null) {
      final traced = _drawn >= 1 || t >= _limit;
      final ready = _app != null && (LaunchIntro._firstScreen.value || t >= _patience);
      if (_app != null && (_skipped || traced && ready)) _openedAt = t;
    } else if (t - opened >= _open) {
      _ticker.stop();
      setState(() => _done = true);
      _finish();
      return;
    }
    _time.value = t;
  }

  @override
  Widget build(BuildContext context) {
    final app = _app, ambiance = _ambiance;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        fit: StackFit.expand,
        children: [
          KeyedSubtree(key: const ValueKey('app'), child: app ?? const SizedBox.shrink()),
          if (!_done)
            AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.light,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _skipped = true,
                child: Builder(builder: (context) {
                  // Tracing a line moves nothing around, so it stays; the
                  // opening then fades instead of growing.
                  _still = !_alwaysAnimate && (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
                  return CustomPaint(
                    painter: _IntroPainter(
                      time: _time,
                      colors: ambiance?.rays,
                      openedAt: () => _openedAt,
                      drawn: () => _drawn,
                      opening: _open,
                      iris: !_still,
                    ),
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }
}

class _IntroPainter extends CustomPainter {
  final ValueNotifier<double> time;

  /// Null until the ambiance is known: only the ground, then.
  final List<Color>? colors;
  final double? Function() openedAt;
  final double Function() drawn;
  final double opening;

  /// Opens in a circle; otherwise (reduced motion) just fades.
  final bool iris;

  _IntroPainter({
    required this.time,
    required this.colors,
    required this.openedAt,
    required this.drawn,
    required this.opening,
    required this.iris,
  }) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value, opened = openedAt(), colors = this.colors;
    final k = opened == null ? 0.0 : ((t - opened) / opening).clamp(0.0, 1.0);
    final page = Offset.zero & size, center = size.center(Offset.zero);
    if (!iris) {
      canvas.drawRect(page, Paint()..color = AppColors.background.withValues(alpha: 1 - k));
      if (colors != null) _logo(canvas, center, colors, t, 1 - k, 1);
      return;
    }

    if (k == 0) {
      canvas.drawRect(page, Paint()..color = AppColors.background);
    } else {
      // The rays of the S become the rings around the opening.
      final width = size.shortestSide * .045, rings = colors ?? const <Color>[];
      final far = center.distance + width * rings.length;
      final radius = Curves.easeInCubic.transform(k) * far;
      canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(page)
          ..addOval(Rect.fromCircle(center: center, radius: radius)),
        Paint()..color = AppColors.background,
      );
      final grown = min(1.0, k * 4);
      for (var i = 0; i < rings.length; i++) {
        canvas.drawCircle(
          center,
          radius + (i + .5) * width * grown,
          Paint()
            ..color = rings[i]
            ..style = PaintingStyle.stroke
            ..strokeWidth = width * grown + .5,
        );
      }
    }
    if (colors != null && k < .35) _logo(canvas, center, colors, t, 1 - k / .35, 1 + k * .6);
  }

  void _logo(Canvas canvas, Offset center, List<Color> colors, double t, double opacity, double scale) {
    // Once traced, breathes a little if the app needs more time.
    final wait = max(0.0, t - 1.3), breath = 1 + .025 * sin(wait * 3.4) * min(1, wait);
    final side = introLogoSize * scale * (iris ? breath : 1);
    canvas.save();
    canvas.translate(center.dx - side / 2, center.dy - side / 2);
    ShowtimeLogoPainter(colors: colors, drawn: drawn(), opacity: opacity).paint(canvas, Size.square(side));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IntroPainter oldDelegate) => oldDelegate.colors != colors || oldDelegate.iris != iris;
}

/// Same as in web/index.html, so that one takes over from the other unseen.
const introLogoSize = 168.0;
