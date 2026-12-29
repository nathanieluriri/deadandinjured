import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

/// A camera position from the web's `director.js`. [tall] is how far it pulls back on a phone held upright.
class Shot {
  const Shot(this.eye, this.look, this.fov, {this.tall = 1.7});
  final (double, double, double) eye, look;
  final double fov, tall;

  static const home = Shot((0, 4.4, 17.2), (0, 1.1, -5), 40, tall: 1.45);

  PerspectiveCamera camera(double aspect, {double drift = 0}) {
    final k = switch (aspect) {
      < 0.62 => tall,
      < 0.9 => 1 + (tall - 1) * 0.6,
      < 1.25 => 1 + (tall - 1) * 0.23,
      _ => 1.0,
    };
    final target = Vector3(look.$1, look.$2, look.$3);
    final away = Vector3(eye.$1, eye.$2, eye.$3) - target;
    final sway = Vector3(math.sin(drift * 0.21) * 0.22, math.sin(drift * 0.33) * 0.08, 0);
    return PerspectiveCamera(
      fovRadiansY: radians(fov + (aspect < 0.9 ? 8 : 0)),
      position: target + Vector3(away.x * k, away.y * (1 + (k - 1) * 0.35), away.z * k) + sway,
      target: target,
      fovNear: 0.3,
      fovFar: 700,
    );
  }
}
