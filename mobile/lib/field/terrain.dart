import 'dart:math' as math;

import 'stage.dart';

double _hash(int x, int z) {
  final h = math.sin(x * 127.1 + z * 311.7) * 43758.5453;
  return h - h.floorToDouble();
}

double _noise(double x, double z) {
  final xi = x.floor(), zi = z.floor();
  final xf = x - xi, zf = z - zi;
  final u = xf * xf * (3 - 2 * xf), v = zf * zf * (3 - 2 * zf);
  final a = _hash(xi, zi), b = _hash(xi + 1, zi), c = _hash(xi, zi + 1), d = _hash(xi + 1, zi + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}

double _fbm(double x, double z) {
  var s = 0.0, a = 0.5, f = 1.0;
  for (var i = 0; i < 4; i++) {
    s += a * _noise(x * f, z * f);
    f *= 2.03;
    a *= 0.5;
  }
  return s;
}

const _rear = [
  (6.0, -13.0), (8.0, -11.75), (10.0, -10.5), (12.0, -9.5), (14.0, -8.75), (16.0, -8.5), (18.0, -8.0), //
  (20.0, -7.5), (22.0, -7.0), (24.0, -6.75), (26.0, -6.25), (28.0, -5.75), (30.0, -5.25),
];

double _rearEdge(double z) {
  if (z <= _rear.first.$1) return _rear.first.$2;
  for (var i = 1; i < _rear.length; i++) {
    final (z1, x1) = _rear[i];
    if (z <= z1) {
      final (z0, x0) = _rear[i - 1];
      return x0 + (x1 - x0) * (z - z0) / (z1 - z0);
    }
  }
  return _rear.last.$2;
}

double _levelled(double x, double z) {
  if (x > -5 || z < 4 || z > 36) return 0;
  final e = _rearEdge(z);
  return (1 - smooth(e - 3, e, x)) * (1 - smooth(-24, -28, x)) * smooth(4, 6.5, z) * (1 - smooth(30, 36, z));
}

/// The height of the ground the web game models in `palette.js`.
double groundHeight(double x, double z) {
  final ax = x.abs();
  var h = (_fbm(x * 0.07 + 3.1, z * 0.07 - 1.7) - 0.5) * 1.3;
  h += smooth(10, 36, ax) * (4 + _fbm(x * 0.035 + 9, z * 0.035) * 14);
  h += smooth(16, 44, z) * 5 * _fbm(x * 0.05, z * 0.05 + 4);
  h += smooth(-28, -70, z) * (3 + 9 * _fbm(x * 0.04 + 2, z * 0.04));
  for (final (sz, dir) in const [(6.0, 1.0), (-18.0, -1.0)]) {
    final dz = z - sz;
    h *= 1 - (1 - smooth(7.5, 10.5, ax)) * (1 - smooth(3.2, 6, dz.abs()));
    h -= (1 - smooth(0.5, 1.15, (z - sz - dir * 2.5).abs())) * (1 - smooth(7.5, 8.6, ax)) * 1.25;
  }
  return h * (1 - _levelled(x, z));
}
