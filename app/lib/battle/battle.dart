import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'book.dart';
import 'fx.dart';

const _clay = [0xe8e0d2, 0xc4492f];
const _z = [6.0, -18.0];
const _dir = [1.0, -1.0];
const _x = [-3.0, -1.0, 1.0, 3.0];

class Soldier {
  Soldier(this.side, this.i) : phase = i * 0.41 + side * 0.23;

  final int side, i;
  final double phase;
  Act act = Act.idle;
  double t = 0;

  double get x => _x[i];

  void play(Act next) {
    act = next;
    t = 0;
  }
}

class _Shell {
  int digit = 0;
  bool up = false;
  double t = 0, life = 1;
  double x0 = 0, y0 = 0, z0 = 0, x1 = 0, y1 = 0, z1 = 0, x2 = 0, y2 = 0, z2 = 0;
  double x = 0, y = 0, z = 0, puff = 0;

  void fly(double dt) {
    t = math.min(1, t + dt / life);
    final a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t;
    x = a * x0 + b * x1 + c * x2;
    y = a * y0 + b * y1 + c * y2;
    z = a * z0 + b * z1 + c * z2;
  }
}

enum Hit { dead, injured, miss }

/// Four volleys that show between them every way a soldier can be hit.
const _plans = [
  (code: [7, 2, 0, 5], hits: [Hit.dead, Hit.injured, Hit.dead, Hit.miss]),
  (code: [3, 9, 1, 8], hits: [Hit.injured, Hit.miss, Hit.dead, Hit.injured]),
  (code: [6, 4, 2, 1], hits: [Hit.dead, Hit.dead, Hit.miss, Hit.dead]),
  (code: [8, 0, 5, 3], hits: [Hit.miss, Hit.injured, Hit.injured, Hit.dead]),
];

/// The battle, moved on by the clock: our volley, then theirs, over and over.
class Battle extends ChangeNotifier {
  Battle(this.book, {int seed = 7}) : fx = Fx(seed), _rnd = math.Random(seed) {
    show('home');
  }

  final Book book;
  final Fx fx;
  final math.Random _rnd;

  late final men = [
    for (var side = 0; side < 2; side++) [for (var i = 0; i < 4; i++) Soldier(side, i)],
  ];
  final _shells = List.generate(4, (_) => _Shell());
  final _due = <(double, VoidCallback)>[];

  late Shot shot;
  bool smoked = false;

  /// Volleys played to the end.
  int volleys = 0;

  /// What the last volley did, while it is on the screen.
  String? stamp;
  double stampT = 0;

  double _now = 0, _shotT = 0, _shake = 0, _gunRaise = -1, _gunFire = -1, _slow = 0;
  double cutFlash = 0;

  void _after(double s, VoidCallback run) {
    final at = _now + s;
    var i = _due.length;
    while (i > 0 && _due[i - 1].$1 > at) {
      i--;
    }
    _due.insert(i, (at, run));
  }

  void show(String name) {
    shot = book.shots[name]!;
    _shotT = 0;
    _gunRaise = _gunFire = -1;
  }

  void _cut(String name) {
    show(name);
    cutFlash = 1;
  }

  void _shakeBy(double a) => _shake = math.min(1.2, math.max(_shake, a));

  void reset() {
    _due.clear();
    fx.clear();
    for (final s in _shells) {
      s.up = false;
    }
    for (final squad in men) {
      for (final s in squad) {
        s.play(Act.idle);
      }
    }
    stamp = null;
    _shake = _slow = cutFlash = 0;
    show('home');
  }

  /// Plays our volley and theirs, then does it again, until [reset].
  void begin({required bool smoke, required int times}) {
    reset();
    volleys = 0;
    smoked = smoke;
    fx.times = times;
    _after(0.4, () => _volley(0));
  }

  void _volley(int from) {
    final to = 1 - from;
    final plan = _plans[(volleys + from) % _plans.length];
    final front = from == 0 ? 'enemyFront' : 'homeFront';
    fx.clear();
    for (final squad in men) {
      for (final s in squad) {
        s.play(Act.idle);
      }
    }
    if (smoked) {
      fx.screen(_z[to] - _dir[to] * 1.4);
    }
    for (final s in men[from]) {
      s.play(Act.raise);
    }

    var fire = 0.65;
    if (from == 0) {
      _after(0.35, () {
        _cut('launch');
        _gunRaise = 0;
        for (final s in men[0]) {
          s.play(Act.raise);
        }
      });
      fire = 1.0;
    }
    var last = 0.0;
    final spread = [-3.2, -1.1, 1.1, 3.2]..shuffle(_rnd);
    for (var i = 0; i < 4; i++) {
      final life = 1.55 + i * 0.03;
      _after(fire + i * 0.19, () => _launch(from, i, plan.code[i], spread[i], life));
      last = fire + i * 0.19 + life;
    }
    if (from == 0) {
      _after(fire + 1.15, () => _cut(front));
    } else {
      _after(fire + 0.55, () => _cut('sky'));
      _after(fire + 1.35, () => _cut(front));
    }

    final order = [0, 1, 2, 3]..shuffle(_rnd);
    var slowed = false;
    var at = last;
    for (var i = 0; i < 4; i++) {
      at += 0.12 + _rnd.nextDouble() * 0.1;
      final man = men[to][order[i]], hit = plan.hits[i];
      final slow = hit == Hit.dead && !slowed;
      slowed = slowed || slow;
      _after(at, () => _land(man, hit, slow));
    }
    final dead = plan.hits.where((h) => h == Hit.dead).length;
    final injured = plan.hits.where((h) => h == Hit.injured).length;
    _after(at + 0.7, () {
      stamp = '$dead DEAD  $injured INJURED';
      stampT = 0;
    });
    _after(at + 2.3, () {
      stamp = null;
      volleys++;
      _cut('home');
      _volley(to);
    });
  }

  void _launch(int from, int i, int digit, double x, double life) {
    final m = book.muzzles[from], to = 1 - from;
    _gunRaise = -1;
    _gunFire = 0;
    fx.muzzle(m);
    if (from == 0) _shakeBy(0.3);
    final s = _shells[i]
      ..up = true
      ..digit = digit
      ..t = 0
      ..life = life
      ..puff = 0
      ..x0 = m[0]
      ..y0 = m[1]
      ..z0 = m[2]
      ..x2 = x + fx.between(-0.4, 0.4)
      ..y2 = fx.between(3.4, 4.3)
      ..z2 = _z[to] + fx.between(-0.6, 0.6);
    s
      ..x1 = (s.x0 + s.x2) / 2
      ..y1 = (s.y0 + s.y2) / 2 + 11 + fx.between(-1, 1.5)
      ..z1 = (s.z0 + s.z2) / 2;
  }

  void _burst(_Shell s) {
    s.up = false;
    fx.explode(s.x2, s.y2, s.z2, 0.75, air: true);
    _shakeBy(s.z2 < 0 ? 0.3 : 0.6);
  }

  void _land(Soldier man, Hit hit, bool slow) {
    final x = man.x, z = _z[man.side], dir = _dir[man.side];
    switch (hit) {
      case Hit.dead:
        if (slow) _slow = 0.85;
        fx.explode(x + fx.between(-0.3, 0.3), 0, z + dir * 0.4, 0.75, chips: _clay[man.side]);
        man.play(Act.death);
        _shakeBy(man.side == 1 ? 0.55 : 0.85);
        _after(0.8, () => fx.dust(x, 0, z + dir * 1.6, 7, 1.1));
      case Hit.injured:
        fx.explode(x + fx.between(-1, 1), 0, z - dir * 1.1, 0.45);
        man.play(Act.wound);
        _shakeBy(0.35);
      case Hit.miss:
        fx.explode(x + fx.between(-1.4, 1.4), 0, z - dir * fx.between(2.5, 5), 0.55);
        man.play(Act.duck);
    }
  }

  /// Moves everything on by [real] seconds and has it drawn.
  void step(double real) {
    var dt = math.min(real, 0.1);
    if (_slow > 0) {
      // Half a second at a third of the speed, then a short climb back to full.
      final speed = _slow > 0.35 ? 0.33 : 1 - 0.67 * _slow / 0.35;
      _slow -= dt;
      dt *= speed;
    }
    _now += dt;
    while (_due.isNotEmpty && _due.first.$1 <= _now) {
      _due.removeAt(0).$2();
    }
    _shotT += dt;
    stampT += dt;
    cutFlash = math.max(0, cutFlash - real * 6);
    _shake *= math.exp(-dt * 5);
    if (_gunRaise >= 0) _gunRaise += dt;
    if (_gunFire >= 0) _gunFire += dt;
    for (final squad in men) {
      for (final s in squad) {
        s.t += dt;
      }
    }
    for (final s in _shells) {
      if (!s.up) continue;
      s.fly(dt);
      s.puff += dt;
      while (s.puff > 1 / 30) {
        s.puff -= 1 / 30;
        fx.trail(s.x, s.y, s.z);
      }
      if (s.t >= 1) _burst(s);
    }
    fx.step(dt);
    notifyListeners();
  }

  // ---- drawing -----------------------------------------------------------------------------

  /// How far in the camera has crept, and how far it is off its mark.
  double get zoom => 1 + 0.02 * (1 - math.exp(-_shotT * 0.8)) + 0.05 * math.exp(-_shotT * 14);

  Offset get sway {
    final t = _now, k = shot.lens.focal / 20;
    final sx = (math.sin(t * 31.1) + math.sin(t * 17.3)) * 0.5 * _shake * 0.35;
    final sy = (math.sin(t * 27.7) + math.sin(t * 13.9)) * 0.5 * _shake * 0.35;
    final x = (math.sin(t * 0.37) * 0.09 + sx) * 0.5 * k;
    final y = (math.sin(t * 0.51) * 0.06 + sy) * 0.5 * k;
    return Offset(-x.clamp(-book.mx, book.mx), y.clamp(-book.my, book.my));
  }

  void fill(Batch solid, Batch bright) {
    solid.n = bright.n = 0;
    final shot = this.shot;
    fx.drawCraters(shot, solid);
    for (final squad in shot.squads) {
      for (final man in men[squad.side]) {
        _man(shot, squad, man, solid);
      }
      final cover = squad.cover;
      if (cover != null) solid.put(shot, cover[0], cover[1].toDouble(), cover[2].toDouble(), 1);
    }
    final gun = shot.gun;
    if (gun != null) {
      final film = _gunFire >= 0 ? gun.fire : gun.raise;
      final at = _gunFire >= 0 ? _gunFire * 20 : math.max(0.0, _gunRaise) * 15;
      solid.put(shot, film[math.min(at.toInt(), film.length - 1)], gun.x, gun.y, 1);
    }
    fx.drawDirt(shot, solid);
    for (final s in _shells) {
      if (!s.up || !shot.lens.aim(s.x, s.y, s.z)) continue;
      final size = 0.55 + math.sin(s.t * math.pi) * 0.5;
      solid.put(shot, shot.digits[s.digit], shot.lens.x, shot.lens.y, size * shot.lens.per / shot.digitPer, -0.12);
    }
    fx.drawSmoke(shot, solid);
    fx.drawFire(shot, bright);
  }

  void _man(Shot shot, Squad squad, Soldier man, Batch into) {
    final look = squad.looks[man.i.isEven ? 0 : 1], spot = squad.spots[man.i];
    final scale = look.depth / spot[2];
    var clip = look.clips[man.act.index];
    var t = man.t;
    if (clip == null) {
      // A shot is filmed only with what can happen in it.
      if (man.act == Act.death) return;
      clip = look.clips[Act.idle.index] ?? look.clips[Act.raise.index]!;
    } else if (!clip.loop && t > clip.length) {
      if (man.act == Act.wound) {
        t -= clip.length;
        clip = look.clips[Act.hurt.index]!;
      } else if (man.act == Act.duck) {
        clip = look.clips[Act.idle.index]!;
      }
    }
    if (clip.loop) t += man.phase;
    final n = clip.frames.length, at = t * clip.fps;
    var k = at.toInt();
    var next = k + 1, part = at - k;
    if (clip.loop) {
      k %= n;
      next %= n;
    } else if (next >= n) {
      k = next = n - 1;
      part = 0;
    }
    final now = clip.frames[k], then = clip.frames[next], b = shot.boxes;
    // A body in the air is several pictures; each glides to where the next frame has it, so the
    // flight is smooth even though the poses are drawn twelve times a second.
    final glide = now.length > 1 && now.length == then.length;
    for (var p = 0; p < now.length; p++) {
      var dx = 0.0, dy = 0.0;
      if (glide && part > 0) {
        final i = now[p] * 6, j = then[p] * 6;
        dx = (b[j + 4] + b[j + 2] / 2 - b[i + 4] - b[i + 2] / 2) * part * scale;
        dy = (b[j + 5] + b[j + 3] / 2 - b[i + 5] - b[i + 3] / 2) * part * scale;
      }
      into.put(shot, now[p], spot[0] + dx, spot[1] + dy, scale);
    }
  }
}

class BattlePainter extends CustomPainter {
  BattlePainter(this.battle) : super(repaint: battle);

  final Battle battle;
  final _solid = Batch(1200), _bright = Batch(500);
  final _plain = Paint()..filterQuality = FilterQuality.low;
  final _light = Paint()
    ..filterQuality = FilterQuality.low
    ..blendMode = BlendMode.plus;
  final _wash = Paint();
  final _words = <String, TextPainter>{};

  @override
  void paint(Canvas canvas, Size size) {
    final b = battle, book = b.book, shot = b.shot;
    final fit = math.max(size.width / book.w, size.height / book.h) * b.zoom;
    final sway = b.sway;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(size.width / 2, size.height / 2)
      ..scale(fit)
      ..translate(sway.dx - book.w / 2, sway.dy - book.h / 2);
    canvas.drawImageRect(
      shot.plate,
      Rect.fromLTWH(0, 0, shot.plate.width.toDouble(), shot.plate.height.toDouble()),
      Rect.fromLTRB(-book.mx, -book.my, book.w + book.mx, book.h + book.my),
      _plain,
    );
    b.fill(_solid, _bright);
    _solid.draw(canvas, shot.sheet, _plain);
    _bright.draw(canvas, shot.sheet, _light);
    canvas.restore();
    if (b.cutFlash > 0) {
      canvas.drawRect(Offset.zero & size, _wash..color = Color.fromRGBO(255, 226, 180, 0.55 * b.cutFlash));
    }
    final stamp = b.stamp;
    if (stamp != null) _stamp(canvas, size, stamp, b.stampT);
  }

  void _stamp(Canvas canvas, Size size, String text, double t) {
    final words = _words[text] ??= TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Stencil',
          fontWeight: FontWeight.w700,
          fontSize: size.width * 0.085,
          color: const Color(0xFFFFE3B0),
          shadows: const [Shadow(offset: Offset(0, 2), color: Color(0xCC000000))],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final scale = 1 + 0.7 * math.exp(-t * 16);
    canvas
      ..save()
      ..translate(size.width / 2, size.height * 0.3)
      ..scale(scale);
    words.paint(canvas, Offset(-words.width / 2, -words.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(BattlePainter old) => old.battle != battle;
}
