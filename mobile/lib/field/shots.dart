import 'dart:math' as math;

import 'package:flutter_scene/scene.dart' show PerspectiveCamera;
import 'package:vector_math/vector_math.dart';

import 'stage.dart';
import 'terrain.dart';

typedef P3 = (double, double, double);
Vector3 at(P3 p) => Vector3(p.$1, p.$2, p.$3);

/// The web's `SHOTS`. [kp] is how far a shot pulls back on a tall screen; [narrow] reframes it there.
class Shot {
  const Shot(this.eye, this.look, this.fov, {this.kp = 1.7, this.narrow, this.narrowLook, this.narrowFov});
  final P3 eye, look;
  final P3? narrow, narrowLook;
  final double? narrowFov;
  final double fov, kp;
}

const shots = {
  'corner': Shot(
    (-11.0, 2.4, 14.8),
    (-14.8, 1.6, 6.8),
    50,
    kp: 1,
    narrow: (-14.1, 2.4, 16.5),
    narrowLook: (-14.9, 1.75, 7.0),
    narrowFov: 58,
  ),
  'board': Shot(
    (-14.9, 1.62, 7.75),
    (-17.05, 1.3, 8.75),
    46,
    kp: 1,
    narrow: (-13.4, 1.75, 8.0),
    narrowLook: (-17.05, 1.28, 8.9),
  ),
  'manual': Shot((-15.6, 1.45, 11.3), (-16.5, 0.62, 10.3), 46, kp: 1),
  'war': Shot(
    (-13.5, 1.68, 17.6),
    (-13.2, 0.82, 20.3),
    60,
    kp: 1,
    narrow: (-13.45, 1.72, 17.6),
    narrowLook: (-13.25, 0.72, 20.0),
    narrowFov: 63,
  ),
  'map': Shot(
    (-13.4, 2.15, 18.0),
    (-13.4, 0.8, 20.2),
    52,
    kp: 1,
    narrow: (-13.4, 2.2, 17.8),
    narrowLook: (-13.4, 0.8, 20.2),
    narrowFov: 62,
  ),
  'signals': Shot(
    (-17.4, 1.62, 14.35),
    (-18.75, 1.3, 17.4),
    58,
    kp: 1,
    narrow: (-17.6, 1.66, 14.1),
    narrowLook: (-18.6, 1.35, 17.4),
    narrowFov: 60,
  ),
  'radio': Shot(
    (-9.6, 1.9, 22.4),
    (-9.6, 1.0, 26.6),
    52,
    kp: 1,
    narrow: (-9.6, 2.1, 21.9),
    narrowLook: (-9.6, 1.0, 26.4),
  ),
  'front': Shot(
    (0, 2.1, -7.4),
    (0, 1.3, -16.8),
    42,
    kp: 1,
    narrow: (0, 2.5, -1.6),
    narrowLook: (0, 1.4, -16.8),
  ),
  'home': Shot((0, 4.4, 17.2), (0, 1.1, -5), 40, kp: 1.35),
  'deploy': Shot((0, 2.9, 15.4), (0, 1.05, 9.6), 38, kp: 1.4),
  'supply': Shot((0, 4.4, 2.6), (0, 4.4, -7), 44, kp: 1.3),
  'launch': Shot((8.8, 2.3, 11.2), (2.6, 3.2, -6), 42),
  'enemyFront': Shot((0.8, 3.1, -6.6), (0, 1.2, -18.5), 40),
  'incoming': Shot((8.4, 1.9, 2.8), (-1, 7, -13), 50, kp: 1),
  'underFire': Shot((7.6, 2.3, 1.4), (-0.8, 1.1, 6.2), 46, kp: 1.25),
  'reveal': Shot((0, 3.2, -9.5), (0, 2.2, -21.5), 40),
  'mine': Shot((0, 3.3, 16.2), (0, 1.5, 9), 40),
  'far': Shot((0, 6.5, 26), (0, 3.5, -12), 42),
  'surrender': Shot(
    (3.4, 1.8, 12.4),
    (-0.9, 2.1, -7),
    36,
    kp: 1.5,
    narrow: (1.6, 1.8, 12.4),
    narrowLook: (-1.5, 2.1, -7),
  ),
  'surrenderHigh': Shot(
    (3, 3.3, 14.4),
    (-0.6, 2.4, -9),
    34,
    kp: 1.5,
    narrow: (1.4, 3.3, 14.4),
    narrowLook: (-1.3, 2.4, -9),
  ),
  'victory': Shot((2.8, 3, 13.5), (0.4, 0.9, -17), 31, kp: 1.4),
  'victoryHigh': Shot((2.4, 3.9, 15.2), (0.4, 1.1, -17), 30, kp: 1.4),
  'stalemate': Shot((-1.5, 3.8, 15.5), (0, 1.6, -8), 40, kp: 1.45),
};

/// The trench walks between places, both ways round.
const _routes = <String, List<P3>>{
  'corner>war': [(-12.7, 2.5, 13.8), (-13.6, 1.95, 14.9), (-13.42, 1.45, 16.95)],
  'corner>map': [(-12.7, 2.5, 13.8), (-13.6, 1.95, 14.9), (-13.42, 1.45, 16.95)],
  'corner>signals': [(-12.7, 2.5, 14), (-14.2, 1.9, 14.1), (-15.4, 1.7, 14.1), (-16.7, 1.45, 14.3)],
  'corner>radio': [(-12.6, 2.9, 15.4), (-10.4, 2.8, 17), (-9.7, 2.5, 20.2)],
  'corner>board': [(-13.5, 2.2, 11)],
  'corner>front': [(-12.1, 2.9, 7.4), (-7, 3.5, -3.5), (-1.8, 2.7, -8.2)],
  'war>front': [
    (-13.42, 1.45, 16.95),
    (-13.5, 1.95, 13.6),
    (-12.2, 2.9, 7.6),
    (-7, 3.5, -3.5),
    (-1.8, 2.7, -8.2),
  ],
  'war>signals': [(-13.42, 1.45, 16.95), (-13.9, 1.8, 14.7), (-15.4, 1.7, 14.1), (-16.7, 1.45, 14.3)],
};
const _places = {'corner', 'board', 'manual', 'war', 'map', 'signals', 'radio', 'front'};
const _over = <String, List<P3>>{
  'corner': [(-6, 3.8, 13)],
  'signals': [(-16.7, 1.45, 14.3), (-15.4, 1.7, 14.1), (-13.6, 2.2, 13.8), (-10, 3.3, 12.6), (-5, 3.9, 12.2)],
  'radio': [(-9.7, 2.4, 20.2), (-9.4, 3, 16.8), (-6, 3.8, 13)],
  'war': [(-13.42, 1.45, 16.95), (-13.4, 2.2, 14), (-10.6, 3.2, 12), (-5, 3.9, 12)],
  'map': [(-13.42, 1.45, 16.95), (-13.4, 2.2, 14), (-10.6, 3.2, 12), (-5, 3.9, 12)],
  'board': [(-13.8, 2.2, 9.6), (-11, 3.1, 10.8), (-5, 3.9, 11.6)],
};

List<P3> routeBetween(String from, String to) {
  if (_routes['$from>$to'] case final r?) return r;
  if (_routes['$to>$from'] case final r?) return r.reversed.toList();
  final a = _places.contains(from), b = _places.contains(to);
  if (a && !b) return _over[from] ?? const [];
  if (!a && b) return (_over[to] ?? const <P3>[]).reversed.toList();
  return const [];
}

class Pose {
  Pose(this.pos, this.yaw, this.pitch, this.fov);
  factory Pose.toward(Vector3 pos, Vector3 look, double fov) {
    final d = look - pos;
    return Pose(pos, math.atan2(-d.x, -d.z), math.atan2(d.y, math.sqrt(d.x * d.x + d.z * d.z)), fov);
  }
  Vector3 pos;
  double yaw, pitch, fov;
}

double _wrap(double a) => a - 2 * math.pi * (a / (2 * math.pi)).round();

/// Holds the camera's plan and a spring that follows it, so moves cut short keep their weight.
class CameraRig {
  CameraRig(this._time);
  final Timeline _time;

  Pose plan = Pose.toward(at(shots['corner']!.eye), at(shots['corner']!.look), 50);
  late Pose _now = Pose(plan.pos.clone(), plan.yaw, plan.pitch, plan.fov);
  final Vector3 _vel = Vector3.zero();
  final _rate = [0.0, 0.0, 0.0];
  String name = 'corner';
  double aspect = 0.5, calm = 1, _shake = 0, _clock = 0, sway = 0;
  Vector3 Function()? follow;

  /// The part of the screen, from 0 to 1, that a console covers at the bottom and at the right.
  double coverBottom = 0, coverRight = 0;
  double _bottom = 0, _right = 0;
  double lean = 0;
  int _move = 0;

  Pose framed(String key) {
    final s = shots[key]!;
    final tall = aspect < 0.9;
    final k = switch (aspect) {
      < 0.62 => s.kp,
      < 0.9 => 1 + (s.kp - 1) * 0.6,
      < 1.25 => 1 + (s.kp - 1) * 0.23,
      _ => 1.0,
    };
    final look = at(tall ? s.narrowLook ?? s.look : s.look);
    final off = at(tall ? s.narrow ?? s.eye : s.eye) - look;
    final pos = look + Vector3(off.x * k, off.y * (1 + (k - 1) * 0.35), off.z * k);
    pos.y = math.max(pos.y, groundHeight(pos.x, pos.z) + 1.3);
    return Pose.toward(pos, look, (tall ? s.narrowFov ?? s.fov : s.fov) + (tall ? 8 : 0));
  }

  void cutTo(String key) {
    name = key;
    _move++;
    follow = null;
    plan = framed(key);
    _snap();
  }

  void _snap() {
    _now = Pose(plan.pos.clone(), plan.yaw, plan.pitch, plan.fov);
    _vel.setZero();
    _rate.fillRange(0, 3, 0);
  }

  /// Keeps the framing right when the window changes shape.
  void resize(double value) {
    if ((value - aspect).abs() < 0.001) return;
    aspect = value;
    if (follow == null) plan = framed(name);
  }

  Future<void> shot(String key, double seconds, {List<P3> via = const [], bool walk = false}) {
    name = key;
    return moveTo(framed(key), seconds, via: via, walk: walk);
  }

  Future<void> travel(String key) {
    if (key == name) return Future.value();
    final via = routeBetween(name, key);
    var length = 0.0;
    var last = plan.pos;
    for (final p in [...via.map(at), framed(key).pos]) {
      length += (p - last).length;
      last = p;
    }
    return shot(key, (0.9 + 0.42 * math.sqrt(length)).clamp(1.2, 3.4), via: via, walk: true);
  }

  Future<void> moveTo(Pose to, double seconds, {List<P3> via = const [], bool walk = false}) async {
    final move = ++_move;
    follow = null;
    if (seconds * calm < 0.05) {
      plan = to;
      _snap();
      return;
    }
    final from = Pose(_now.pos.clone(), _now.yaw, _now.pitch, _now.fov);
    final points = [from.pos, for (final p in via) at(p), to.pos];
    final turn = _wrap(to.yaw - from.yaw);
    await _time.tween(seconds, (t) {
      if (move != _move) return;
      final u = Ease.inOut(t), k = Ease.inOut(clamp01(t / 0.92));
      final pos = _along(points, u);
      var yaw = from.yaw + turn * k;
      if (walk && points.length > 2) {
        final way = _along(points, math.min(1, u + 0.12)) - pos;
        if (way.length2 > 0.001) {
          final off = _wrap(math.atan2(-way.x, -way.z) - yaw);
          yaw += math.sin(off) * smooth(0, 0.3, t) * (1 - smooth(0.5, 0.95, t)) * 0.5 * (1 + math.cos(off));
        }
      }
      plan = Pose(pos, yaw, lerp(from.pitch, to.pitch, k), lerp(from.fov, to.fov, u));
    });
  }

  static Vector3 _along(List<Vector3> p, double u) {
    if (p.length == 2) return p[0] + (p[1] - p[0]) * u;
    final lengths = [for (var i = 1; i < p.length; i++) (p[i] - p[i - 1]).length];
    var d = u * lengths.fold(0.0, (a, b) => a + b);
    var i = 0;
    while (i < lengths.length - 1 && d > lengths[i]) {
      d -= lengths[i++];
    }
    final t = lengths[i] == 0 ? 0.0 : clamp01(d / lengths[i]);
    final p1 = p[i], p2 = p[i + 1];
    final m1 = i > 0 ? (p2 - p[i - 1]) * (lengths[i] / (lengths[i] + lengths[i - 1])) : p2 - p1;
    final m2 = i < p.length - 2 ? (p[i + 2] - p1) * (lengths[i] / (lengths[i] + lengths[i + 1])) : p2 - p1;
    final t2 = t * t, t3 = t2 * t;
    return p1 * (2 * t3 - 3 * t2 + 1) + m1 * (t3 - 2 * t2 + t) + p2 * (-2 * t3 + 3 * t2) + m2 * (t3 - t2);
  }

  void shake(double amount) {
    if (calm > 0) _shake = math.min(1.2, math.max(_shake, amount));
  }

  void tick(double dt) {
    if (dt <= 0) return;
    _clock += dt;
    if (follow case final target?) {
      final to = Pose.toward(plan.pos, target(), plan.fov);
      plan
        ..yaw += _wrap(to.yaw - plan.yaw) * (1 - math.exp(-dt * 7))
        ..pitch += (to.pitch - plan.pitch) * (1 - math.exp(-dt * 7));
    }
    const w = 11.0;
    final step = math.min(dt, 0.05);
    double spring(double x, double to, int i) {
      final a = w * w * (to - x) - 2 * w * _rate[i];
      _rate[i] += a * step;
      return x + _rate[i] * step;
    }

    final pull = (plan.pos - _now.pos) * (w * w) - _vel * (2 * w);
    _vel.addScaled(pull, step);
    _now.pos = _now.pos + _vel * step;
    final yaw = _now.yaw + _wrap(plan.yaw - _now.yaw);
    _now.yaw = spring(_now.yaw, yaw, 0);
    _now.pitch = spring(_now.pitch, plan.pitch, 1);
    _now.fov = spring(_now.fov, plan.fov, 2);
    _shake *= math.exp(-dt * 5.5);
    _bottom = damp(_bottom, coverBottom, 5, dt);
    _right = damp(_right, coverRight, 5, dt);
  }

  PerspectiveCamera camera() {
    final t = _clock, s = _shake * _shake * 0.22 * calm;
    final drift = sway > 0 ? 0.0 : 0.012 * calm;
    final yaw =
        _now.yaw +
        math.sin(t * 0.5) * drift +
        math.sin(t * 47) * s * 0.25 +
        math.sin(t * 1.7) * sway +
        lean * 0.02 * calm;
    final pitch =
        _now.pitch +
        math.sin(t * 0.37) * drift * 0.6 +
        math.sin(t * 39 + 1) * s * 0.25 +
        math.cos(t * 1.3) * sway;
    // Looking a little lower or further right moves the subject into the part of the screen left clear.
    final half = radians(_now.fov / 2);
    final p = pitch - math.atan(math.tan(half) * _bottom);
    final y = yaw - math.atan(math.tan(half) * aspect * _right);
    final dir = Vector3(-math.sin(y) * math.cos(p), math.sin(p), -math.cos(y) * math.cos(p));
    final eye = _now.pos + Vector3(math.sin(t * 53) * s * 0.4, math.sin(t * 61) * s * 0.4, 0);
    return PerspectiveCamera(
      fovRadiansY: radians(_now.fov),
      position: eye,
      target: eye + dir * 10,
      fovNear: 0.2,
      fovFar: 700,
    );
  }
}
