import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

enum Mood { silent, menu, calm, battle, tension }

const _takes = {
  'boom': 4,
  'burst': 4,
  'impact': 3,
  'injured': 4,
  'death': 8,
  'toll': 4,
  'drum': 3,
  'step': 3,
};
const _single = [
  'boom_far',
  'impact_far',
  'sniper_far',
  'misfire_far',
  'whistle_in',
  'whistle_out',
  'tick_hi',
  'tick_lo',
  'plane', //
  'thud',
  'siren',
  'stamp',
  'clack',
  'lock',
  'pop',
  'clash',
  'shatter',
  'misfire',
  'ricochet',
  'reinforce',
  'del',
  'error',
  'click',
  'paper',
  'paperOff',
  'knock',
  'ring',
  'crank',
  'morse',
  'unfurl',
  'hover',
  'rumble',
  'bugle',
  'radio',
  'aim',
  'recon',
  'yes',
  'no',
  'sniper',
  'smoke',
  'shutter',
  'flare',
  'fanfare',
  'taps',
  'horn',
  'found',
];

/// The web game's synthesised sounds, played from files. Every call is safe before loading or without a device.
class Sound {
  final Map<String, AudioSource> _sources = {};
  final Map<String, SoundHandle> _loops = {};
  final _rng = math.Random();
  bool _ready = false, _quiet = false;
  double _effects = 1, _music = 1, _ambience = 1;
  Mood _mood = Mood.silent;
  String _place = 'corner';

  Future<void> load() async {
    const mute = bool.fromEnvironment('MUTE') || kDebugMode && bool.fromEnvironment('FLUTTER_TEST');
    if (_ready || mute) return;
    try {
      final so = SoLoud.instance;
      await so.init(bufferSize: 1024).timeout(const Duration(seconds: 8));
      final names = [
        ..._single,
        for (final e in _takes.entries)
          for (var i = 0; i < e.value; i++) '${e.key}$i',
        for (var i = 0; i < 10; i++) 'key$i',
        for (var i = 0; i < 6; i++) 'taunt$i',
        'music_menu', 'music_battle', 'music_tension', 'amb_night', 'amb_stove', 'amb_static', //
      ];
      await Future.wait([
        for (final n in names) so.loadAsset('assets/sounds/$n.ogg').then((s) => _sources[n] = s),
      ]);
      _ready = true;
      _score();
    } catch (e) {
      debugPrint('Sound is off: $e');
    }
  }

  void play(String name, {double pan = 0, double gain = 1, bool far = false, int? take}) {
    if (!_ready || _quiet || _effects == 0) return;
    var key = far && _sources.containsKey('${name}_far') ? '${name}_far' : name;
    if (_takes[key] case final n?) key = '$key${(take ?? _rng.nextInt(n)) % n}';
    final source = _sources[key];
    if (source == null) return;
    final quiet = far && !key.endsWith('_far') ? 0.5 : 1.0;
    try {
      SoLoud.instance.play(source, volume: gain * _effects * quiet, pan: pan.clamp(-1.0, 1.0));
    } catch (e) {
      debugPrint('Sound $key: $e');
    }
  }

  void levels({required double effects, required double music, required double ambience}) {
    _effects = effects;
    _music = music;
    _ambience = ambience;
    _score();
  }

  set mood(Mood m) {
    if (m == _mood) return;
    _mood = m;
    _score();
  }

  set place(String p) {
    if (p == _place) return;
    _place = p;
    _score();
  }

  /// Silences everything while the app is away or a match is paused.
  set quiet(bool on) {
    _quiet = on;
    if (!_ready) return;
    try {
      for (final h in _loops.values) {
        SoLoud.instance.setPause(h, on);
      }
    } catch (_) {}
  }

  void _score() {
    if (!_ready) return;
    final music = switch (_mood) {
      Mood.menu => 'music_menu',
      Mood.battle => 'music_battle',
      Mood.tension => 'music_tension',
      _ => null,
    };
    final inside = _mood == Mood.menu && const {'war', 'map', 'signals'}.contains(_place);
    final ambience = _mood == Mood.silent ? null : (inside ? 'amb_stove' : 'amb_night');
    final wanted = {
      ?music: _music,
      ?ambience: _ambience,
      if (_mood == Mood.menu && _place == 'radio') 'amb_static': _ambience,
    };
    const fade = Duration(milliseconds: 700);
    final so = SoLoud.instance;
    try {
      for (final k in [..._loops.keys]) {
        if (wanted.containsKey(k)) continue;
        final h = _loops.remove(k)!;
        so.fadeVolume(h, 0, fade);
        so.scheduleStop(h, fade);
      }
      for (final MapEntry(:key, :value) in wanted.entries) {
        final source = _sources[key];
        if (source == null) continue;
        final h = _loops[key] ??= so.play(source, volume: 0, looping: true, paused: _quiet);
        so.fadeVolume(h, value, fade);
      }
    } catch (e) {
      debugPrint('Score: $e');
    }
  }
}
