import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show LogicalKeyboardKey, SystemUiOverlayStyle;

import '../config/tmdb_config.dart';
import '../l10n/localization_context.dart';
import '../logic/year_recap.dart';
import '../theme/app_theme.dart';
import 'recap_scenes.dart';
import 'ticket_pile.dart';

/// One scene: how long it runs, and what is on screen for a given time.
class _Scene {
  final double duration;
  final SceneDrawing draw;

  /// Dark lettering over a light picture.
  final bool dark;
  final List<Widget> Function(BuildContext context, Size size)? layers;

  const _Scene({required this.duration, required this.draw, this.dark = false, this.layers});
}

/// The yearly recap, played like a short film: it moves on by itself, a tap
/// on the right skips ahead, one on the left goes back.
class RecapFilm extends StatefulWidget {
  final YearRecap recap;
  final String viewer;
  final VoidCallback onClose;

  const RecapFilm({super.key, required this.recap, required this.viewer, required this.onClose});

  @override
  State<RecapFilm> createState() => _RecapFilmState();
}

class _RecapFilmState extends State<RecapFilm> with SingleTickerProviderStateMixin {
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker(_tick);
  late List<_Scene> _scenes;
  Duration _lastTick = Duration.zero;
  int _index = 0;
  bool _playing = true;
  bool? _still; // the system asks for reduced motion
  TicketPile? _pile;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scenes = _buildScenes();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still == _still) return;
    _still = still;
    if (still) _playing = false;
    _go(_index);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) {
    // A long gap means the app was in the background: carry on from there.
    final dt = min(.05, (elapsed - _lastTick).inMicroseconds / 1e6);
    _lastTick = elapsed;
    final next = _time.value + dt;
    if (next < _scenes[_index].duration) {
      _time.value = next;
    } else if (_index < _scenes.length - 1) {
      _go(_index + 1);
    } else {
      _time.value = _scenes[_index].duration;
      _ticker.stop();
    }
  }

  void _updateTicker() {
    final run = _playing && _still != true;
    if (run && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _go(int index) {
    final target = index.clamp(0, _scenes.length - 1);
    // Reduced motion: every scene is shown finished.
    _time.value = _still == true ? _scenes[target].duration : 0;
    if (target != _index) setState(() => _index = target);
    _updateTicker();
  }

  void _next() {
    if (_index < _scenes.length - 1) _go(_index + 1);
  }

  void _previous() => _go(_still != true && _time.value > 1.5 ? _index : _index - 1);

  void _togglePlay() {
    setState(() => _playing = !_playing);
    _updateTicker();
  }

  void _replay() {
    setState(() => _playing = _still != true);
    _go(0);
  }

  // -------------------------------------------------------------------------

  String _count(int n, String one, String many) => '${_number(n)} ${context.tr(n > 1 ? many : one)}';

  /// 1 284, with a space that never breaks.
  static String _number(int n) {
    final digits = '$n';
    final out = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write('\u00A0');
      out.write(digits[i]);
    }
    return '$out';
  }

  String _span(int n, String one, String many) =>
      context.tr(n > 1 ? many : one).replaceAll('{n}', _number(n));

  List<_Scene> _buildScenes() {
    final r = widget.recap;
    final hours = r.totalWatchTime.inHours;
    final tr = context.tr;

    final scenes = <_Scene>[
      _Scene(
        duration: 7.2,
        draw: drawLeader,
        layers: (context, size) => [
          Center(
            child: _Reveal(
              time: _time,
              at: leaderCount + .3,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(tr('recap.introTitle'), style: _heading),
                  Text('${r.year}', style: _huge(min(size.width * .29, 128)).copyWith(color: AppColors.accent)),
                ],
              ),
            ),
          ),
        ],
      ),
    ];

    if (r.episodesWatched > 0) {
      final busiest = r.monthlyEpisodes.reduce(max);
      final month = tr('recap.months').split(',')[r.monthlyEpisodes.indexOf(busiest)];
      scenes.add(_Scene(
        duration: 8.5,
        draw: building(r.monthlyEpisodes),
        layers: (context, size) => [
          _top(
            context,
            _Reveal(
              time: _time,
              at: .3,
              child: _Counter(
                time: _time,
                size: size,
                text: (t) => _number((r.episodesWatched * easeOut(segment(t, .4, 4.4))).round()),
                caption: (_) => tr(r.episodesWatched > 1 ? 'recap.episodes' : 'recap.episode'),
              ),
            ),
            busiest > 1
                ? _Reveal(
                    time: _time,
                    at: 4.6,
                    child: Text(
                      tr('recap.bestMonth').replaceAll('{month}', month).replaceAll('{n}', _number(busiest)),
                      style: _body,
                    ),
                  )
                : null,
          ),
        ],
      ));
    }

    if (hours >= 1) {
      scenes.add(_Scene(
        duration: 9,
        draw: sofaDays(hours / 24),
        layers: (context, size) => [
          _top(
            context,
            _Reveal(
              time: _time,
              at: .3,
              child: _Counter(
                time: _time,
                size: size,
                text: (t) {
                  final now = _hoursAt(t, hours);
                  return hours < 24
                      ? _span(now, 'recap.hour', 'recap.hours')
                      : _span(now ~/ 24, 'recap.day', 'recap.days');
                },
                caption: (t) => hours < 24
                    ? null
                    : tr('recap.andHours').replaceAll(
                        '{hours}',
                        _span(_hoursAt(t, hours) % 24, 'recap.hour', 'recap.hours'),
                      ),
              ),
            ),
            _Reveal(time: _time, at: .5, child: Text(tr('recap.onScreen'), style: _body)),
          ),
        ],
      ));
    }

    final topShow = r.topShowTitle;
    if (topShow != null) {
      scenes.add(_Scene(
        duration: 7.5,
        draw: drawStage,
        layers: (context, size) => [
          AnimatedBuilder(
            animation: _time,
            builder: (context, child) => Positioned.fromRect(
              rect: posterRect(size).translate(0, (1 - easeOut(segment(_time.value, 1.2, 2.6))) * 40),
              child: Opacity(opacity: .25 + .75 * curtainOpening(_time.value), child: child),
            ),
            child: _TopShowPoster(path: r.topShowPosterPath, title: topShow),
          ),
          Positioned.fill(child: CustomPaint(painter: ScenePainter(time: _time, draw: drawCurtains))),
          Positioned(
            left: 24,
            right: 24,
            bottom: 28 + MediaQuery.paddingOf(context).bottom,
            child: _Reveal(
              time: _time,
              at: 2.7,
              child: Column(
                children: [
                  Text(topShow, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: _heading),
                  const SizedBox(height: 8),
                  Text(
                    tr('recap.topShow').replaceAll('{n}', _count(r.topShowEpisodeCount, 'recap.episode', 'recap.episodes')),
                    textAlign: TextAlign.center,
                    style: _body,
                  ),
                ],
              ),
            ),
          ),
        ],
      ));
    }

    if (r.moviesWatched > 0) {
      final films = r.moviesWatched;
      TicketPile pileFor(Size size) {
        final pile = _pile;
        if (pile != null && pile.size == size && pile.films == films) return pile;
        return _pile = TicketPile(size: size, films: films);
      }

      final falling = tickets(
        pile: pileFor,
        title: tr('recap.ticket'),
        subtitle: tr('recap.ticketSeat'),
        year: '${r.year}',
      );
      scenes.add(_Scene(
        duration: 7.5,
        dark: true,
        draw: drawTicketRays,
        layers: (context, size) => [
          _top(
            context,
            _Counter(
              time: _time,
              size: size,
              color: Colors.black,
              text: (t) => _number(pileFor(size).filmsAt(t)),
              caption: (_) => tr(films > 1 ? 'recap.films' : 'recap.film'),
            ),
            null,
          ),
          Positioned.fill(child: CustomPaint(painter: ScenePainter(time: _time, draw: falling))),
        ],
      ));
    }

    final credits = _credits();
    scenes.add(_Scene(
      // The longer the list, the longer it rolls, within reason.
      duration: (7 + credits.length * .42).clamp(9, 20).toDouble(),
      draw: (canvas, size, t) => canvas.drawRect(Offset.zero & size, fill(AppColors.background)),
      layers: (context, size) => [
        Positioned.fill(
          child: ClipRect(
            child: CustomSingleChildLayout(
              delegate: _RollDelegate(time: _time, duration: _scenes[_index].duration, still: _still == true),
              child: Column(mainAxisSize: MainAxisSize.min, children: credits),
            ),
          ),
        ),
        // Names fade out before reaching the buttons.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 110 + MediaQuery.paddingOf(context).top,
          child: const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.background, AppColors.background, Color(0x000D0D0D)],
                stops: [0, .5, 1],
              ),
            ),
          ),
        ),
      ],
    ));

    scenes.add(_Scene(
      duration: 5,
      draw: drawSofaAtDusk,
      layers: (context, size) => [
        Positioned(
          left: 24,
          right: 24,
          top: 64 + MediaQuery.paddingOf(context).top,
          child: _Reveal(
            time: _time,
            at: .4,
            child: Column(
              children: [
                Text(tr('recap.posterTitle'), textAlign: TextAlign.center, style: _heading),
                Text('${r.year}', style: _huge(min(size.width * .27, 120))),
              ],
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
          child: _Reveal(
            time: _time,
            at: 1,
            child: Column(
              children: [
                Row(
                  children: [
                    if (r.episodesWatched > 0)
                      _Figure(_number(r.episodesWatched), tr(r.episodesWatched > 1 ? 'recap.episodes' : 'recap.episode')),
                    if (r.moviesWatched > 0)
                      _Figure(_number(r.moviesWatched), tr(r.moviesWatched > 1 ? 'recap.films' : 'recap.film')),
                    if (hours >= 1) _Figure('${_number(hours)}\u00A0h', tr('recap.screenHours')),
                  ],
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _replay,
                  style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
                  child: Text(tr('recap.replay')),
                ),
              ],
            ),
          ),
        ),
      ],
    ));
    return scenes;
  }

  static int _hoursAt(double t, int hours) => (hours * easeInOut(segment(t, .3, daysSceneRun))).round();

  List<Widget> _credits() {
    final r = widget.recap;
    final tr = context.tr;
    Widget role(String text) => Padding(
          padding: const EdgeInsets.only(top: 40, bottom: 8),
          child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary, fontSize: 15, fontWeight: FontWeight.w500)),
        );
    Widget name(String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 24),
          child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w700, height: 1.25)),
        );
    List<Widget> names(List<String> all, int limit) => [
          for (final title in all.take(all.length == limit + 1 ? limit + 1 : limit)) name(title),
          if (all.length > limit + 1) name(tr('recap.creditsMore').replaceAll('{n}', '${all.length - limit}')),
        ];
    return [
      if (r.showTitles.isNotEmpty) ...[role(tr('recap.creditsShows')), ...names(r.showTitles, 14)],
      if (r.movieTitles.isNotEmpty) ...[role(tr('recap.creditsMovies')), ...names(r.movieTitles, 10)],
      if (r.showsCompleted > 0) ...[role(tr('recap.creditsCompleted')), name('${r.showsCompleted}')],
      if (r.rewatchedTitles.isNotEmpty) ...[role(tr('recap.creditsRewatched')), ...names(r.rewatchedTitles, 6)],
      if (r.itemsAdded > 0) ...[
        role(tr('recap.creditsAdded')),
        name(_count(r.itemsAdded, 'recap.title', 'recap.titles')),
      ],
      if (widget.viewer.isNotEmpty) ...[role(tr('recap.creditsDirector')), name(widget.viewer)],
      const SizedBox(height: 40),
    ];
  }

  /// The big figure at the top of a scene, with an optional line under it.
  Widget _top(BuildContext context, Widget figure, Widget? line) => Positioned(
        left: 24,
        right: 24,
        top: 56 + MediaQuery.paddingOf(context).top,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            figure,
            if (line != null) Padding(padding: const EdgeInsets.only(top: 12), child: line),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final scene = _scenes[_index];
    final last = _index == _scenes.length - 1;
    final tapZones = Positioned.fill(
      child: Row(
        children: [
          Expanded(child: _tapZone('recap.previous', _previous)),
          Expanded(flex: 2, child: _tapZone('recap.next', _next)),
        ],
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): _next,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): _previous,
        const SingleActivator(LogicalKeyboardKey.space): _togglePlay,
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
      },
      child: Focus(
        autofocus: true,
        child: AnimatedBuilder(
          // The film leader is light, and turns dark halfway through.
          animation: _time,
          builder: (context, child) {
            final ink = scene.dark || (_index == 0 && _time.value < leaderCount) ? Colors.black : Colors.white;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: ink == Colors.black ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
              child: Stack(
                children: [
                  Positioned.fill(child: child!),
                  Positioned(
                    top: 8 + MediaQuery.paddingOf(context).top,
                    left: 12,
                    right: 12,
                    child: _progress(ink),
                  ),
                  Positioned(
                    top: 14 + MediaQuery.paddingOf(context).top,
                    right: 4,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_still != true && !last)
                          IconButton(
                            icon: Icon(_playing ? Icons.pause : Icons.play_arrow, color: ink),
                            tooltip: context.tr(_playing ? 'recap.pause' : 'recap.play'),
                            onPressed: _togglePlay,
                          ),
                        IconButton(
                          icon: Icon(Icons.close, color: ink),
                          tooltip: context.tr('recap.close'),
                          onPressed: widget.onClose,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.15,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.biggest;
                return Stack(
                  // A new scene starts from fresh widgets, not from the
                  // previous one's.
                  key: ValueKey(_index),
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(painter: ScenePainter(time: _time, draw: scene.draw)),
                      ),
                    ),
                    // The lettering doesn't catch taps meant for the scene,
                    // except on the last one, which has a button.
                    if (last) tapZones,
                    ...?scene.layers?.call(context, size),
                    if (!last) tapZones,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _tapZone(String name, VoidCallback onTap) => Semantics(
        button: true,
        label: context.tr(name),
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: const SizedBox.expand()),
      );

  Widget _progress(Color ink) => Row(
        children: [
          for (var i = 0; i < _scenes.length; i++)
            Expanded(
              child: Container(
                height: 3,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(color: ink.withValues(alpha: .25), borderRadius: BorderRadius.circular(2)),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: i < _index ? 1 : (i > _index ? 0 : (_time.value / _scenes[i].duration).clamp(0.0, 1.0)),
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(2)),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
        ],
      );
}

const _heading = TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, height: 1.2, letterSpacing: -.2);
const _body = TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w500, height: 1.4);

TextStyle _huge(double size) => TextStyle(
      color: Colors.white,
      fontSize: size,
      fontWeight: FontWeight.w800,
      height: 1.05,
      letterSpacing: -size * .035,
    );

/// Fades in and rises a little once the scene reaches [at].
class _Reveal extends StatelessWidget {
  final ValueNotifier<double> time;
  final double at;
  final Widget child;

  const _Reveal({required this.time, required this.at, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: time,
      builder: (context, child) {
        final k = easeOut((time.value - at) / .6);
        return Opacity(opacity: k, child: Transform.translate(offset: Offset(0, (1 - k) * 14), child: child));
      },
      child: child,
    );
  }
}

/// A figure that counts up with the scene, and its unit underneath.
class _Counter extends StatelessWidget {
  final ValueNotifier<double> time;
  final Size size;
  final Color color;
  final String Function(double t) text;
  final String? Function(double t) caption;

  const _Counter({
    required this.time,
    required this.size,
    required this.text,
    required this.caption,
    this.color = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: time,
      builder: (context, _) {
        final under = caption(time.value);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text(time.value),
                maxLines: 1,
                style: _huge(min(size.width * .19, 84)).copyWith(color: color),
              ),
            ),
            if (under != null) Text(under, style: _heading.copyWith(color: color)),
          ],
        );
      },
    );
  }
}

class _Figure extends StatelessWidget {
  final String value;
  final String unit;

  const _Figure(this.value, this.unit);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, maxLines: 1, style: _huge(28)),
          ),
          const SizedBox(height: 2),
          Text(unit, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

class _TopShowPoster extends StatelessWidget {
  final String? path;
  final String title;

  const _TopShowPoster({required this.path, required this.title});

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      color: AppColors.surfaceVariant,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: Text(title, textAlign: TextAlign.center, style: _heading),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.all(Radius.circular(10)),
        boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 18, offset: Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: path == null
            ? fallback
            : CachedNetworkImage(
                imageUrl: '${TmdbConfig.imageBaseUrlLarge}$path',
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

/// Rolls the credits from below the screen to above it.
class _RollDelegate extends SingleChildLayoutDelegate {
  final ValueNotifier<double> time;
  final double duration;
  final bool still;

  _RollDelegate({required this.time, required this.duration, required this.still}) : super(relayout: time);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(minWidth: constraints.maxWidth, maxWidth: constraints.maxWidth);

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    if (still) return Offset(0, max(56, (size.height - childSize.height) / 2));
    return Offset(0, size.height - (size.height + childSize.height) * time.value / duration);
  }

  @override
  bool shouldRelayout(_RollDelegate oldDelegate) => oldDelegate.duration != duration || oldDelegate.still != still;
}
