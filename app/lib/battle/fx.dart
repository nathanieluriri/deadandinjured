import 'dart:math' as math;

import 'book.dart';

/// One spark, puff or clod.
class Dot {
  double x = 0, y = 0, z = 0, vx = 0, vy = 0, vz = 0;
  double age = 0, life = 1, delay = 0;
  double s0 = 1, s1 = 1, a0 = 1, a1 = 0;
  double turn = 0, spin = 0, drag = 0, fall = 0;
  int c0 = 0, c1 = 0;

  /// Which of the smoke pictures it uses: 0 is a single puff, 1 and 2 are banks.
  int look = 0;
}

/// A fixed crew of dots, so nothing is allocated while the battle runs. The oldest make room.
class Dots {
  Dots(int max) : _all = List.generate(max, (_) => Dot(), growable: false);

  final List<Dot> _all;
  int n = 0;

  Dot operator [](int i) => _all[i];

  Dot add(double x, double y, double z) {
    if (n == _all.length) {
      final oldest = _all[0];
      _all.setRange(0, n - 1, _all, 1);
      _all[--n] = oldest;
    }
    return _all[n++]
      ..x = x
      ..y = y
      ..z = z
      ..vx = 0
      ..vy = 0
      ..vz = 0
      ..age = 0
      ..delay = 0
      ..a1 = 0
      ..turn = 0
      ..spin = 0
      ..drag = 0
      ..fall = 0
      ..look = 0;
  }

  void step(double dt, {bool lands = false}) {
    var keep = 0;
    for (var k = 0; k < n; k++) {
      final d = _all[k];
      if (d.delay > 0) {
        d.delay -= dt;
      } else {
        d.age += dt;
        if (d.age >= d.life) continue;
        d.vy -= d.fall * dt;
        if (d.drag > 0) {
          final slow = math.exp(-d.drag * dt);
          d.vx *= slow;
          d.vy *= slow;
          d.vz *= slow;
        }
        d.x += d.vx * dt;
        d.y += d.vy * dt;
        d.z += d.vz * dt;
        d.turn += d.spin * dt;
        if (lands && d.y < 0.05 && d.vy < 0) {
          d.y = 0.05;
          if (d.vy < -2.5) {
            d.vy *= -0.3;
            d.vx *= 0.5;
            d.vz *= 0.5;
            d.spin *= 0.5;
          } else {
            d.vx = d.vy = d.vz = d.fall = d.spin = 0;
          }
        }
      }
      _all[k] = _all[keep];
      _all[keep++] = d;
    }
    n = keep;
  }
}

int _mix(int a, int b, double t, double alpha) {
  final k = (t * 256).toInt(), i = 256 - k;
  final r = ((a >> 16 & 255) * i + (b >> 16 & 255) * k) >> 8;
  final g = ((a >> 8 & 255) * i + (b >> 8 & 255) * k) >> 8;
  final l = ((a & 255) * i + (b & 255) * k) >> 8;
  return (alpha * 255).toInt() << 24 | r << 16 | g << 8 | l;
}

int shade(int c, double k) {
  int part(int shift) => ((c >> shift & 255) * k).round().clamp(0, 255) << shift;
  return part(16) | part(8) | part(0);
}

/// The web game's explosions, with its own numbers, drawn from the shot's sheet.
class Fx {
  Fx([int seed = 7]) : _rnd = math.Random(seed);

  final math.Random _rnd;
  final fire = Dots(480), smoke = Dots(420), dirt = Dots(180);

  /// Craters, as x, z and size.
  final List<List<double>> craters = [];

  /// How many of everything: 2 doubles the battle for the hardest part of the test.
  int times = 1;

  double _flash = 0, _fx = 0, _fy = 0, _fz = 0;
  final List<double> _screens = [];
  final List<double> _screenDue = [];

  double between(double a, double b) => a + _rnd.nextDouble() * (b - a);

  void clear() {
    fire.n = smoke.n = dirt.n = 0;
    craters.clear();
    _screens.clear();
    _screenDue.clear();
    _flash = 0;
  }

  void _light(double x, double y, double z, double power) {
    if (power < _flash) return;
    _flash = power;
    _fx = x;
    _fy = y + 1;
    _fz = z;
  }

  // Points a dot in a random direction, spread evenly through a ball of the given speed.
  void _burst(Dot d, double speed, {bool shell = false}) {
    final up = between(-1, 1), a = between(0, 2 * math.pi);
    final r = math.sqrt(1 - up * up);
    final v = shell ? speed : speed * math.pow(_rnd.nextDouble(), 1 / 3);
    d.vx += r * math.cos(a) * v;
    d.vy += up * v;
    d.vz += r * math.sin(a) * v;
  }

  void explode(double x, double y, double z, double size, {bool air = false, int? chips}) {
    _light(x, y, z, size);
    fire.add(x, y, z)
      ..s0 = 1.6 * size
      ..s1 = 3 * size
      ..c0 = 0xffe9c4
      ..c1 = 0xff8a30
      ..a0 = 0.85
      ..life = 0.14;
    for (var i = 0; i < (10 * size + 4) * times; i++) {
      final d = fire.add(x + between(-0.35, 0.35) * size, y + between(-0.35, 0.35) * size, z)
        ..vy = air ? 0 : 2
        ..drag = 3.4
        ..s0 = between(0.6, 1.1) * size
        ..s1 = between(1.4, 2.3) * size
        ..c0 = 0xffc98a
        ..c1 = 0xc03a14
        ..a0 = 0.75
        ..life = between(0.3, 0.55);
      _burst(d, 3.8 * size);
    }
    for (var i = 0; i < 18 * times; i++) {
      final d = fire.add(x, y, z)
        ..fall = 9
        ..drag = 0.8
        ..s0 = between(0.12, 0.2)
        ..s1 = 0.05
        ..c0 = 0xfff0c0
        ..c1 = 0xff7a20
        ..a0 = 1
        ..a1 = 0.4
        ..life = between(0.4, 0.95);
      _burst(d, between(6, 13) * math.sqrt(size), shell: true);
    }
    for (var i = 0; i < (7 * size + 3) * times; i++) {
      smoke.add(x + between(-0.5, 0.5) * size, y + between(-0.5, 0.5) * size, z)
        ..vx = between(-1, 1) * size
        ..vy = between(1, 2.4) * size
        ..vz = between(-1, 1) * size
        ..drag = 1.2
        ..s0 = between(0.9, 1.4) * size
        ..s1 = between(2.6, 3.8) * size
        ..c0 = 0x2e2723
        ..c1 = 0x5a504a
        ..a0 = 0.62
        ..life = between(1.4, 2.4)
        ..turn = between(0, 6.28)
        ..spin = between(-0.4, 0.4)
        ..delay = between(0.02, 0.12);
    }
    if (!air) {
      _spray(x, y, z, (14 * size).round() * times, 0x3a2e22, 6 * math.sqrt(size), 1);
      craters.add([x, z, between(1, 1.35) * size]);
      if (craters.length > 16) craters.removeAt(0);
    }
    if (chips != null) _spray(x, y + 0.8, z, 10 * times, chips, 5, 0.7);
  }

  void _spray(double x, double y, double z, int n, int color, double speed, double scale) {
    for (var i = 0; i < n; i++) {
      final a = between(0, 6.28), lean = between(0.2, 1), v = between(0.5, 1) * speed;
      final size = between(0.5, 1.5) * scale * 0.2;
      final tint = shade(color, between(0.7, 1.2));
      dirt.add(x + between(-0.3, 0.3), y + 0.1, z + between(-0.3, 0.3))
        ..vx = math.cos(a) * lean * v
        ..vy = v
        ..vz = math.sin(a) * lean * v
        ..fall = 16
        ..s0 = size
        ..s1 = size
        ..c0 = tint
        ..c1 = tint
        ..a0 = 1
        ..a1 = 1
        ..turn = a
        ..spin = between(-12, 12)
        ..life = 4.5;
    }
  }

  void dust(double x, double y, double z, int n, double size) {
    for (var i = 0; i < n * times; i++) {
      smoke.add(x + between(-0.5, 0.5), y + 0.1, z + between(-0.5, 0.5))
        ..vx = between(-1.2, 1.2)
        ..vy = between(0.2, 0.8)
        ..vz = between(-1.2, 1.2)
        ..drag = 2
        ..s0 = 0.6 * size
        ..s1 = between(1.6, 2.4) * size
        ..c0 = 0x6b5a45
        ..c1 = 0x8a7a66
        ..a0 = 0.55
        ..turn = between(0, 6.28)
        ..life = between(0.9, 1.6);
    }
  }

  void muzzle(List<double> m) {
    final x = m[0], y = m[1], z = m[2], dx = m[3], dy = m[4], dz = m[5];
    fire.add(x + dx * 0.3, y + dy * 0.3, z + dz * 0.3)
      ..s0 = 1.5
      ..s1 = 2.4
      ..c0 = 0xfff4d0
      ..c1 = 0xff8a2a
      ..a0 = 1
      ..life = 0.12;
    for (var i = 0; i < 6 * times; i++) {
      final far = 0.4 + (i % 6) * 0.15, v = between(2, 5);
      smoke.add(x + dx * far, y + dy * far, z + dz * far)
        ..vx = dx * v + between(-0.5, 0.5)
        ..vy = dy * v + between(0.3, 1)
        ..vz = dz * v + between(-0.5, 0.5)
        ..drag = 2.4
        ..s0 = 0.5
        ..s1 = between(1.6, 2.6)
        ..c0 = 0x8f8479
        ..c1 = 0xb5aca2
        ..a0 = 0.6
        ..turn = between(0, 6.28)
        ..life = between(1.2, 2);
    }
    _light(x, y, z, 0.5);
  }

  void trail(double x, double y, double z) {
    fire.add(x, y, z)
      ..s0 = 0.45
      ..s1 = 0.15
      ..c0 = 0xffc070
      ..c1 = 0xff5a10
      ..a0 = 0.9
      ..life = 0.25;
    smoke.add(x, y, z)
      ..vy = 0.3
      ..drag = 1
      ..s0 = 0.35
      ..s1 = between(1, 1.5)
      ..c0 = 0x7a6e64
      ..c1 = 0xa39a90
      ..a0 = 0.45
      ..turn = between(0, 6.28)
      ..life = between(0.9, 1.4);
  }

  /// A smoke screen in front of a squad at this depth, kept up until [clear]. The web game lays
  /// some fifty puffs over each other; a few ready-made banks look the same and cost a fifth.
  void screen(double z) {
    _screens.add(z);
    _screenDue.add(0);
    for (var i = 0; i < 9 * times; i++) {
      _bank(z, i / 9 * 11 % 11 - 5.5, true);
    }
  }

  void _bank(double z, double x, bool burst) {
    final k = burst ? 3 : 1;
    smoke.add(x, between(0.6, 1.8), z + between(-1.2, 1.2))
      ..vx = between(-0.4, 0.4) * k
      ..vy = between(0.05, 0.25)
      ..drag = 0.9
      ..s0 = between(3, 4)
      ..s1 = between(6, 8)
      ..c0 = 0x9b958e
      ..c1 = 0xc2bcb4
      ..a0 = 0.9
      ..turn = between(-0.3, 0.3)
      ..spin = between(-0.1, 0.1)
      ..look = 1 + _rnd.nextInt(2)
      ..life = between(3.4, 5);
  }

  void step(double dt) {
    fire.step(dt);
    smoke.step(dt);
    dirt.step(dt, lands: true);
    _flash *= math.exp(-dt * 11);
    if (_flash < 0.01) _flash = 0;
    for (var i = 0; i < _screens.length; i++) {
      _screenDue[i] += dt;
      while (_screenDue[i] > 0.45 / times) {
        _screenDue[i] -= 0.45 / times;
        _bank(_screens[i], between(-5.5, 5.5), false);
      }
    }
  }

  void drawCraters(Shot shot, Batch into) {
    final sprite = shot.crater;
    if (sprite == null) return;
    for (final c in craters) {
      if (shot.lens.aim(c[0], 0.03, c[1])) {
        into.put(shot, sprite, shot.lens.x, shot.lens.y, c[2] * shot.lens.per / shot.craterPer);
      }
    }
  }

  void _draw(Shot shot, Batch into, Dots dots, int plain, {bool adds = false}) {
    for (var i = 0; i < dots.n; i++) {
      final d = dots[i];
      if (d.delay > 0 || !shot.lens.aim(d.x, d.y, d.z)) continue;
      final t = d.age / d.life;
      var alpha = (d.a0 + (d.a1 - d.a0) * t) * math.min(1, d.age * 30);
      // The web adds light up before it is made fit for a screen, and a phone after.
      if (adds) alpha = math.pow(alpha, 1 / 2.2) as double;
      if (alpha < 0.004) continue;
      final sprite = d.look == 0 ? plain : shot.bank[d.look - 1];
      final size = d.s0 + (d.s1 - d.s0) * (1 - (1 - t) * (1 - t));
      into.put(shot, sprite, shot.lens.x, shot.lens.y, size * shot.lens.per / shot.boxes[sprite * 6 + 2], d.turn, _mix(d.c0, d.c1, t, alpha));
    }
  }

  void drawDirt(Shot shot, Batch into) => _draw(shot, into, dirt, shot.chip);

  void drawSmoke(Shot shot, Batch into) => _draw(shot, into, smoke, shot.puff);

  void drawFire(Shot shot, Batch into) {
    _draw(shot, into, fire, shot.glow, adds: true);
    if (_flash > 0 && shot.lens.aim(_fx, _fy, _fz)) {
      final size = 14 * shot.lens.per / shot.boxes[shot.light * 6 + 2];
      final alpha = math.min(0.6, 0.55 * math.sqrt(_flash));
      into.put(shot, shot.light, shot.lens.x, shot.lens.y, size, 0, _mix(0xff9a50, 0xff9a50, 0, alpha));
    }
  }
}
