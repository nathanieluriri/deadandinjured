import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import 'fx.dart';
import 'palette.dart';
import 'stage.dart';
import 'terrain.dart';

const _gravity = 15.0, _pivot = 0.8, _size = 0.86;
final _up = Vector3(0, 1, 0);

enum _State { idle, duck, wounded, surrender, cheer, act, rise, dead, sink, gone }

/// A helmet or rifle: worn on its bone, or thrown clear and lying on the field.
class _Loose {
  _Loose(Scene scene, this.worn) : free = worn.clone() {
    free.visible = false;
    scene.add(free);
  }
  final Node worn, free;
  Vector3 _pos = Vector3.zero(), _vel = Vector3.zero(), _spin = Vector3.zero();
  Quaternion _turn = Quaternion.identity();
  double _scale = 1;
  bool on = true, _rest = false;

  void launch(Vector3 vel, double spin) {
    final m = worn.globalTransform;
    _pos = m.getTranslation();
    _scale = m.getMaxScaleOnAxis();
    _turn = Quaternion.fromRotation(m.getRotation()..scaleBy(1 / _scale));
    _vel = vel;
    _spin = Vector3(rnd(-spin, spin), rnd(-spin, spin), rnd(-spin, spin));
    on = _rest = false;
    worn.visible = false;
    free.visible = true;
    _place();
  }

  void wear() {
    on = true;
    worn.visible = true;
    free.visible = false;
  }

  void _place() => free.localTransform = Matrix4.compose(_pos, _turn, Vector3.all(_scale));

  void update(double dt) {
    if (on || _rest) return;
    _vel.y -= _gravity * dt;
    _pos.addScaled(_vel, dt);
    final w = _spin.length;
    if (w > 0.01) _turn = (Quaternion.axisAngle(_spin / w, w * dt) * _turn)..normalize();
    final g = groundHeight(_pos.x, _pos.z) + 0.12;
    if (_pos.y < g) {
      _pos.y = g;
      if (_vel.y < -2) {
        _vel.setValues(_vel.x * 0.5, _vel.y * -0.35, _vel.z * 0.5);
        _spin.scale(0.5);
      } else {
        _rest = true;
      }
    }
    _place();
  }
}

extension on Matrix3 {
  void scaleBy(double k) {
    for (var i = 0; i < 9; i++) {
      storage[i] *= k;
    }
  }
}

/// One of the eight men, ported from the web's `army.js`.
class Soldier {
  Soldier(Scene scene, this.side, this.index, this._man, Node bandage, this.onLand)
    : home = Vector3(-3 + index * 2, 0, side.z) {
    for (final name in const [
      'Idle',
      'Idle_Shoot',
      'Duck',
      'HitReact',
      'Death',
      'Jump_Idle',
      'Jump_Land',
      'No',
      'Wave',
      'HandsUp',
      'Hurt', //
    ]) {
      final a = _man.findAnimationByName(name);
      if (a == null) continue;
      _clips[name] = _man.createAnimationClip(a)
        ..weight = 0
        ..loop = const {'Idle', 'Wave', 'Jump_Idle'}.contains(name);
      _lengths[name] = a.endTime;
    }
    _pose.add(_man);
    _root.add(_pose);
    scene.add(_root);
    final head = _man.getChildByName('Head')!;
    final helmet = _man.getChildByName('helmet')!;
    _helmet = _Loose(scene, helmet);
    _rifle = _Loose(scene, _man.getChildByName('rifle')!);
    _head = head;
    _helmetFit = helmet.localTransform.clone();
    final fit = _helmetFit.getMaxScaleOnAxis();
    _band = Node(
      localTransform: Matrix4.compose(
        _helmetFit.getTranslation() - _up * (0.17 / _size),
        Quaternion.identity(),
        Vector3.all(0.26 / _size),
      ),
    )..add(bandage);
    _band.visible = false;
    head.add(_band);
    _unit = fit;
    _pos = home.clone();
    _yaw = side.facing;
    stance(0);
    _place();
  }

  final Side side;
  final int index;
  final Vector3 home;
  final Node _man;
  final void Function(Soldier) onLand;
  final _root = Node(name: 'soldier'), _pose = Node(name: 'pose');
  final Map<String, AnimationClip> _clips = {};
  final Map<String, double> _lengths = {};
  late final _Loose _helmet, _rifle;
  late final Node _head, _band;
  late final Matrix4 _helmetFit;
  late final double _unit;
  Node? _rank;

  _State _state = _State.idle;
  String _clip = '';
  double _fade = 0.2,
      _t = 0,
      _yaw = 0,
      _spinVel = 0,
      _flip = 0,
      _flipTo = 0,
      _air = 0.3,
      _scale = 1,
      _cheer = 3.5;
  double _speed = 1;
  late Vector3 _pos;
  Vector3 _vel = Vector3.zero();
  bool _aiming = false, _aimed = false, _landed = false, _risen = false, hidden = false;
  int _bounces = 0;
  void Function()? _next;
  final double _phase = rnd(0, 20);

  bool get alive => _state != _State.dead && _state != _State.sink && _state != _State.gone;
  Vector3 get pos => _pos;
  Vector3 head([double lift = 0.55]) => _head.globalTransform.getTranslation() + _up * lift;

  void _set(_State s) {
    _state = s;
    _t = 0;
  }

  void _play(String name, {double fade = 0.22, double speed = 1, double at = 0, bool hold = false}) {
    final c = _clips[name];
    if (c == null) return;
    c
      ..seek(at)
      ..playbackTimeScale = speed
      ..playing = !hold;
    _clip = name;
    _fade = fade;
    _speed = speed;
    if (fade <= 0) {
      for (final e in _clips.entries) {
        e.value.weight = e.key == name ? 1 : 0;
      }
    }
  }

  bool get _done {
    final c = _clips[_clip];
    return c == null || !c.playing || _t * _speed >= _lengths[_clip]! - 0.02;
  }

  void stance([double fade = 0.3]) {
    _aimed = _aiming;
    if (_aiming) {
      _play('Idle_Shoot', fade: fade, at: 0.05, hold: true);
    } else {
      _play('Idle', fade: fade, at: rnd(0, 1.4), speed: rnd(0.85, 1.08));
    }
  }

  void aim(bool on) => _aiming = on;

  void _once(_State s, String clip, double fade, double speed) {
    _set(s);
    _play(clip, fade: fade, speed: speed);
  }

  void duck() {
    if (alive) _once(_State.duck, 'Duck', 0.1, rnd(1.2, 1.4));
  }

  void wound() {
    if (!alive) return;
    _once(_State.wounded, 'HitReact', 0.06, 1.05);
    if (_helmet.on) _knock(_helmet, 0.6, rnd(3.2, 4.2), 7);
  }

  void shot(Vector3 dir) {
    if (!alive) return;
    _once(_State.act, 'HitReact', 0.05, 0.9);
    if (_helmet.on) _knock(_helmet, 1.1, rnd(3.8, 4.8), 8, dir);
  }

  void flinch() {
    if (_state == _State.idle) _once(_State.act, 'HitReact', 0.06, 1.25);
  }

  void taunt() {
    if (alive) _once(_State.act, 'No', 0.2, 1.15);
  }

  void salute() {
    if (_state == _State.idle) _once(_State.act, 'Wave', 0.2, 1.15);
  }

  void cheer([double hold = 3.5]) {
    if (_state == _State.rise) {
      _next = () => cheer(hold);
      return;
    }
    if (!alive || _state == _State.wounded) return;
    _cheer = hold;
    _set(_State.cheer);
    _play('Wave', fade: 0.2, speed: rnd(1.25, 1.45), at: rnd(0, 1));
  }

  void surrender(double delay) {
    if (_state == _State.rise) {
      _next = () => surrender(delay);
      return;
    }
    if (!alive) return;
    _set(_State.surrender);
    _t = -delay;
  }

  void kill(Vector3 dir, bool big) {
    if (!alive) return;
    _set(_State.dead);
    _landed = false;
    _bounces = 0;
    final launch = big || rnd(0, 1) < 0.45;
    final push = launch ? rnd(2.6, 3.6) : rnd(1.2, 1.8);
    final up = launch ? rnd(5.2, 7) : rnd(1.2, 1.8);
    _vel = Vector3(dir.x * push + rnd(-0.6, 0.6), up, dir.z * push);
    _spinVel = rnd(-1, 1) * (launch ? 3.2 : 0.6);
    _flipTo = big && launch && rnd(0, 1) < 0.7 ? -2 * math.pi : 0;
    _air = 2 * up / _gravity;
    _play('Death', fade: 0.06, speed: (0.62 / (0.85 * _air)).clamp(0.55, 1.1));
    if (_helmet.on) _knock(_helmet, 1.5, rnd(4.5, 6.5), 9, dir);
    if (_rifle.on) _knock(_rifle, 1.2, rnd(3, 5), 7, dir);
  }

  void _knock(_Loose item, double push, double up, double spin, [Vector3? dir]) {
    final d = dir ?? Vector3(0, 0, side.dir);
    item.launch(Vector3(d.x * push + rnd(-1.2, 1.2), up, d.z * push + rnd(-0.8, 0.8)), spin);
  }

  void sink() {
    if (_state == _State.dead) _set(_State.sink);
  }

  void respawn(double delay) {
    _next = null;
    _set(_State.rise);
    _t = -delay;
    _risen = false;
    _flip = _flipTo = _spinVel = 0;
    _yaw = side.facing;
    _helmet.wear();
    _rifle.wear();
    if (_rank != null) _helmet.worn.visible = false;
    _band.visible = false;
    _pos = Vector3(home.x, -1.4, home.z + side.dir * 2.5);
  }

  void heal() {
    if (_state != _State.wounded) return;
    _band.visible = false;
    _helmet.wear();
    _set(_State.idle);
    stance();
  }

  void reset() {
    respawn(0);
    _pos = home.clone();
    _scale = 1;
    _aiming = false;
    _set(_State.idle);
    stance(0);
  }

  /// Stands one of their commanders on the parapet, in his cap. Null puts the soldier back in line.
  void dress(Node? cap, {Vector3? on, bool keepHelmet = false}) {
    _rank?.detach();
    _rank = null;
    if (on != null) _pos = on;
    _helmet.worn.visible = cap == null || keepHelmet;
    if (cap == null) return;
    final holder = Node(
      localTransform: _helmetFit.clone()
        ..scaleByDouble(1 / (_unit * _size), 1 / (_unit * _size), 1 / (_unit * _size), 1),
    )..add(cap);
    _head.add(holder);
    _rank = holder;
  }

  void tint(Vector4 cloth) {
    void visit(Node n) {
      for (final p in n.mesh?.primitives ?? const <MeshPrimitive>[]) {
        final m = p.material;
        if (m is PhysicallyBasedMaterial && (m.name == 'cloth' || m.name == 'helmet')) {
          m.baseColorFactor = cloth;
        }
      }
      n.children.forEach(visit);
    }

    visit(_man);
    visit(_helmet.free);
  }

  void update(double dt) {
    _t += dt;
    var lift = 0.0;
    switch (_state) {
      case _State.idle:
        if (_aiming != _aimed) stance();
      case _State.duck:
      case _State.act:
        if (_done) {
          _set(_State.idle);
          stance(0.35);
        }
      case _State.wounded:
        if (_t > 0.25) _band.visible = true;
        final stagger = math.max(0, 1 - _t * 2.5);
        _pos.z = damp(_pos.z + stagger * 1.35 * side.dir * dt, home.z, 1.5, dt);
        if (_clip == 'HitReact' && _done) _play('Hurt', fade: 0.35, hold: true);
      case _State.surrender:
        if (_t >= 0 && _clip != 'HandsUp') {
          _play('HandsUp', fade: 0.5, hold: true);
          if (_rifle.on) _knock(_rifle, 0.4, 1.2, 2, Vector3(0, 0, -side.dir));
        }
      case _State.cheer:
        lift = math.sin(_t * 7 + _phase).abs() * 0.32;
        if (_t > _cheer) {
          _set(_State.idle);
          stance();
        }
      case _State.rise:
        if (_t < 0) {
          _scale = 0;
        } else {
          _scale = 1;
          if (!_risen && _clip != 'Jump_Idle') _play('Jump_Idle', fade: 0, speed: 1.3);
          final u = math.min(1.0, _t / 0.75), from = home.z + side.dir * 2.5;
          _pos = Vector3(
            home.x,
            -1.4 * (1 - u) * (1 - u) + math.sin(u * math.pi) * 0.25,
            from + (home.z - from) * u,
          );
          if (u >= 1 && !_risen) {
            _risen = true;
            _pos = home.clone();
            _t = 0.75;
            _play('Jump_Land', fade: 0.12, speed: 1.2);
          }
          if (_risen && _t > 0.75 + _lengths['Jump_Land']! / 1.2) {
            _set(_State.idle);
            stance(0.25);
            final next = _next;
            _next = null;
            next?.call();
          }
        }
      case _State.dead:
        _fly(dt);
      case _State.sink:
        _pos.y -= dt * 1.1;
        _scale = math.max(0, 1 - _t * 1.3);
        if (_scale <= 0) _set(_State.gone);
      case _State.gone:
        break;
    }
    final k = _fade <= 0 ? 1.0 : 1 - math.exp(-dt * 4 / _fade);
    for (final e in _clips.entries) {
      final c = e.value;
      final to = e.key == _clip ? 1.0 : 0.0;
      final w = c.weight + (to - c.weight) * k;
      c.weight = w < 0.004 ? 0 : math.min(1, w);
      if (c.weight == 0 && c.playing) c.playing = false;
    }
    _helmet.update(dt);
    _rifle.update(dt);
    _place(lift);
  }

  void _fly(double dt) {
    final g = groundHeight(_pos.x, _pos.z);
    if (_pos.y > g + 0.001 || _vel.y > 0) {
      _vel.y -= _gravity * dt;
      _pos.addScaled(_vel, dt);
      _yaw += _spinVel * dt;
      if (_flipTo != 0) {
        _flip = _flipTo * math.min(1, 1 - math.pow(1 - math.min(1, _t / _air), 2));
      }
    }
    if (_pos.y <= g) {
      _pos.y = g;
      if (_vel.y < -2.5 && _bounces < 1 && _air > 0.5) {
        _bounces++;
        _vel.setValues(_vel.x * 0.45, _vel.y * -0.25, _vel.z * 0.45);
        _spinVel *= 0.4;
      } else {
        _vel.setZero();
        _spinVel = 0;
      }
      _flip = _flipTo;
      if (!_landed && _t > 0.35) {
        _landed = true;
        onLand(this);
      }
    }
  }

  void _place([double lift = 0]) {
    _root.visible = !hidden && _state != _State.gone && _scale > 0.01;
    _root.localTransform = Matrix4.compose(
      _pos + Vector3(0, lift, 0),
      Quaternion.axisAngle(_up, _yaw),
      Vector3.all(math.max(0.01, _scale)),
    );
    _pose.localTransform = Matrix4.translationValues(0, _pivot, 0)
      ..multiply(Matrix4.rotationX(_flip))
      ..translateByDouble(0, -_pivot, 0, 1)
      ..scaleByDouble(_size, _size, _size, 1);
  }
}
