import 'dart:async';
import 'dart:math' as math;

import 'package:engine/engine.dart' show Json;
import 'package:flutter/foundation.dart';
import 'package:flutter_scene/gpu.dart' show gpuContext;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import '../audio/sound.dart';
import '../match/field.dart';
import 'fx.dart';
import 'palette.dart';
import 'shots.dart';
import 'soldier.dart';
import 'stage.dart';

/// A square of cloth that ripples from its pole.
class _Cloth {
  _Cloth(Node host, this.width, this.height, {this.wave = 0.14}) {
    final old = _find(host, (n) => n.mesh != null)!;
    final material = old.mesh!.primitives.first.material;
    if (material is PhysicallyBasedMaterial) material.doubleSided = true;
    final n = _cols * _rows;
    _pos = Float32List(n * 3);
    final uv = Float32List(n * 2);
    final index = <int>[];
    for (var r = 0; r < _rows; r++) {
      for (var c = 0; c < _cols; c++) {
        final i = r * _cols + c;
        uv[i * 2] = c / (_cols - 1);
        uv[i * 2 + 1] = r / (_rows - 1);
        if (r < _rows - 1 && c < _cols - 1) {
          index.addAll([i, i + _cols, i + 1, i + 1, i + _cols, i + _cols + 1]);
        }
      }
    }
    _shape(0);
    _geo = MeshGeometry.fromArrays(
      positions: _pos,
      texCoords: uv,
      normals: Float32List.fromList([
        for (var i = 0; i < n; i++) ...const [0.0, 0.0, 1.0],
      ]),
      indices: index,
      storage: GeometryStorage.updatable,
      bounds: Aabb3.minMax(Vector3(0, -height, -0.5), Vector3(width, height, 0.5)),
    );
    old.mesh = Mesh(_geo, material);
  }
  static const _cols = 11, _rows = 5;
  final double width, height, wave;
  late final Float32List _pos;
  late final MeshGeometry _geo;
  double _t = rnd(0, 6);

  void _shape(double t) {
    for (var r = 0; r < _rows; r++) {
      for (var c = 0; c < _cols; c++) {
        final i = (r * _cols + c) * 3;
        final f = c / (_cols - 1), x = f * width, y = height / 2 - r / (_rows - 1) * height;
        _pos[i] = x;
        _pos[i + 1] = y - f * f * 0.1;
        _pos[i + 2] = math.sin(x * 3.8 - t * 5.5) * wave * f + math.sin(y * 5 + t * 3.4) * 0.04 * f;
      }
    }
  }

  void update(double dt) {
    _t += dt;
    _shape(_t);
    _geo.updatePositions(_pos);
  }
}

Node? _find(Node n, bool Function(Node) test) {
  if (test(n)) return n;
  for (final c in n.children) {
    if (_find(c, test) case final hit?) return hit;
  }
  return null;
}

/// The four stencilled blocks that carry a side's code.
class _Crate {
  _Crate(Scene scene, this.side, Node model, this._ink) {
    root = Node(name: 'crate')
      ..position = Vector3(0, -2.4, side.z + side.dir * 4.2)
      ..add(model);
    root.visible = false;
    scene.add(root);
    for (var i = 0; i < 4; i++) {
      final b = model.getChildByName('block$i')!;
      _blocks.add(b);
      _home.add(b.position.clone());
      b.scale = Vector3.all(0.001);
    }
  }
  final Side side;
  final List<Node> _ink;
  late final Node root;
  final List<Node> _blocks = [];
  final List<Vector3> _home = [];
  final List<Node?> _digits = [null, null, null, null];
  final List<double> _size = [0, 0, 0, 0], _drop = [0, 0, 0, 0];
  String code = '';

  bool set(String next) {
    var landed = false;
    for (var i = 0; i < 4; i++) {
      final ch = i < next.length ? next[i] : '';
      final had = i < code.length ? code[i] : '';
      if (ch == had) continue;
      _digits[i]?.detach();
      _digits[i] = null;
      if (ch.isEmpty) continue;
      final d = _ink[int.parse(ch)].clone()..position = Vector3(0, 0, 0.35);
      _blocks[i].add(d);
      _digits[i] = d;
      _size[i] = 0;
      _drop[i] = 1.6;
      landed = true;
    }
    code = next;
    return landed;
  }

  void hop() {
    for (var i = 0; i < 4; i++) {
      _drop[i] = 0.3 + i * 0.06;
    }
  }

  void update(double dt) {
    if (!root.visible) return;
    for (var i = 0; i < 4; i++) {
      final to = i < code.length ? 1.0 : 0.0;
      _size[i] = damp(_size[i], to, 14, dt);
      _drop[i] = math.max(0, _drop[i] - dt * (3 + (1.8 - _drop[i]) * 4));
      _blocks[i]
        ..scale = Vector3.all(math.max(0.001, _size[i]))
        ..position = _home[i] + Vector3(0, _drop[i], 0);
    }
  }
}

/// The world: the field between two trenches, the trench behind ours, and everything that happens there.
/// Everything that touches `flutter_scene` stays in this folder.
class Battlefield implements Field {
  Battlefield._(this.sound) {
    rig = CameraRig(_time);
    _fx = Fx(scene);
  }

  final Sound sound;
  final scene = Scene();
  final _time = Timeline();
  late final CameraRig rig;
  late final Fx _fx;
  final Map<Side, List<Soldier>> _squads = {Side.me: [], Side.opp: []};
  final Map<Side, Node> _barrels = {}, _flags = {}, _white = {}, _planes = {};
  final Map<Side, Map<String, Node>> _hands = {};
  final Map<Side, Node> _handRoot = {};
  final Map<Side, _Crate> _crates = {};
  final Map<Side, double> _recoil = {Side.me: 0, Side.opp: 0}, _raise = {Side.me: 0.35, Side.opp: 0.35};
  final Map<Side, double> _tilt = {Side.me: 0.35, Side.opp: 0.35};
  final List<_Cloth> _cloths = [];
  final List<Node> _shells = [];
  final Map<String, Node> _ranks = {};
  late final Node _trench, _plates;
  bool reduced = false, _paraded = false;
  int _volleysSeen = 0;

  static Future<Battlefield> load(Sound sound, {void Function(double)? onProgress}) async {
    await Scene.initializeStaticResources();
    final f = Battlefield._(sound);
    f._light();
    var done = 0;
    const total = 28;
    Future<Node> model(String name) async {
      final n = await loadScene('assets/models/$name.glb');
      onProgress?.call(++done / total);
      return n;
    }

    final all = await Future.wait([
      for (final n in ['ground', 'props', 'mountains', 'trench', 'plates', 'digits', 'ranks']) model(n),
    ]);
    f.scene
      ..add(all[0])
      ..add(all[1])
      ..add(all[2])
      ..add(f._trench = all[3])
      ..add(f._plates = all[4]);
    f._plates.visible = false;
    final digits = all[5], ranks = all[6];
    for (final n in ['peaked', 'sideCap', 'chevronsL', 'chevronsR', 'star', 'bandage']) {
      f._ranks[n] = ranks.getChildByName(n)!;
    }
    final hot = PhysicallyBasedMaterial()
      ..baseColorFactor = linear4(0xffb070)
      ..emissiveFactor = linear4(0xff5c12) * 2.4
      ..metallicFactor = 0
      ..roughnessFactor = 0.4;
    f._paint(digits, hot, (n) => n.startsWith('shell'));
    for (var i = 0; i < 10; i++) {
      f._shellGlyphs.add(digits.getChildByName('shell$i')!);
    }
    for (var i = 0; i < 4; i++) {
      final s = Node(name: 'flying')..visible = false;
      f._shells.add(s);
      f.scene.add(s);
    }
    for (final side in Side.values) {
      final k = side.name;
      final parts = await Future.wait([
        for (final n in ['cannon_$k', 'flag_$k', 'plane_$k', 'hands_$k', 'crate_$k', 'white_flag']) model(n),
      ]);
      f.scene.add(parts[0]);
      f._barrels[side] = parts[0].getChildByName('barrel')!;
      f.scene.add(f._flags[side] = parts[1]);
      f._cloths.add(_Cloth(parts[1].getChildByName('cloth')!, 1.3, 0.82));
      final plane = Node(name: 'plane')..add(parts[2]);
      plane.visible = false;
      f.scene.add(f._planes[side] = plane);
      final hands = Node(name: 'hands')..add(parts[3]);
      hands.visible = false;
      f.scene.add(f._handRoot[side] = hands);
      f._hands[side] = {
        for (final h in ['rock', 'paper', 'scissors', 'fist']) h: parts[3].getChildByName(h)!,
      };
      final ink = PhysicallyBasedMaterial()
        ..baseColorFactor = linear4(side == Side.me ? 0x17171b : 0xf5efe4)
        ..metallicFactor = 0
        ..roughnessFactor = 0.4;
      final glyphs = [
        for (var i = 0; i < 10; i++) digits.getChildByName('ink$i')!.clone()..position = Vector3.zero(),
      ];
      for (final g in glyphs) {
        f._paint(g, ink, (_) => true);
      }
      f._crates[side] = _Crate(f.scene, side, parts[4], glyphs);
      final white = Node(name: 'white')..add(parts[5]);
      white.visible = false;
      f.scene.add(f._white[side] = white);
      f._cloths.add(_Cloth(parts[5].getChildByName('cloth')!, 1.05, 0.7, wave: 0.2));
      for (var i = 0; i < 4; i++) {
        final man = await model('soldier_$k');
        _skin(man, skins[i + (side == Side.opp ? 4 : 0)]);
        f._squads[side]!.add(
          Soldier(f.scene, side, i, man, f._ranks['bandage']!.clone()..position = Vector3.zero(), (s) {
            f._fx.dust(s.pos, n: 7, size: 1.1);
            sound.play('thud', pan: f._pan(s.pos), far: side == Side.opp);
          }),
        );
      }
    }
    f._aimBarrels(0);
    return f;
  }

  final List<Node> _shellGlyphs = [];

  void _paint(Node n, Material m, bool Function(String name) which, [bool on = false]) {
    final hit = on || which(n.name);
    if (hit && n.mesh != null) {
      for (final p in n.mesh!.primitives) {
        p.material = m;
      }
    }
    for (final c in n.children) {
      _paint(c, m, which, hit);
    }
  }

  /// On Android's OpenGL path, anything lit under a shadow-casting sun comes out blank. Only Vulkan can draw
  /// into smaller mip levels, which tells the two apart.
  static final bool _canShadow =
      defaultTargetPlatform != TargetPlatform.android || gpuContext.doesSupportFramebufferRenderMipmap;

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
      ..environmentIntensity = 1.3
      ..toneMapping = ToneMappingMode.aces
      ..exposure = 1.2
      ..directionalLight = DirectionalLight(
        direction: -toSun,
        color: linear(0xffa35f),
        intensity: 3.4,
        castsShadow: _canShadow,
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

  static void _skin(Node man, int hex) {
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

  double get renderScale => scene.renderScale;
  set renderScale(double v) => scene.renderScale = v;
  int get draws => scene.renderStats.latest?.counters.draws ?? 0;

  set shadows(bool on) => scene.directionalLight?.castsShadow = on && _canShadow;
  set uniform(int hex) {
    for (final s in _squads[Side.me]!) {
      s.tint(linear4(hex));
    }
  }

  // ---- every frame

  void tick(double real) {
    final dt = _time.tick(math.min(real, 0.1));
    rig
      ..calm = reduced ? 0 : 1
      ..tick(_time.paused ? 0 : real);
    if (dt <= 0) return;
    for (final squad in _squads.values) {
      for (final s in squad) {
        s.update(dt);
      }
    }
    for (final c in _crates.values) {
      c.update(dt);
    }
    for (final c in _cloths) {
      c.update(dt);
    }
    _fx.update(dt);
    _aimBarrels(dt);
  }

  void _aimBarrels(double dt) {
    for (final side in Side.values) {
      _tilt[side] = damp(_tilt[side]!, _raise[side]!, 4, dt);
      _recoil[side] = _recoil[side]! * math.exp(-dt * 5);
      final b = _barrels[side]!;
      final q = Quaternion.axisAngle(Vector3(1, 0, 0), -_tilt[side]!);
      b.localTransform = Matrix4.compose(
        Vector3(0, 0.62, 0) + q.rotated(Vector3(0, 0, -_recoil[side]! * 0.35)),
        q,
        Vector3.all(1),
      );
    }
  }

  double _pan(Vector3 p) {
    final view = p - rig.plan.pos;
    final right = view.x * math.cos(rig.plan.yaw) - view.z * math.sin(rig.plan.yaw);
    return (right / math.max(1, view.length)).clamp(-0.8, 0.8);
  }

  // ---- moving about

  @override
  Future<void> travel(String place) async {
    await _time.run(() => rig.travel(place));
  }

  @override
  Future<void> shot(String name, {double seconds = 1}) async {
    await _time.run(() => rig.shot(name, seconds));
  }

  @override
  void hurry() => _time.pace = 2.6;
  @override
  set paused(bool on) => _time.paused = on;

  @override
  void cut() => _tidy();

  void _tidy() {
    _time.cut();
    for (final n in [..._shells, ..._planes.values]) {
      n.visible = false;
    }
    _fx.hold(null);
    rig
      ..follow = null
      ..sway = 0;
    for (final side in Side.values) {
      aim(side, false);
      reinforceNow(side);
    }
  }

  void reinforceNow(Side side) {
    for (final s in _squads[side]!) {
      if (!s.alive) s.respawn(0);
      s.heal();
    }
  }

  @override
  void reset() {
    _time.cut();
    parade(false);
    _fx.clear();
    for (final squad in _squads.values) {
      for (final s in squad) {
        s.reset();
      }
    }
    for (final n in [..._shells, ..._planes.values, ..._white.values, ..._handRoot.values]) {
      n.visible = false;
    }
    for (final f in _flags.values) {
      f.position = Vector3.zero();
    }
    for (final c in _crates.values) {
      c.set('');
      c.root
        ..visible = false
        ..position = Vector3(0, -2.4, c.root.position.z);
    }
    for (final side in Side.values) {
      _raise[side] = 0.35;
    }
    rig.sway = 0;
  }

  /// Their three commanders on the parapet, in the caps of their rank.
  void parade(bool on) {
    if (on == _paraded) return;
    _paraded = on;
    _plates.visible = on;
    final squad = _squads[Side.opp]!;
    if (!on) {
      for (final s in squad) {
        s
          ..dress(null)
          ..hidden = false
          ..reset();
      }
      return;
    }
    Node kit(String n) => _ranks[n]!.clone()..position = Vector3.zero();
    squad[0].dress(kit('sideCap'), on: Vector3(-2.4, 0.7, -16.75));
    squad[1].dress(
      Node()
        ..add(kit('chevronsL')..position = Vector3(1.0 * 0.26, -0.5, 0.03))
        ..add(kit('chevronsR')..position = Vector3(-1.0 * 0.26, -0.5, 0.03)),
      on: Vector3(0, 0.7, -16.75),
      keepHelmet: true,
    );
    squad[2].dress(
      Node()
        ..add(kit('peaked'))
        ..add(kit('star')..position = Vector3(0.07, -0.48, 0.15)),
      on: Vector3(2.4, 0.7, -16.75),
    );
    squad[3].hidden = true;
  }

  /// The trench is out of every battle's sight, so it is not drawn there.
  set trench(bool on) => _trench.visible = on;

  /// Where a point of the world falls in a view of this size, or null when it is behind the camera.
  ({double x, double y})? onScreen(P3 p, double width, double height) {
    final v = rig.camera().worldToScreen(at(p), Size2D(width, height));
    return v == null ? null : (x: v.x, y: v.y);
  }

  /// The painted planks in the corner, by the way they point.
  static const _signs = {
    'solo': (0.35, 2.3),
    'friend': (-2.74, 2.02),
    'quick': (-0.45, 1.74),
    'board': (-2.55, 1.46),
    'drill': (0.05, 1.18),
  };

  /// Which plank was pressed at this point of a view this big.
  String? signAt(double x, double y, double width, double height) {
    for (final MapEntry(:key, value: (yaw, h)) in _signs.entries) {
      final a = onScreen((-15.85, h, 9.55), width, height);
      final b = onScreen((-15.85 + math.cos(yaw) * 1.5, h, 9.55 - math.sin(yaw) * 1.5), width, height);
      if (a == null || b == null) continue;
      final dx = b.x - a.x, dy = b.y - a.y;
      final t = (((x - a.x) * dx + (y - a.y) * dy) / math.max(1, dx * dx + dy * dy)).clamp(0.0, 1.0);
      final ox = x - a.x - dx * t, oy = y - a.y - dy * t;
      if (ox * ox + oy * oy < 18 * 18) return key;
    }
    return null;
  }

  // ---- the draw

  @override
  void hands(bool on) {
    for (final side in Side.values) {
      final spread = rig.aspect < 0.9 ? 1.25 : 2.2;
      _handRoot[side]!
        ..visible = on
        ..scale = Vector3.all(1)
        ..rotation = Quaternion.identity()
        ..position = Vector3(side == Side.me ? -spread : spread, 4.4, -6.5);
      _show(side, 'fist');
    }
  }

  void _show(Side side, String hand) {
    for (final e in _hands[side]!.entries) {
      e.value.visible = e.key == hand;
    }
  }

  @override
  Future<void> draw({
    required String me,
    required String opp,
    required String result,
    void Function(int beat)? onBeat,
  }) => _time.run(() async {
    hands(true);
    final a = _handRoot[Side.me]!, b = _handRoot[Side.opp]!;
    void both(double y) {
      a.position = Vector3(a.position.x, y, -6.5);
      b.position = Vector3(b.position.x, y, -6.5);
    }

    for (var i = 0; i < 3; i++) {
      onBeat?.call(i);
      sound.play('drum', take: i);
      await _time.tween(0.4, (t) => both(4.4 + math.sin(t * math.pi) * 0.7));
    }
    onBeat?.call(3);
    _show(Side.me, me);
    _show(Side.opp, opp);
    sound.play('pop');
    await _time.tween(0.4, (t) {
      a.scale = b.scale = Vector3.all(math.max(0.01, Ease.outBack(t)));
    });
    await _time.wait(0.3);
    final ax = a.position.x, bx = b.position.x;
    if (result == 'draw') {
      await _time.tween(0.22, (t) {
        a.position = Vector3(lerp(ax, -0.55, t * t), 4.4, -6.5);
        b.position = Vector3(lerp(bx, 0.55, t * t), 4.4, -6.5);
      });
      sound.play('clash');
      rig.shake(0.3);
      _fx.explode(Vector3(0, 4.4, -6.5), size: 0.35, air: true);
      await _time.wait(0.9);
    } else {
      final won = result == 'win';
      final winner = won ? a : b, loser = won ? b : a;
      final from = winner.position.x, to = loser.position.x * 0.35;
      await _time.tween(0.24, (t) => winner.position = Vector3(lerp(from, to, t * t * t), 4.4, -6.5));
      sound
        ..play('clash')
        ..play('shatter');
      rig.shake(0.5);
      final side = won ? Side.opp : Side.me;
      _fx
        ..explode(loser.position, size: 0.5, air: true, chips: side.clay)
        ..spray(loser.position, 18, side.clay, scale: 1.4);
      loser.visible = false;
      await _time.tween(0.9, (t) {
        winner
          ..rotation = Quaternion.axisAngle(Vector3(0, 1, 0), Ease.outCubic(t) * 2 * math.pi)
          ..position = Vector3(to, 4.4 + Ease.outCubic(t) * 0.8, -6.5);
      });
    }
    await _time.tween(0.3, (t) => a.scale = b.scale = Vector3.all(math.max(0.01, 1 - t * t)));
    hands(false);
  });

  // ---- the code

  @override
  void setCode(String code, {bool mine = true}) {
    final c = _crates[mine ? Side.me : Side.opp]!;
    if (c.set(code) && mine && c.root.visible) sound.play('clack');
  }

  @override
  void crate(bool on) {
    final c = _crates[Side.me]!;
    final from = c.root.position.y, z = c.root.position.z;
    if (on) c.root.visible = true;
    _time.spawn(() async {
      await _time.tween(
        0.9,
        (t) => c.root.position = Vector3(0, lerp(from, on ? 0 : -2.2, Ease.inOut(t)), z),
      );
      if (!on) c.root.visible = false;
    });
  }

  @override
  void lockCode() {
    _crates[Side.me]!.hop();
    _time.spawn(() async {
      await _time.wait(0.35);
      sound.play('lock');
      rig.shake(0.25);
      _fx.dust(Vector3(0, 0.2, Side.me.z + 4.2), n: 8, size: 0.9);
    });
  }

  // ---- a volley

  void aim(Side side, bool on) {
    _raise[side] = on ? 0.62 : 0.35;
    for (final s in _squads[side]!) {
      s.aim(on);
    }
  }

  @override
  void smoke(bool mine, bool on) => _fx.screen(mine ? Side.me : Side.opp, on);

  Future<void> _slowmo() async {
    if (reduced) return;
    _time.slow = 0.33;
    await Future<void>.delayed(const Duration(milliseconds: 480));
    _time.slow = 1;
  }

  (Vector3, Vector3) _muzzle(Side side) {
    final m = _barrels[side]!.globalTransform;
    final tip = m.transformed3(Vector3(0, 0, 1.4));
    return (tip, (tip - m.getTranslation())..normalize());
  }

  @override
  Future<void> volley(Json v, {required void Function() onResult}) => _time.run(() async {
    final mine = v['by'] == 'me';
    final from = mine ? Side.me : Side.opp, to = from.other;
    // The first three are played in full; after that the show moves along.
    _time.pace = _volleysSeen++ < 3 ? 1 : 1.35;
    aim(from, true);
    if (v['miss'] == true) {
      unawaited(rig.shot(mine ? 'launch' : 'home', 1).catchError((_) {}, test: (e) => e is Cut));
      await _time.wait(0.6);
      final (tip, _) = _muzzle(from);
      _fx.dust(tip, n: 6, size: 0.8);
      sound.play('misfire', far: !mine);
      await _time.wait(0.8);
      onResult();
      await _time.wait(1.1);
      aim(from, false);
      await rig.shot('home', 1);
      _time.pace = 1;
      return;
    }
    if (!reduced) {
      _time.spawn(() => rig.shot(mine ? 'launch' : 'incoming', mine ? 1 : 1.3));
    }
    await _time.wait(mine ? 0.6 : 0.45);
    if (!mine) sound.play('siren', gain: 0.6);
    final guess = v['guess'] as String;
    final spots = [-3.2, -1.1, 1.1, 3.2]..shuffle();
    final flights = <Future<void>>[];
    for (var i = 0; i < 4; i++) {
      final target = Vector3(spots[i] + rnd(-0.4, 0.4), rnd(3.4, 4.3), to.z + rnd(-0.6, 0.6));
      flights.add(_launch(from, int.parse(guess[i]), target, i, i * 0.19));
    }
    if (!reduced) {
      _time.spawn(() async {
        await _time.wait(mine ? 0.45 : 0.9);
        await rig.shot(
          mine ? 'enemyFront' : 'underFire',
          mine ? 1.5 : 1.1,
          via: mine ? const [(8, 3.6, 2)] : const [],
        );
      });
    }
    await Future.wait(flights);

    final order = [..._squads[to]!]..shuffle();
    final hits = v['hits'] as int?;
    final dead = (v['dead'] as int?) ?? 0, injured = (v['injured'] as int?) ?? 0;
    var slowed = false;
    for (var i = 0; i < 4; i++) {
      final s = order[i];
      await _time.wait(rnd(0.12, 0.22));
      final spot = s.pos.clone(), pan = _pan(spot);
      if (hits != null) {
        if (i < hits) {
          _fx.explode(spot + Vector3(rnd(-0.6, 0.6), 0, to.dir * 0.3), size: 0.6);
          sound.play('impact', pan: pan);
          rig.shake(0.4);
        } else {
          s.duck();
        }
      } else if (i < dead) {
        if (!slowed) {
          slowed = true;
          unawaited(_slowmo());
        }
        _fx.explode(spot + Vector3(rnd(-0.3, 0.3), 0, to.dir * 0.4), size: 0.75, chips: to.clay);
        s.kill(Vector3(rnd(-0.25, 0.25), 0, to.dir)..normalize(), dead >= 3);
        rig.shake(mine ? 0.55 : 0.85);
        sound
          ..play('impact', pan: pan)
          ..play('death', pan: pan, take: s.index + (mine ? 4 : 0))
          ..play('toll', take: i, gain: 0.8);
      } else if (i < dead + injured) {
        _fx.explode(spot + Vector3(rnd(-1, 1), 0, -to.dir * 1.1), size: 0.45);
        s.wound();
        rig.shake(0.35);
        sound
          ..play('ricochet', pan: pan)
          ..play('injured', pan: pan, take: s.index);
      } else {
        final wide = spot + Vector3(rnd(-1.4, 1.4), 0, -to.dir * rnd(2.5, 5));
        _fx.explode(wide, size: 0.55);
        sound.play('impact', pan: _pan(wide), gain: 0.7);
        s.duck();
      }
    }
    await _time.wait(0.5);
    onResult();
    await _time.wait(1.3);
    aim(from, false);
    if (dead < 4) {
      _reinforce(to);
      await rig.shot('home', 1.4, via: mine ? const [] : const [(7.4, 3.7, 9.5)]);
    }
    _time.pace = 1;
  });

  void _reinforce(Side side) {
    final squad = _squads[side]!;
    var n = 0;
    for (final s in squad) {
      s.alive ? s.heal() : s.sink();
    }
    final down = squad.where((s) => !s.alive).toList();
    if (down.isEmpty) return;
    _time.spawn(() async {
      await _time.wait(0.5);
      for (final s in down) {
        s.respawn(0.15 + n++ * 0.12);
      }
      sound.play('reinforce', far: side == Side.opp);
    });
  }

  Future<void> _launch(Side from, int digit, Vector3 target, int i, double delay) async {
    await _time.wait(delay);
    final mine = from == Side.me;
    final (p0, dir) = _muzzle(from);
    _recoil[from] = 1;
    _fx.muzzle(p0, dir);
    sound.play('boom', far: !mine, take: i, pan: mine ? 0.5 : 0.3);
    if (mine) rig.shake(0.3);
    final shell = _shells[i];
    for (final c in [...shell.children]) {
      c.detach();
    }
    shell
      ..add(_shellGlyphs[digit].clone()..position = Vector3.zero())
      ..visible = true;
    final p1 = (p0 + target) * 0.5 + Vector3(0, 11 + rnd(-1, 1.5), 0);
    var whistled = false, last = 0.0;
    await _time.tween(1.45 + i * 0.03, (t) {
      final u = 1 - t;
      final pos = p0 * (u * u) + p1 * (2 * u * t) + target * (t * t);
      final face = math.atan2(rig.plan.pos.x - pos.x, rig.plan.pos.z - pos.z);
      shell.localTransform = Matrix4.compose(
        pos,
        Quaternion.axisAngle(Vector3(0, 1, 0), face) * Quaternion.axisAngle(Vector3(0, 0, 1), t * 9),
        Vector3.all(0.55 + math.sin(t * math.pi) * 0.5),
      );
      if (t - last > 0.022) {
        last = t;
        _fx.trail(pos);
      }
      if (!whistled && t > 0.28) {
        whistled = true;
        sound.play(mine ? 'whistle_out' : 'whistle_in');
      }
    });
    shell.visible = false;
    _fx.explode(target, size: 0.75, air: true);
    sound.play('burst', pan: _pan(target), take: i);
    rig.shake(mine ? 0.3 : 0.6);
  }

  // ---- supplies

  @override
  Future<void> recon({required bool mine, bool? found}) => _time.run(() async {
    final plane = _planes[mine ? Side.me : Side.opp]!;
    final a = mine ? Vector3(-52, 11.5, -13) : Vector3(46, 7.4, 15);
    final b = mine ? Vector3(52, 10.5, -29) : Vector3(-46, 6.8, -1);
    final spot = Vector3(0, 0, mine ? Side.opp.z - 4.2 : Side.me.z + 4.2);
    const dur = 3.6;
    var where = a.clone();
    if (mine && !reduced) {
      await rig.moveTo(Pose.toward(Vector3(-4, 2.4, -7), Vector3(-30, 10.5, -16), 56), 1.2);
      rig.follow = () => where;
    } else if (!mine) {
      _time.spawn(() async {
        await _time.wait(dur * 0.36);
        for (final s in _squads[Side.me]!) {
          s.duck();
        }
      });
    }
    plane.visible = true;
    sound.play('plane', gain: mine ? 1 : 0.8);
    final way = (b - a)..normalize();
    final yaw = math.atan2(way.x, way.z);
    var snapped = false;
    Future<void>? burning;
    await _time.tween(dur, (t) {
      final p = a + (b - a) * t;
      p.y -= math.sin(t * math.pi) * 1.4;
      plane.localTransform = Matrix4.compose(
        p,
        Quaternion.axisAngle(Vector3(0, 1, 0), yaw) *
            Quaternion.axisAngle(Vector3(0, 0, 1), math.sin(t * math.pi * 2) * 0.14),
        Vector3.all(1),
      );
      plane.getChildByName('prop')?.rotation = Quaternion.axisAngle(Vector3(0, 0, 1), t * 220);
      if (burning == null) where = p;
      if (!snapped && (p.x - spot.x).abs() < 1.6) {
        snapped = true;
        _fx.shutter(p, spot);
        sound.play('shutter');
      }
      if (mine && burning == null && p.x > 3) {
        sound.play('flare');
        burning = _flare(p + Vector3(0, -0.6, 0), way * 6 + Vector3(0, -1, 0), found!, (at) => where = at);
        burning!.ignore();
      }
    });
    plane.visible = false;
    await burning;
    rig.follow = null;
    if (mine) await rig.shot('home', 1.4);
  });

  Future<void> _flare(Vector3 from, Vector3 vel, bool found, void Function(Vector3) see) async {
    final color = linear(found ? 0x74ff8a : 0xff5a3c);
    var pos = from, last = 0.0;
    await _time.tween(2.4, (t) {
      final dt = (t - last) * 2.4;
      last = t;
      vel.scale(math.exp(-dt * 2.2));
      vel.y = math.max(vel.y - dt * 0.6, -1.3);
      pos = pos + vel * dt;
      _fx
        ..hold(pos, linear(found ? 0x5cff78 : 0xff4630))
        ..flare(pos, color);
      see(pos);
    });
    _fx.hold(null);
  }

  static const _jeers = ['Missed me!', 'Is that all?', 'Try again!', 'Not even close'];

  @override
  Future<void> sniper({
    required bool mine,
    int? spot,
    bool? hit,
    void Function(bool on, bool kick)? onScope,
    void Function(String line)? onSay,
  }) => _time.run(() async {
    if (!mine) {
      final shooter = _squads[Side.opp]![rnd(0, 3.99).floor()],
          victim = _squads[Side.me]![rnd(0, 3.99).floor()];
      _fx.glint(shooter.head(-0.15) + Vector3(0, 0, 0.35));
      sound.play('sniper', far: true);
      await _time.wait(0.62);
      _fx.dust(victim.home + Vector3(rnd(-0.6, 0.6), 0.5, -1.2), size: 0.6);
      sound.play('ricochet', pan: _pan(victim.pos));
      victim.flinch();
      rig.shake(0.2);
      await _time.wait(1.1);
      return;
    }
    final target = _squads[Side.opp]![spot!];
    final shooter = _squads[Side.me]![spot]..aim(true);
    try {
      final aimAt = target.head(0.05), eye = Vector3(target.home.x * 0.35, 2.9, 8.6);
      final circle = math.min(rig.aspect * 0.88, 0.72);
      final fov = degrees(2 * math.atan(1.35 / circle / (eye - aimAt).length));
      onScope?.call(true, false);
      sound.play('aim');
      await rig.moveTo(Pose.toward(eye, aimAt, fov), 1.2);
      rig.sway = reduced ? 0 : 0.004;
      await _time.wait(1);
      rig.sway = 0.0008;
      sound.play('sniper');
      await _time.wait(0.3);
      onScope?.call(true, true);
      rig.shake(0.3);
      if (hit!) {
        target.shot(Vector3(rnd(-0.3, 0.3), 0, -1));
        _fx.spray(target.head(0), 8, 0x6b6f76, speed: 3.5, scale: 0.45);
        sound.play('impact', gain: 0.7);
        await _time.wait(1.4);
      } else {
        final x = target.home.x + (rnd(0, 1) < 0.5 ? -1 : 1) * rnd(0.35, 0.7);
        final puff = Vector3(x, rnd(0.45, 0.75), target.home.z + 1.25);
        _fx
          ..dust(puff, size: 0.55)
          ..spray(puff, 6, 0x75664a, speed: 2.5, scale: 0.5);
        sound.play('ricochet', gain: 0.7);
        await _time.wait(0.45);
        target.taunt();
        onSay?.call(_jeers[rnd(0, 3.99).floor()]);
        sound.play('taunt2', gain: 0.6);
        await _time.wait(1.7);
      }
    } finally {
      onScope?.call(false, false);
      rig.sway = 0;
      shooter.aim(false);
    }
    await rig.shot('home', 1.2);
  });

  // ---- endings

  @override
  Future<void> ending({
    required String winner,
    required String reason,
    String? theirCode,
    required void Function() onVerdict,
  }) => _time.run(() async {
    _time.pace = 1;
    final loser = switch (winner) {
      'me' => Side.opp,
      'opp' => Side.me,
      _ => null,
    };
    for (final side in Side.values) {
      if (side != loser && winner != 'draw') continue;
      final f = _flags[side]!;
      _time.spawn(() => _time.tween(2.2, (t) => f.position = Vector3(0, -1.5 * Ease.inOut(t), 0)));
    }
    final k = reduced ? 0.0 : 1.0;
    if (theirCode != null) {
      final c = _crates[Side.opp]!..set(theirCode);
      c.root.visible = true;
      await rig.shot('reveal', 1.6 * k);
      sound.play('rumble');
      _fx.dust(Vector3(0, 0.2, c.root.position.z), n: 10, size: 1.4);
      final z = c.root.position.z;
      await _time.tween(1.1, (t) => c.root.position = Vector3(0, lerp(-2.4, 0, Ease.outCubic(t)), z));
      await _time.wait(0.5);
    }
    if (loser != null) {
      final home = loser == Side.me ? 'surrender' : 'victory';
      _time.spawn(() => rig.shot(home, 2.2 * k));
      _reinforce(Side.me);
      _reinforce(Side.opp);
      await _time.wait(1.8);
      for (final s in _squads[loser]!) {
        s.surrender(rnd(0, 0.7));
      }
      for (final s in _squads[loser.other]!) {
        s.cheer(40);
      }
      final flag = _white[loser]!..visible = true;
      final x = loser == Side.me ? -2.0 : 2.0, z = loser.z - loser.dir * 0.75;
      _time.spawn(() async {
        await _time.tween(2.2, (t) => flag.position = Vector3(x, -3.2 + 3.2 * Ease.outCubic(t), z));
      });
      sound.play(loser == Side.me ? 'rumble' : 'radio', gain: 0.6);
      await _time.wait(1);
      _time.spawn(() => rig.shot('${home}High', 4.4 * k));
      await _time.wait(1.2);
    } else if (winner == 'draw') {
      _time.spawn(() => rig.shot('stalemate', 2 * k));
      smoke(true, true);
      smoke(false, true);
      await _time.wait(1.6);
    } else {
      await rig.shot('far', 1.6 * k);
    }
    onVerdict();
    rig.shake(0.3);
    await _time.wait(0.5);
  });

  @override
  void salute() {
    for (final s in _squads[Side.me]!) {
      s.salute();
    }
  }

  @visibleForTesting
  Iterable<Soldier> squad(Side side) => _squads[side]!;
}
