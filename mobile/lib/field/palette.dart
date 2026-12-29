import 'dart:math' as math;

import 'package:vector_math/vector_math.dart';

/// Colours and places from `web/src/client/scene/palette.js`. The engine wants linear light.
double _linear(int c) {
  final v = c / 255;
  return v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
}

Vector3 linear(int hex) => Vector3(_linear(hex >> 16 & 255), _linear(hex >> 8 & 255), _linear(hex & 255));
Vector4 linear4(int hex, [double a = 1]) {
  final c = linear(hex);
  return Vector4(c.x, c.y, c.z, a);
}

abstract final class Sky {
  static final middle = linear(0x3d2138);
  static final horizon = linear(0xe07a48);
  static final sun = linear(0xffd6a4);
  static final fog = linear(0x74402f);
}

const skins = [0xc68e5a, 0x9c6a3e, 0xe2b384, 0x7a4d2b, 0xd09a66, 0x5e3b22, 0xb57f4f, 0xeec59a];

enum Side {
  me(6, 1, math.pi, 0xe8e0d2),
  opp(-18, -1, 0, 0xc4492f);

  const Side(this.z, this.dir, this.facing, this.clay);
  final double z, dir, facing;
  final int clay;
  Side get other => this == me ? opp : me;
}
