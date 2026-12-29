import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import 'palette.dart';

/// The smoke screen around a squad: 26 puffs at once, then eleven a second until it is lifted.
class SmokeScreen {
  SmokeScreen(Vector3 centre) {
    for (final (rate, bursts, looping) in [
      (1 / 0.09, <ParticleBurst>[], true),
      (0.0, [const ParticleBurst(time: 0, count: 26)], false),
    ]) {
      final emitter = ParticleEmitterComponent(
        system: ParticleSystem(
          maxParticles: 80,
          shape: BoxEmitterShape(halfExtents: Vector3(5.5, 0.7, 1.8)),
          spawner: Spawner(rate: rate, bursts: bursts),
          looping: looping,
          lifetime: const UniformFloat(3.4, 5),
          startSpeed: const UniformFloat(0.05, 0.3),
          startSize: const UniformFloat(1.6, 2.4),
          startRotation: const UniformFloat(0, 2 * math.pi),
          startAngularVelocity: const UniformFloat(-0.2, 0.2),
          modules: [
            const RotationModule(),
            SizeOverLifeModule(
              CurveFloat(ParticleCurve([const ParticleKeyframe(0, 1), const ParticleKeyframe(1, 2.75)])),
            ),
            ColorOverLifeModule(
              GradientColor(
                ColorGradient([ColorStop(0, linear4(0x9b958e, 0.85)), ColorStop(1, linear4(0xc2bcb4, 0))]),
              ),
            ),
          ],
        ),
        material: SpriteMaterial(colorTexture: _puff),
      );
      node.add(Node(localTransform: Matrix4.translation(centre + Vector3(0, 0.9, 0)))..addComponent(emitter));
    }
  }

  static final TextureSource _puff = _paintPuff();
  final node = Node(name: 'smoke');

  static TextureSource _paintPuff() {
    const size = 64;
    final rng = math.Random(4);
    final alpha = Float64List(size * size);
    for (var i = 0; i < 14; i++) {
      final r = size * (0.14 + rng.nextDouble() * 0.2);
      final x0 = size / 2 + (rng.nextDouble() - 0.5) * size * 0.4;
      final y0 = size / 2 + (rng.nextDouble() - 0.5) * size * 0.4;
      for (var y = 0; y < size; y++) {
        for (var x = 0; x < size; x++) {
          final d = math.sqrt(math.pow(x - x0, 2) + math.pow(y - y0, 2)) / r;
          if (d < 1) alpha[y * size + x] += (1 - alpha[y * size + x]) * 0.5 * (1 - d);
        }
      }
    }
    final px = Uint8List(size * size * 4);
    for (var i = 0; i < alpha.length; i++) {
      px.fillRange(i * 4, i * 4 + 3, 228);
      px[i * 4 + 3] = (alpha[i] * 255).round();
    }
    return Texture2D.fromPixels(px, size, size);
  }
}
