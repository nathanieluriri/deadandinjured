import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import 'palette.dart';
import 'terrain.dart';

final _rng = math.Random();
double rnd(double a, double b) => a + _rng.nextDouble() * (b - a);
Vector3 _ball(double r) {
  final v = Vector3(rnd(-1, 1), rnd(-1, 1), rnd(-1, 1));
  if (v.length2 < 1e-6) return Vector3.zero();
  return v..scaleTo(r * math.pow(_rng.nextDouble(), 1 / 3));
}

extension on Vector3 {
  void scaleTo(double length) {
    normalize();
    scale(length);
  }
}

class _P {
  Vector3 pos = Vector3.zero(), vel = Vector3.zero(), c0 = Vector3.zero(), c1 = Vector3.zero();
  double grav = 0,
      drag = 0,
      s0 = 1,
      s1 = 1,
      a0 = 1,
      a1 = 0,
      life = 1,
      spin = 0,
      rot = 0,
      age = 0,
      floor = -1e9;
}

class _Sprites {
  _Sprites(Scene scene, TextureSource texture, this.capacity, {bool additive = false})
    : _geo = BillboardGeometry(capacity: capacity) {
    final mat = SpriteMaterial(colorTexture: texture);
    if (additive) mat.blending = MaterialBlending.additive;
    scene.add(Node(mesh: Mesh(_geo, mat)));
    _geo.commit(0);
  }
  final int capacity;
  final BillboardGeometry _geo;
  final List<_P> _live = [];
  final _color = Vector4.zero();

  void spawn(
    Vector3 pos, {
    Vector3? vel,
    required Vector3 c0,
    Vector3? c1,
    double grav = 0,
    double drag = 0,
    double s0 = 1,
    double s1 = 1,
    double a0 = 1,
    double a1 = 0,
    double life = 1,
    double spin = 0,
    double delay = 0,
    double floor = -1e9,
  }) {
    if (_live.length >= capacity) _live.removeAt(0);
    _live.add(
      _P()
        ..pos = pos.clone()
        ..vel = vel?.clone() ?? Vector3.zero()
        ..c0 = c0
        ..c1 = c1 ?? c0
        ..grav = grav
        ..drag = drag
        ..s0 = s0
        ..s1 = s1
        ..a0 = a0
        ..a1 = a1
        ..life = life
        ..spin = spin
        ..rot = rnd(0, 6.28)
        ..floor = floor
        ..age = -delay,
    );
  }

  void clear() => _live.clear();

  void update(double dt) {
    _live.removeWhere((p) {
      p.age += dt;
      return p.age >= p.life;
    });
    var n = 0;
    for (final p in _live) {
      if (p.age < 0) continue;
      p.vel.y -= p.grav * dt;
      p.vel.scale(math.exp(-p.drag * dt));
      p.pos.addScaled(p.vel, dt);
      if (p.pos.y < p.floor) {
        p.pos.y = p.floor;
        p.vel.setValues(p.vel.x * 0.4, p.vel.y.abs() * 0.25, p.vel.z * 0.4);
      }
      p.rot += p.spin * dt;
      final t = p.age / p.life, e = 1 - (1 - t) * (1 - t);
      final size = p.s0 + (p.s1 - p.s0) * e;
      _color.setValues(
        p.c0.x + (p.c1.x - p.c0.x) * t,
        p.c0.y + (p.c1.y - p.c0.y) * t,
        p.c0.z + (p.c1.z - p.c0.z) * t,
        (p.a0 + (p.a1 - p.a0) * t) * math.min(1, p.age * 30),
      );
      _geo.setInstance(n++, center: p.pos, width: size, height: size, rotation: p.rot, color: _color);
    }
    _geo.commit(n);
  }
}

TextureSource _paint(double Function(double x, double y) alpha) {
  const size = 64;
  final px = Uint8List(size * size * 4);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final i = (y * size + x) * 4;
      px.fillRange(i, i + 3, 255);
      px[i + 3] = (alpha((x + 0.5) / size * 2 - 1, (y + 0.5) / size * 2 - 1).clamp(0, 1) * 255).round();
    }
  }
  return Texture2D.fromPixels(px, size, size);
}

double Function(double, double) _puff() {
  final r = math.Random(4);
  final blobs = [
    for (var i = 0; i < 14; i++)
      ((r.nextDouble() - 0.5) * 0.8, (r.nextDouble() - 0.5) * 0.8, 0.28 + r.nextDouble() * 0.4),
  ];
  return (x, y) {
    var a = 0.0;
    for (final (bx, by, br) in blobs) {
      final d = math.sqrt((x - bx) * (x - bx) + (y - by) * (y - by)) / br;
      if (d < 1) a += (1 - a) * 0.5 * (1 - d);
    }
    return a;
  };
}

/// Fire, smoke, dirt and flashes, ported from the web's `fx.js`.
class Fx {
  Fx(Scene scene)
    : _fire = _Sprites(
        scene,
        _paint((x, y) => math.pow(math.max(0, 1 - math.sqrt(x * x + y * y)), 1.6).toDouble()),
        420,
        additive: true,
      ),
      _smoke = _Sprites(scene, _paint(_puff()), 380),
      _bits = _Sprites(scene, _paint((x, y) => x.abs() + y.abs() < 0.86 ? 1 : 0), 180) {
    _lamp = Node(name: 'flash')..addComponent(PointLightComponent(_light));
    scene.add(_lamp);
  }

  final _Sprites _fire, _smoke, _bits;
  final _light = PointLight(color: linear(0xffb070), intensity: 0, range: 26);
  late final Node _lamp;
  final Map<Side, double> _screens = {};
  Vector3? _held;
  double _heldPower = 0;

  static final _hot = linear(0xffe9c4),
      _hot2 = linear(0xff8a30),
      _flame = linear(0xffc98a),
      _ember = linear(0xc03a14);
  static final _spark = linear(0xfff0c0), _spark2 = linear(0xff7a20);
  static final _soot = linear(0x2e2723),
      _soot2 = linear(0x5a504a),
      _dust = linear(0x6b5a45),
      _dust2 = linear(0x8a7a66);
  static final _pale = linear(0x9b958e), _pale2 = linear(0xc2bcb4), _white = linear(0xffffff);

  void flash(Vector3 at, double power, [Vector3? color]) {
    _light.color = color ?? linear(0xffb070);
    _lamp.position = at + Vector3(0, 1.5, 0);
    _light.intensity = math.max(_light.intensity, 38 * power);
  }

  /// Keeps the lamp burning at a flare until it is let go with a null place.
  void hold(Vector3? at, [Vector3? color]) {
    _held = at;
    _heldPower = at == null ? 0 : 26;
    if (color != null) _light.color = color;
  }

  void glint(Vector3 at) {
    for (final d in const [0.0, 0.5]) {
      _fire.spawn(at, c0: _white, c1: linear(0xfff2c0), s0: 0.2, s1: 1.1, life: 0.3, delay: d);
    }
  }

  void shutter(Vector3 at, Vector3 ground) {
    _fire.spawn(at, c0: _white, c1: linear(0xfff4d8), s0: 2.5, s1: 6, life: 0.22);
    flash(ground, 0.6);
  }

  void explode(Vector3 at, {double size = 1, bool air = false, int? chips}) {
    flash(at, size);
    _fire.spawn(at, c0: _hot, c1: _hot2, s0: 1.6 * size, s1: 3 * size, a0: 0.85, life: 0.14);
    for (var i = 0; i < 10 * size + 4; i++) {
      _fire.spawn(
        at + _ball(0.45 * size),
        vel: _ball(3.8 * size) + Vector3(0, air ? 0 : 2, 0),
        c0: _flame,
        c1: _ember,
        drag: 3.4,
        s0: rnd(0.6, 1.1) * size,
        s1: rnd(1.4, 2.3) * size,
        a0: 0.75,
        life: rnd(0.3, 0.55),
        spin: rnd(-2, 2),
      );
    }
    for (var i = 0; i < 14; i++) {
      _fire.spawn(
        at,
        vel: _ball(1)..scaleTo(rnd(6, 13) * math.sqrt(size)),
        c0: _spark,
        c1: _spark2,
        grav: 9,
        drag: 0.8,
        s0: rnd(0.12, 0.2),
        s1: 0.05,
        a1: 0.4,
        life: rnd(0.4, 0.95),
      );
    }
    for (var i = 0; i < 7 * size + 3; i++) {
      _smoke.spawn(
        at + _ball(0.7 * size),
        vel: Vector3(rnd(-1, 1), rnd(1, 2.4), rnd(-1, 1))..scale(size),
        c0: _soot,
        c1: _soot2,
        drag: 1.2,
        s0: rnd(0.9, 1.4) * size,
        s1: rnd(2.6, 3.8) * size,
        a0: 0.62,
        life: rnd(1.4, 2.4),
        spin: rnd(-0.4, 0.4),
        delay: rnd(0.02, 0.12),
      );
    }
    if (!air) spray(at, (14 * size).round(), 0x3a2e22, speed: 6 * math.sqrt(size));
    if (chips != null) spray(at + Vector3(0, 0.8, 0), 10, chips, speed: 5, scale: 0.7);
  }

  void spray(Vector3 at, int n, int hex, {double speed = 6, double scale = 1}) {
    final c = linear(hex);
    for (var i = 0; i < n; i++) {
      final v = Vector3(rnd(-1, 1), rnd(0.6, 1.4), rnd(-1, 1))..scaleTo(rnd(0.5, 1) * speed);
      final size = rnd(0.1, 0.24) * scale;
      _bits.spawn(
        at + Vector3(rnd(-0.3, 0.3), 0.1, rnd(-0.3, 0.3)),
        vel: v,
        c0: c * rnd(0.5, 1),
        grav: 13,
        s0: size,
        s1: size,
        a1: 1,
        life: rnd(1.2, 2.2),
        spin: rnd(-12, 12),
        floor: groundHeight(at.x, at.z) + size * 0.4,
      );
    }
  }

  void dust(Vector3 at, {int n = 6, double size = 1}) {
    for (var i = 0; i < n; i++) {
      _smoke.spawn(
        at + Vector3(rnd(-0.5, 0.5), 0.1, rnd(-0.5, 0.5)),
        vel: Vector3(rnd(-1.2, 1.2), rnd(0.2, 0.8), rnd(-1.2, 1.2)),
        c0: _dust,
        c1: _dust2,
        drag: 2,
        s0: 0.6 * size,
        s1: rnd(1.6, 2.4) * size,
        a0: 0.55,
        life: rnd(0.9, 1.6),
      );
    }
  }

  void muzzle(Vector3 at, Vector3 dir) {
    _fire.spawn(at + dir * 0.3, c0: linear(0xfff4d0), c1: linear(0xff8a2a), s0: 1.5, s1: 2.4, life: 0.12);
    for (var i = 0; i < 6; i++) {
      _smoke.spawn(
        at + dir * (0.4 + i * 0.15),
        vel: dir * rnd(2, 5) + Vector3(rnd(-0.5, 0.5), rnd(0.3, 1), rnd(-0.5, 0.5)),
        c0: linear(0x8f8479),
        c1: linear(0xb5aca2),
        drag: 2.4,
        s0: 0.5,
        s1: rnd(1.6, 2.6),
        a0: 0.6,
        life: rnd(1.2, 2),
      );
    }
    flash(at, 0.5);
  }

  void trail(Vector3 at) {
    _fire.spawn(at, c0: linear(0xffc070), c1: linear(0xff5a10), s0: 0.5, s1: 0.15, a0: 0.9, life: 0.25);
    _smoke.spawn(
      at + _ball(0.1),
      vel: Vector3(0, 0.3, 0),
      c0: linear(0x7a6e64),
      c1: linear(0xa39a90),
      s0: 0.35,
      s1: rnd(1, 1.5),
      a0: 0.45,
      life: rnd(0.9, 1.4),
      drag: 1,
    );
  }

  void flare(Vector3 at, Vector3 color) {
    _fire.spawn(at, c0: color, s0: 2.4, s1: 0.6, life: 0.18);
    _smoke.spawn(
      at,
      vel: Vector3(0, 0.4, 0),
      c0: linear(0x8a8078),
      c1: linear(0xb0a89e),
      s0: 0.3,
      s1: 1.2,
      a0: 0.35,
      life: 1.6,
      drag: 1,
    );
  }

  void screen(Side side, bool on) {
    if (!on) {
      _screens.remove(side);
    } else if (!_screens.containsKey(side)) {
      _screens[side] = 0;
      for (var i = 0; i < 26; i++) {
        _billow(side, 3);
      }
    }
  }

  void _billow(Side side, double push) => _smoke.spawn(
    Vector3(rnd(-5.5, 5.5), rnd(0.2, 1.6), side.z + rnd(-1.8, 1.8)),
    vel: Vector3(rnd(-0.4, 0.4), rnd(0.05, 0.3), rnd(-0.3, 0.3))..scale(push),
    c0: _pale,
    c1: _pale2,
    drag: 0.9,
    s0: rnd(1.6, 2.4),
    s1: rnd(4.5, 6.5),
    a0: 0.85,
    life: rnd(3.4, 5),
    spin: rnd(-0.2, 0.2),
  );

  void clear() {
    _screens.clear();
    _held = null;
    for (final s in [_fire, _smoke, _bits]) {
      s.clear();
    }
  }

  void update(double dt) {
    for (final side in [..._screens.keys]) {
      var acc = _screens[side]! + dt;
      while (acc > 0.09) {
        acc -= 0.09;
        _billow(side, 1);
      }
      _screens[side] = acc;
    }
    if (_held case final at?) {
      _lamp.position = at;
      _light.intensity = _heldPower * rnd(0.75, 1);
    } else {
      _light.intensity *= math.exp(-dt * 9);
    }
    for (final s in [_fire, _smoke, _bits]) {
      s.update(dt);
    }
  }
}
