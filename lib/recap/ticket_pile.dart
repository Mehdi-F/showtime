import 'dart:math';
import 'dart:ui' show Size;

/// The cinema tickets of the yearly recap, falling and piling up for real:
/// each one rests on those below it. A small rigid-box solver (sequential
/// impulses, after Box2D Lite), stepped at a fixed rate so the same recap
/// always gives the same pile.
class TicketPile {
  static const _gravity = 2200.0;
  static const _dt = 1 / 120;
  static const _iterations = 12;
  static const _friction = .45;

  /// Beyond this the tickets get too small to read; each then stands for
  /// more than one film.
  static const maxTickets = 30;
  static const aspect = 2.18;

  final Size size;
  final int films;
  final int count;

  late double ticketWidth;
  double get ticketHeight => ticketWidth / aspect;

  /// When the last ticket is dropped, in seconds.
  late double lastDrop;

  final List<Ticket> tickets = [];
  final List<_Drop> _queue = [];
  late List<_Box> _walls;
  Map<int, _Pair> _pairs = {};
  double _time = 0;
  int _nextDrop = 0;

  TicketPile({required this.size, required this.films}) : count = films.clamp(0, maxTickets) {
    _prepare();
    // Played once in advance, to know how each ticket ends up.
    moveTo(lastDrop + 3);
    _landsUpsideDown = [for (final t in tickets) cos(t.angle) < 0];
    landings.sort((a, b) => a.at.compareTo(b.at));
    _restart();
  }

  late final List<bool> _landsUpsideDown;

  /// When each ticket first touches the floor or another one, and how fast it
  /// was falling: what the sound goes by.
  final List<({double at, double speed})> landings = [];
  final Set<int> _landed = {};

  /// Whether to draw a ticket turned around from the start, so that it lands
  /// the right way up.
  bool isTurned(Ticket ticket) => _landsUpsideDown[ticket.index];

  void _prepare() {
    final w = size.width, h = size.height;
    // Two or three layers deep, so tickets overlap like paper instead of
    // stacking like bricks; those of one layer never go through each other.
    final layers = count < 5 ? 1 : (count < 11 ? 2 : 3);
    final perLayer = max(1, (count / layers).ceil());
    ticketWidth = sqrt(.31 * w * h / perLayer * aspect).clamp(74.0, 158.0);
    const thickness = 60.0;
    _walls = [
      _Box(w / 2, h + thickness / 2, 0, w + 4 * thickness, thickness, 0),
      _Box(-thickness / 2, -h / 2, 0, thickness, 4 * h, 0),
      _Box(w + thickness / 2, -h / 2, 0, thickness, 4 * h, 0),
    ];
    final gap = count == 0 ? 0.0 : min(.3, 3.4 / count);
    lastDrop = .25 + max(0, count - 1) * gap;
    final random = Random(5);
    for (var i = 0; i < count; i++) {
      // Golden-ratio steps: spread over the whole width, never twice in a
      // row in the same place, so no side is left empty.
      final u = (.5 + i * .6180339887) % 1;
      _queue.add(_Drop(
        at: .25 + i * gap,
        x: ticketWidth * .55 + u * (w - ticketWidth * 1.1),
        angle: (random.nextDouble() - .5) * .9,
        spin: (random.nextDouble() - .5) * 2.6,
        vx: (random.nextDouble() - .5) * 50,
        layer: i % layers,
      ));
    }
  }

  /// How many films the tickets fallen at [t] stand for.
  int filmsAt(double t) {
    if (count == 0) return 0;
    final fallen = _queue.where((d) => d.at + .28 <= t).length;
    return (films * fallen / count).round();
  }

  void _restart() {
    tickets.clear();
    _pairs = {};
    _time = 0;
    _nextDrop = 0;
  }

  /// Moves the pile to [t] seconds after the start (going back replays it).
  void moveTo(double t) {
    if (t < _time - _dt) _restart();
    while (_time + _dt <= t) {
      _step();
    }
  }

  void _step() {
    _time += _dt;
    while (_nextDrop < _queue.length && _queue[_nextDrop].at <= _time) {
      final d = _queue[_nextDrop];
      tickets.add(Ticket._(_nextDrop, d.layer, d.x, -ticketWidth * .6, d.angle, ticketWidth, ticketHeight)
        ..w = d.spin
        ..vx = d.vx
        ..vy = 260);
      _nextDrop++;
    }

    final pairs = <int, _Pair>{};
    void test(_Box a, _Box b, int key) {
      final contacts = _collide(a, b);
      if (contacts.isEmpty) return;
      if (a != _walls[1] && a != _walls[2]) {
        for (final box in [a, b]) {
          if (box is Ticket && _landed.add(box.index)) landings.add((at: _time, speed: box.vy.abs()));
        }
      }
      final old = _pairs[key];
      if (old != null) {
        for (final c in contacts) {
          for (final o in old.contacts) {
            if (o.id == c.id) {
              c.pn = o.pn;
              c.pt = o.pt;
            }
          }
        }
      }
      pairs[key] = _Pair(a, b, contacts);
    }

    final reach = sqrt(ticketWidth * ticketWidth + ticketHeight * ticketHeight);
    for (var j = 0; j < tickets.length; j++) {
      final b = tickets[j];
      for (var i = 0; i < 3; i++) {
        test(_walls[i], b, i * 1000 + j);
      }
      for (var i = 0; i < j; i++) {
        final a = tickets[i];
        if (a.layer != b.layer || (a.x - b.x).abs() > reach || (a.y - b.y).abs() > reach) continue;
        test(a, b, (i + 3) * 1000 + j);
      }
    }
    _pairs = pairs;

    // Paper doesn't stand on its edge: a slight pull towards lying flat,
    // until the pile is done.
    final late = _time > lastDrop + 1.2;
    final flop = late ? 0.0 : 30.0;
    final calm = late ? .985 : 1.0;
    for (final b in tickets) {
      b.vy += _gravity * _dt;
      b.w = (b.w - flop * sin(2 * b.angle) * _dt) * .99 * calm;
      b.vx *= calm;
    }

    for (final p in pairs.values) {
      for (final c in p.contacts) {
        c.prepare(p.a, p.b, _dt);
        _push(p.a, p.b, c, c.pn * c.nx + c.pt * c.ny, c.pn * c.ny - c.pt * c.nx);
      }
    }
    for (var k = 0; k < _iterations; k++) {
      for (final p in pairs.values) {
        final a = p.a, b = p.b;
        for (final c in p.contacts) {
          final r1x = c.x - a.x, r1y = c.y - a.y, r2x = c.x - b.x, r2y = c.y - b.y;
          final tx = c.ny, ty = -c.nx;
          var dvx = b.vx - b.w * r2y - a.vx + a.w * r1y;
          var dvy = b.vy + b.w * r2x - a.vy - a.w * r1x;
          final oldN = c.pn;
          c.pn = max(oldN + c.massN * (-(dvx * c.nx + dvy * c.ny) + max(c.bias, c.bounce)), 0);
          final dn = c.pn - oldN;
          _push(a, b, c, dn * c.nx, dn * c.ny);

          dvx = b.vx - b.w * r2y - a.vx + a.w * r1y;
          dvy = b.vy + b.w * r2x - a.vy - a.w * r1x;
          final oldT = c.pt;
          final limit = _friction * c.pn;
          c.pt = (oldT - c.massT * (dvx * tx + dvy * ty)).clamp(-limit, limit);
          final dt = c.pt - oldT;
          _push(a, b, c, dt * tx, dt * ty);
        }
      }
    }
    for (final b in tickets) {
      b.x += b.vx * _dt;
      b.y += b.vy * _dt;
      b.angle += b.w * _dt;
    }
  }

  static void _push(_Box a, _Box b, _Contact c, double ix, double iy) {
    a.vx -= a.invMass * ix;
    a.vy -= a.invMass * iy;
    a.w -= a.invInertia * ((c.x - a.x) * iy - (c.y - a.y) * ix);
    b.vx += b.invMass * ix;
    b.vy += b.invMass * iy;
    b.w += b.invInertia * ((c.x - b.x) * iy - (c.y - b.y) * ix);
  }

  /// Deepest overlap between two tickets of a layer, for the tests.
  double get deepestOverlap {
    var deepest = 0.0;
    for (var j = 0; j < tickets.length; j++) {
      for (var i = 0; i < j; i++) {
        if (tickets[i].layer != tickets[j].layer) continue;
        for (final c in _collide(tickets[i], tickets[j])) {
          deepest = max(deepest, -c.separation);
        }
      }
    }
    return deepest;
  }
}

class _Drop {
  final double at, x, angle, spin, vx;
  final int layer;

  _Drop({
    required this.at,
    required this.x,
    required this.angle,
    required this.spin,
    required this.vx,
    required this.layer,
  });
}

class _Box {
  double x, y, angle;
  final double halfWidth, halfHeight, invMass, invInertia;
  double vx = 0, vy = 0, w = 0;

  _Box(this.x, this.y, this.angle, double width, double height, double mass)
      : halfWidth = width / 2,
        halfHeight = height / 2,
        invMass = mass == 0 ? 0 : 1 / mass,
        invInertia = mass == 0 ? 0 : 12 / (mass * (width * width + height * height));
}

class Ticket extends _Box {
  final int index;
  final int layer;

  Ticket._(this.index, this.layer, double x, double y, double angle, double width, double height)
      : super(x, y, angle, width, height, 1);
}

class _Pair {
  final _Box a, b;
  final List<_Contact> contacts;

  _Pair(this.a, this.b, this.contacts);
}

class _Contact {
  /// Contact point, normal (from the first box to the second) and distance
  /// (negative when overlapping).
  final double x, y, nx, ny, separation;

  /// Which corner/edge touches, to carry impulses over to the next step.
  final int id;
  double pn = 0, pt = 0, massN = 0, massT = 0, bias = 0, bounce = 0;

  _Contact(this.x, this.y, this.nx, this.ny, this.separation, this.id);

  void prepare(_Box a, _Box b, double dt) {
    final r1x = x - a.x, r1y = y - a.y, r2x = x - b.x, r2y = y - b.y;
    final n1 = r1x * ny - r1y * nx, n2 = r2x * ny - r2y * nx;
    final t1 = -r1x * nx - r1y * ny, t2 = -r2x * nx - r2y * ny;
    final mass = a.invMass + b.invMass;
    massN = 1 / (mass + a.invInertia * n1 * n1 + b.invInertia * n2 * n2);
    massT = 1 / (mass + a.invInertia * t1 * t1 + b.invInertia * t2 * t2);
    bias = min(70, -.15 / dt * min(0, separation + .4));
    final vn = (b.vx - b.w * r2y - a.vx + a.w * r1y) * nx + (b.vy + b.w * r2x - a.vy - a.w * r1x) * ny;
    bounce = vn < -220 ? -.12 * vn : 0;
  }
}

typedef _ClipPoint = ({double x, double y, int id});

/// Contact points between two boxes: the least-overlapping face is the
/// reference, and the other box's facing edge is clipped against it.
List<_Contact> _collide(_Box a, _Box b) {
  final ca = cos(a.angle), sa = sin(a.angle), cb = cos(b.angle), sb = sin(b.angle);
  final dx = b.x - a.x, dy = b.y - a.y;
  final dax = ca * dx + sa * dy, day = -sa * dx + ca * dy;
  final dbx = cb * dx + sb * dy, dby = -sb * dx + cb * dy;
  final c00 = (ca * cb + sa * sb).abs(), c01 = (sa * cb - ca * sb).abs();
  final c10 = c01, c11 = c00;

  final faceAx = dax.abs() - a.halfWidth - (c00 * b.halfWidth + c01 * b.halfHeight);
  final faceAy = day.abs() - a.halfHeight - (c10 * b.halfWidth + c11 * b.halfHeight);
  if (faceAx > 0 || faceAy > 0) return const [];
  final faceBx = dbx.abs() - b.halfWidth - (c00 * a.halfWidth + c10 * a.halfHeight);
  final faceBy = dby.abs() - b.halfHeight - (c01 * a.halfWidth + c11 * a.halfHeight);
  if (faceBx > 0 || faceBy > 0) return const [];

  var axis = 0;
  var separation = faceAx;
  var nx = dax > 0 ? ca : -ca, ny = dax > 0 ? sa : -sa;
  bool better(double s, double half) => s > .95 * separation + .01 * half;
  if (better(faceAy, a.halfHeight)) {
    axis = 1;
    separation = faceAy;
    nx = day > 0 ? -sa : sa;
    ny = day > 0 ? ca : -ca;
  }
  if (better(faceBx, b.halfWidth)) {
    axis = 2;
    separation = faceBx;
    nx = dbx > 0 ? cb : -cb;
    ny = dbx > 0 ? sb : -sb;
  }
  if (better(faceBy, b.halfHeight)) {
    axis = 3;
    separation = faceBy;
    nx = dby > 0 ? -sb : sb;
    ny = dby > 0 ? cb : -cb;
  }

  final flip = axis > 1;
  final ref = flip ? b : a, inc = flip ? a : b;
  final cr = flip ? cb : ca, sr = flip ? sb : sa, ci = flip ? ca : cb, si = flip ? sa : sb;
  final fx = flip ? -nx : nx, fy = flip ? -ny : ny;
  final onX = axis.isEven;
  final front = ref.x * fx + ref.y * fy + (onX ? ref.halfWidth : ref.halfHeight);
  final tx = onX ? -sr : cr, ty = onX ? cr : sr;
  final side = ref.x * tx + ref.y * ty;
  final extent = onX ? ref.halfHeight : ref.halfWidth;

  _ClipPoint world(double lx, double ly, int id) =>
      (x: inc.x + ci * lx - si * ly, y: inc.y + si * lx + ci * ly, id: id);
  final lx = -(ci * fx + si * fy), ly = si * fx - ci * fy;
  List<_ClipPoint> points;
  if (lx.abs() > ly.abs()) {
    final s = lx > 0 ? inc.halfWidth : -inc.halfWidth;
    final e = lx > 0 ? 0 : 2;
    points = [world(s, -inc.halfHeight, e), world(s, inc.halfHeight, e + 1)];
  } else {
    final s = ly > 0 ? inc.halfHeight : -inc.halfHeight;
    final e = ly > 0 ? 4 : 6;
    points = [world(-inc.halfWidth, s, e), world(inc.halfWidth, s, e + 1)];
  }

  for (final (sign, offset, clip) in [(-1.0, extent - side, 1), (1.0, extent + side, 2)]) {
    final p = points[0], q = points[1];
    final d0 = sign * (tx * p.x + ty * p.y) - offset;
    final d1 = sign * (tx * q.x + ty * q.y) - offset;
    final kept = <_ClipPoint>[if (d0 <= 0) p, if (d1 <= 0) q];
    if (d0 * d1 < 0) {
      final k = d0 / (d0 - d1);
      kept.add((x: p.x + k * (q.x - p.x), y: p.y + k * (q.y - p.y), id: (d0 > 0 ? p.id : q.id) + 10 * clip));
    }
    if (kept.length < 2) return const [];
    points = kept;
  }

  return [
    for (final p in points)
      if (fx * p.x + fy * p.y - front case final s when s <= 0)
        _Contact(p.x - s * fx, p.y - s * fy, nx, ny, s, p.id + 100 * axis),
  ];
}
