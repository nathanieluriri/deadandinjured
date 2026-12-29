import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import 'palette.dart';
import 'smoke.dart';

/// The field between the two lines. Everything that touches `flutter_scene` stays in this folder.
class Battlefield {
  Battlefield._();

  final scene = Scene();
  final List<Node> soldiers = [];
  SmokeScreen? _smoke;

  static const _drill = ['Idle', 'Wave', 'Idle_Shoot', 'Idle'];

  static Future<Battlefield> load() async {
    await Scene.initializeStaticResources();
    final f = Battlefield._();
    f._light();
    for (final name in ['ground', 'props', 'mountains', 'cannon_me', 'cannon_opp']) {
      f.scene.add(await loadScene('assets/models/$name.glb'));
    }
    for (final side in Side.values) {
      for (var i = 0; i < 4; i++) {
        final man = await loadScene('assets/models/soldier_${side.name}.glb');
        _tintSkin(man, skins[i + (side == Side.opp ? 4 : 0)]);
        final clip = man.createAnimationClip(man.findAnimationByName(_drill[i])!)
          ..loop = true
          ..seek(i * 0.37)
          ..play();
        clip.playbackTimeScale = 0.9 + i * 0.05;
        final place = Node(
          name: '${side.name}$i',
          localTransform: Matrix4.compose(
            Vector3(-3 + i * 2, 0, side.z),
            Quaternion.axisAngle(Vector3(0, 1, 0), side.facing),
            Vector3.all(0.86),
          ),
        )..add(man);
        f.soldiers.add(place);
        f.scene.add(place);
      }
    }
    return f;
  }

  void _light() {
    final toSun = Vector3(-45.9, 26, -88.3)..normalize();
    final sky = GradientSkySource(
      zenithColor: Sky.middle,
      horizonColor: Sky.horizon * 0.6,
      groundColor: Sky.horizon * 0.45,
      sunDirection: Vector3(-0.52, 0.1, -1)..normalize(),
      sunColor: Sky.sun * 1.2,
      sunSharpness: 1400,
    );
    scene
      ..skybox = Skybox(sky)
      ..environment = EnvironmentMap.fromSky(sky)
      ..environmentIntensity = 1.0
      ..toneMapping = ToneMappingMode.aces
      ..exposure = 1.1
      ..directionalLight = DirectionalLight(
        direction: -toSun,
        color: linear(0xffa35f),
        intensity: 3.4,
        castsShadow: true,
        shadowCascadeCount: 2,
        shadowMaxDistance: 48,
      );
    scene.add(
      Node(name: 'fill')..addComponent(
        DirectionalLightComponent.aimed(
          DirectionalLight(color: linear(0x9fb0ff), intensity: 1.5),
          Vector3(-18, -30, -78)..normalize(),
        ),
      ),
    );
    scene.fog
      ..enabled = true
      ..mode = FogMode.linear
      ..color = Sky.fog
      ..start = 34
      ..end = 235;
  }

  static void _tintSkin(Node man, int hex) {
    void visit(Node n) {
      for (final p in n.mesh?.primitives ?? const <MeshPrimitive>[]) {
        if (p.material.name == 'skin') {
          p.material = PhysicallyBasedMaterial()
            ..name = 'skin'
            ..baseColorFactor = linear4(hex)
            ..metallicFactor = 0
            ..roughnessFactor = 0.74;
        }
      }
      n.children.forEach(visit);
    }

    visit(man);
  }

  bool get smoking => _smoke != null;
  set smoking(bool on) {
    if (on == smoking) return;
    if (on) {
      scene.add((_smoke = SmokeScreen(Vector3(0, 0, Side.me.z))).node);
    } else {
      scene.remove(_smoke!.node);
      _smoke = null;
    }
  }

  double get renderScale => scene.renderScale;
  set renderScale(double v) => scene.renderScale = v;

  int get draws => scene.renderStats.latest?.counters.draws ?? 0;
}
