import 'dart:async';
import 'dart:math' as math;

import 'package:engine/engine.dart';
import 'package:flutter/foundation.dart';

/// Where a match comes from. Nothing above this knows whether it is a server, the phone or a recording.
abstract class MatchSource {
  void Function(Json message)? onMessage;

  /// Played on this phone, so it can be paused and may offer help with the thinking.
  bool get local => true;
  bool get canPause => local;
  void start() {}
  void send(Json message);
  void pause() {}
  void resume() {}
  void close();
}

int wallClock() => DateTime.now().millisecondsSinceEpoch;

class _Job {
  _Job(this.at, this.run);
  int at;
  final void Function() run;
  Timer? timer;
}

/// A match against the computer, ported from the web's `LocalMatch`.
class LocalMatch extends MatchSource {
  LocalMatch(
    this.level,
    this.name, {
    this.orders = Orders.standard,
    this.battle,
    this.now = wallClock,
    this.hurry = 1,
  });
  final Level? level;
  final String name;
  final Orders orders;
  final Battle? battle;
  final int Function() now;

  /// Shortens the computer's thinking, for tests.
  final double hurry;

  late Game game = _deal();
  late Commander? _ai = level == null ? null : Commander(level!);
  final List<_Job> _jobs = [];
  final _rng = math.Random();
  Timer? _clock;
  int? _pausedAt;
  bool _closed = false, _aiming = false;
  int _turns = 0;

  Game _deal() => Game(
    code: 'SOLO',
    host: (id: 'me', name: name),
    guest: (id: 'cpu', name: level!.title),
    now: now(),
    timers: false,
    orders: battle?.orders ?? orders,
  );

  @override
  void start() {
    final t = now();
    _clock = Timer.periodic(const Duration(milliseconds: 250), (_) => tick());
    game.join('me', name, t);
    final r = game.join('cpu', level!.title, t);
    if (battle case final b?) openBattle(game, b);
    scheduleMicrotask(() {
      if (_closed) return;
      onMessage?.call({'t': 'presence', 'opp': true});
      battle == null ? _deliver(r.events) : _deliver(const []);
      _think();
    });
  }

  void _later(num ms, void Function() run) {
    final job = _Job(now() + (ms * hurry).round(), run);
    _jobs.add(job);
    if (_pausedAt == null) _arm(job);
  }

  void _arm(_Job job) {
    job.timer = Timer(Duration(milliseconds: math.max(0, job.at - now())), () {
      _jobs.remove(job);
      if (!_closed) job.run();
    });
  }

  @override
  void pause() {
    if (_pausedAt != null || _closed) return;
    _pausedAt = now();
    for (final j in _jobs) {
      j.timer?.cancel();
    }
  }

  @override
  void resume() {
    if (_pausedAt == null) return;
    final gone = now() - _pausedAt!;
    _pausedAt = null;
    game.shiftClocks(gone);
    for (final j in _jobs) {
      j.at += gone;
      _arm(j);
    }
    onMessage?.call(game.view(0, now()));
  }

  void tick() {
    if (_closed || _pausedAt != null) return;
    final ev = game.tick(now());
    if (ev.isEmpty) return;
    _deliver(ev);
    _think();
  }

  void _deliver(List<Dispatch> events) {
    for (final e in events) {
      if (e.seat == 0) {
        onMessage?.call(e.event);
      } else {
        _see(e.event);
      }
    }
    if (battle case final b?) drift(game, b);
    onMessage?.call(game.view(0, now()));
  }

  void _see(Json ev) {
    if (ev['by'] != 'me') return;
    if (ev['t'] == 'volley') _ai?.learn(ev);
    if (ev['t'] == 'power') _ai?.learnPower(ev['kind'] as String, ev['args'] as Json?, ev['result'] as bool);
  }

  void _cpu(Json msg) {
    tick();
    final r = game.act(1, msg, now());
    if (r.error == null) _deliver(r.events);
    _think();
  }

  @override
  void send(Json msg) {
    if (_closed || _pausedAt != null) return;
    switch (msg['t']) {
      case 'aim':
        return;
      case 'taunt':
        if (_rng.nextBool()) {
          _later(
            1400,
            () => onMessage?.call({
              't': 'taunt',
              'id': const [0, 2, 4, 5][_rng.nextInt(4)],
            }),
          );
        }
        return;
    }
    tick();
    final r = game.act(0, msg, now());
    if (r.error case final e?) {
      onMessage?.call({'t': 'error', 'msg': e, 're': msg['t']});
    } else {
      _deliver(r.events);
    }
    if (msg['t'] == 'rematch' && game.phase == 'over') {
      _later(700, () {
        final r = game.act(1, {'t': 'rematch'}, now());
        if (r.error != null) return;
        _ai = Commander(level!);
        _turns = 0;
        _deliver(r.events);
        _think();
      });
    } else {
      _think();
    }
  }

  void _think() {
    final g = game, cpu = g.p[1]!;
    if (g.phase == 'supply' && cpu.pick == null) {
      _later(900, () {
        if (g.phase == 'supply' && cpu.pick == null) _cpu({'t': 'pick', 'pick': hands[_rng.nextInt(3)]});
      });
    } else if (g.phase == 'deploy' && cpu.secret == null) {
      _later(g.p[0]!.secret != null ? 1200 : 5200, () {
        if (g.phase == 'deploy' && cpu.secret == null) _cpu({'t': 'deploy', 'code': randomCode()});
      });
    } else if (g.phase == 'battle' && g.turn == 1 && !_aiming) {
      _aiming = true;
      final grace = g.volleys.isEmpty ? 2600 : 5600;
      final thinking = switch (level!) {
        Level.recruit => 900,
        Level.sergeant => 1500,
        Level.general => 2200,
      };
      _later(grace + thinking * (0.6 + _rng.nextDouble() * 0.8), _fire);
    }
  }

  void _fire() {
    final g = game;
    if (g.phase != 'battle' || g.turn != 1) {
      _aiming = false;
      return;
    }
    final threat = g.volleys.where((v) => v.by == 0).fold(0, (a, v) => math.max(a, v.dead));
    final cpu = g.p[1]!;
    final use = cpu.powerAt == g.volleys.length
        ? null
        : _ai!.choosePower(cpu.supplies, threat, _turns, g.rules);
    _turns++;
    Future<void> shoot() async {
      if (g.phase == 'battle' && g.turn == 1) {
        final ai = _ai!;
        // The General weighs hundreds of codes, too long for one frame on a slow phone.
        final guess = level == Level.general && !kIsWeb && hurry == 1
            ? await compute(_ponder, ai)
            : ai.guess();
        ai.fired.add(guess);
        _aiming = false;
        if (_closed) return;
        if (_pausedAt != null) return _later(0, () => _cpu({'t': 'fire', 'guess': guess}));
        _cpu({'t': 'fire', 'guess': guess});
      } else {
        _aiming = false;
      }
    }

    if (use == null) {
      shoot();
      return;
    }
    tick();
    final r = g.act(1, {'t': 'power', 'kind': use.kind, 'digit': ?use.digit, 'pos': ?use.pos}, now());
    if (r.error == null) _deliver(r.events);
    _later(2200, shoot);
  }

  @override
  void close() {
    _closed = true;
    _clock?.cancel();
    for (final j in _jobs) {
      j.timer?.cancel();
    }
  }
}

String _ponder(Commander c) => c.guess();

/// Boot camp: the drill squad hides the drill's code and never fires back.
class DrillMatch extends LocalMatch {
  DrillMatch(String name, {super.now}) : super(null, name);
  bool _smoked = false;

  @override
  Game _deal() => Game.drill(name: name, now: now(), secret: drillCode);

  @override
  void start() => scheduleMicrotask(() {
    if (_closed) return;
    onMessage?.call({'t': 'presence', 'opp': true});
    _deliver(const []);
  });

  @override
  void send(Json msg) {
    if (msg['t'] == 'taunt') return;
    super.send(msg);
    if (msg['t'] == 'power' &&
        msg['kind'] == 'recon' &&
        !_smoked &&
        game.spent.any((p) => p.kind == 'recon')) {
      _smoked = true;
      _later(400, () => _deliver(game.drillSmoke()));
    }
  }

  @override
  void _think() {}
}

/// Every message a match sent this player, small enough to keep on the phone. The growing lists in each state are
/// prefixes of the last one's, so only their lengths are stored.
class Recording {
  final List<Json> _messages = [];
  Json? _last;
  String title = '';

  static const _lists = ['volleys', 'powers', 'oppPowers'];

  void add(Json m) {
    if (!const {
      'state',
      'rps',
      'volley',
      'power',
      'over',
      'laststand',
      'timeup',
      'restart',
      'supply',
    }.contains(m['t'])) {
      return;
    }
    if (m['t'] == 'restart') {
      _messages.clear();
      return;
    }
    if (m['t'] == 'state') {
      _last = m;
      _messages.add({...m, for (final k in _lists) k: (m[k] as List).length});
    } else {
      _messages.add(m);
    }
  }

  bool get finished => _last?['phase'] == 'over';
  Json toJson() => {
    'title': title,
    'messages': _messages,
    'lists': {for (final k in _lists) k: _last?[k] ?? const []},
  };

  static List<Json> unpack(Json j) {
    final lists = (j['lists'] as Map).cast<String, List>();
    return [
      for (final m in (j['messages'] as List).cast<Map>())
        m['t'] == 'state'
            ? {
                ...m.cast<String, Object?>(),
                for (final k in _lists)
                  k: lists[k]!.take(m[k] as int).map((x) => (x as Map).cast<String, Object?>()).toList(),
              }
            : m.cast<String, Object?>(),
    ];
  }
}

/// Plays a recording back through the same screen as a live match.
class ReplayMatch extends MatchSource {
  ReplayMatch(Json recording) : messages = Recording.unpack(recording);
  final List<Json> messages;

  @override
  void start() => scheduleMicrotask(() {
    for (final m in messages) {
      onMessage?.call(m);
    }
  });

  @override
  void send(Json message) {}
  @override
  void close() => onMessage = null;
}
