import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

enum Act { idle, raise, duck, wound, hurt, death }

const sides = {'me': 0, 'opp': 1};

Float64List _doubles(Object? json) => Float64List.fromList([for (final v in json! as List) (v as num).toDouble()]);
Int32List _ints(Object? json) => Int32List.fromList([for (final v in json! as List) v as int]);

/// A camera shot's lens, as the web game set it up.
class Lens {
  Lens(Map<String, dynamic> j, this._cx, this._cy)
      : _p = _doubles(j['pos']),
        _r = _doubles(j['right']),
        _u = _doubles(j['up']),
        _f = _doubles(j['fwd']),
        focal = (j['f'] as num).toDouble();

  final double _cx, _cy;
  final Float64List _p, _r, _u, _f;
  final double focal;

  double x = 0, y = 0;

  /// Pixels to one of the world's metres, at the point last aimed at.
  double per = 0;

  /// Finds where a point of the world lands in the frame. False when it is behind the camera.
  bool aim(double wx, double wy, double wz) {
    final a = wx - _p[0], b = wy - _p[1], c = wz - _p[2];
    final depth = _f[0] * a + _f[1] * b + _f[2] * c;
    if (depth < 0.5) return false;
    per = focal / depth;
    x = _cx + per * (_r[0] * a + _r[1] * b + _r[2] * c);
    y = _cy - per * (_u[0] * a + _u[1] * b + _u[2] * c);
    return true;
  }
}

class Clip {
  Clip(Map<String, dynamic> j)
      : fps = (j['fps'] as num).toDouble(),
        loop = j['loop'] as bool,
        frames = [for (final f in j['frames'] as List) _ints(f)];

  final double fps;
  final bool loop;

  /// The pictures of each frame, in drawing order.
  final List<Int32List> frames;

  double get length => frames.length / fps;
}

class Look {
  Look(Map<String, dynamic> j)
      : depth = (j['depth'] as num).toDouble(),
        clips = [for (final a in Act.values) (j['clips'] as Map)[a.name] == null ? null : Clip(j['clips'][a.name])];

  final double depth;
  final List<Clip?> clips;
}

class Squad {
  Squad(this.side, Map<String, dynamic> j)
      : spots = [for (final s in j['spots'] as List) _doubles(s)],
        looks = [for (final l in j['looks'] as List) Look(l)],
        cover = j['cover'] == null ? null : _ints(j['cover']);

  final int side;

  /// Where each soldier stands in the frame, and how far away.
  final List<Float64List> spots;
  final List<Look> looks;

  /// What stands between the camera and the squad: a picture and its place.
  final Int32List? cover;
}

class Gun {
  Gun(Map<String, dynamic> j)
      : x = (j['x'] as num).toDouble(),
        y = (j['y'] as num).toDouble(),
        raise = _ints(j['raise']),
        fire = _ints(j['fire']);

  final double x, y;
  final Int32List raise, fire;
}

class Shot {
  Shot(this.name, Map<String, dynamic> j, this.plate, this.sheet, double w, double h)
      : lens = Lens(j['cam'], w / 2, h / 2),
        squads = [for (final e in (j['squads'] as Map).entries) Squad(sides[e.key]!, e.value)],
        gun = j['gun'] == null ? null : Gun(j['gun']),
        crater = j['crater'] == null ? null : j['crater']['sprite'] as int,
        craterPer = j['crater'] == null ? 1 : (j['crater']['per'] as num).toDouble(),
        glow = j['dots']['glow'] as int,
        light = j['dots']['light'] as int,
        puff = j['dots']['puff'] as int,
        bank = _ints(j['dots']['bank']),
        chip = j['dots']['chip'] as int,
        digits = _ints(j['digits']['sprites']),
        digitPer = (j['digits']['per'] as num).toDouble(),
        boxes = _boxes(j['sprites'] as List);

  static Float32List _boxes(List sprites) {
    final out = Float32List(sprites.length * 6);
    for (var i = 0; i < sprites.length; i++) {
      out.setAll(i * 6, _doubles(sprites[i]));
    }
    return out;
  }

  final String name;
  final ui.Image plate, sheet;
  final Lens lens;
  final List<Squad> squads;
  final Gun? gun;
  final int? crater;
  final double craterPer;
  final int glow, light, puff, chip;
  final Int32List bank, digits;
  final double digitPer;

  /// Six numbers a picture: left, top, width and height on the sheet, then where its corner sits
  /// from the point it is drawn at.
  final Float32List boxes;
}

/// Every picture and number the battle needs.
class Book {
  Book._(this.w, this.h, this.mx, this.my, this.shots, this.muzzles);

  static const names = ['home', 'launch', 'enemyFront', 'sky', 'homeFront'];

  static Future<Book> load(AssetBundle bundle) async {
    final j = jsonDecode(await bundle.loadString('assets/battle/battle.json')) as Map<String, dynamic>;
    Future<ui.Image> picture(String name) async {
      final bytes = await bundle.loadBuffer('assets/battle/$name.webp');
      final codec = await ui.instantiateImageCodecFromBuffer(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    }

    final images = await Future.wait([
      for (final n in names) ...[picture(n), picture('${n}_sheet')],
    ]);
    final w = (j['w'] as num).toDouble(), h = (j['h'] as num).toDouble();
    return Book._(
      w,
      h,
      (j['mx'] as num).toDouble(),
      (j['my'] as num).toDouble(),
      {
        for (var i = 0; i < names.length; i++)
          names[i]: Shot(names[i], j['shots'][names[i]], images[i * 2], images[i * 2 + 1], w, h),
      },
      [
        for (final s in sides.keys) _doubles([...j['muzzle'][s]['pos'], ...j['muzzle'][s]['dir']]),
      ],
    );
  }

  /// The frame's size, and the spare picture around it.
  final double w, h, mx, my;
  final Map<String, Shot> shots;

  /// Each gun's mouth: a point, then a direction.
  final List<Float64List> muzzles;

  double get megabytes {
    var n = 0;
    for (final s in shots.values) {
      n += s.plate.width * s.plate.height + s.sheet.width * s.sheet.height;
    }
    return n * 4 / 1e6;
  }
}

/// A list of pictures from one sheet, drawn with a single call.
class Batch {
  Batch(this.max)
      : _move = Float32List(max * 4),
        _from = Float32List(max * 4),
        _tint = Int32List(max);

  static const white = 0xFFFFFFFF;

  final int max;
  final Float32List _move, _from;
  final Int32List _tint;
  int n = 0;

  void put(Shot shot, int sprite, double x, double y, double scale, [double turn = 0, int tint = white]) {
    if (n == max) return;
    final b = shot.boxes, s = sprite * 6, k = n * 4;
    final c = turn == 0 ? scale : scale * math.cos(turn);
    final d = turn == 0 ? 0.0 : scale * math.sin(turn);
    final ax = b[s + 4], ay = b[s + 5];
    _move[k] = c;
    _move[k + 1] = d;
    _move[k + 2] = x + c * ax - d * ay;
    _move[k + 3] = y + d * ax + c * ay;
    _from[k] = b[s];
    _from[k + 1] = b[s + 1];
    _from[k + 2] = b[s] + b[s + 2];
    _from[k + 3] = b[s + 1] + b[s + 3];
    _tint[n++] = tint;
  }

  void draw(ui.Canvas canvas, ui.Image sheet, ui.Paint paint) {
    if (n == 0) return;
    canvas.drawRawAtlas(
      sheet,
      Float32List.sublistView(_move, 0, n * 4),
      Float32List.sublistView(_from, 0, n * 4),
      Int32List.sublistView(_tint, 0, n),
      ui.BlendMode.modulate,
      null,
      paint,
    );
  }
}
