import 'dart:math' as math;

import 'rules.dart';

/// Milliseconds, as in `web/src/shared/game.js`.
abstract final class Times {
  static const lobby = 180000, supply = 30000, deploy = 75000;
  static const graceRps = 4200, graceBattle = 2500, graceVolley = 5600;
  static const powerFloor = 20000, maxTimeouts = 3;
}

const drillName = 'Drill squad';

/// An event and the seat it goes to. Events are the same JSON the server sends.
typedef Dispatch = ({int seat, Json event});

class Reply {
  const Reply(this.events, {this.error, this.seat});
  const Reply.error(String this.error) : events = const [], seat = null;
  final List<Dispatch> events;
  final String? error;
  final int? seat;
}

class Seat {
  Seat(this.id, this.name);
  final String id, name;
  bool joined = false, smoke = false;
  String? pick, secret;
  int supplies = 0, powerAt = -1, timeouts = 0;

  void _reset() {
    pick = secret = null;
    supplies = timeouts = 0;
    powerAt = -1;
    smoke = false;
  }

  Json toJson() => {
    'id': id, 'name': name, 'joined': joined, 'pick': pick, 'secret': secret, //
    'supplies': supplies, 'powerAt': powerAt, 'smoke': smoke, 'timeouts': timeouts,
  };

  factory Seat.fromJson(Map j) => Seat(j['id'], j['name'])
    ..joined = j['joined']
    ..pick = j['pick']
    ..secret = j['secret']
    ..supplies = j['supplies']
    ..powerAt = j['powerAt']
    ..smoke = j['smoke']
    ..timeouts = j['timeouts'];
}

class Volley {
  const Volley(this.by, this.round, String this.guess, this.dead, this.injured, this.smoked);
  const Volley.miss(this.by, this.round) : guess = null, dead = 0, injured = 0, smoked = false;
  final int by, round, dead, injured;
  final String? guess;
  final bool smoked;
  bool get miss => guess == null;

  Json toJson() => miss
      ? {'by': by, 'miss': true, 'round': round}
      : {'by': by, 'guess': guess, 'dead': dead, 'injured': injured, 'smoked': smoked, 'round': round};

  factory Volley.fromJson(Map j) => j['miss'] == true
      ? Volley.miss(j['by'], j['round'])
      : Volley(j['by'], j['round'], j['guess'], j['dead'], j['injured'], j['smoked']);

  Json view(int seat) {
    final who = by == seat ? 'me' : 'opp';
    if (miss) return {'by': who, 'miss': true, 'round': round};
    if (who == 'me' && smoked) {
      return {'by': who, 'guess': guess, 'hits': dead + injured, 'smoked': true, 'round': round};
    }
    return {'by': who, 'guess': guess, 'dead': dead, 'injured': injured, 'smoked': smoked, 'round': round};
  }
}

class Power {
  const Power(this.by, this.kind, this.args, this.result, this.at);
  final int by, at;
  final String kind;
  final Json? args;
  final bool result;
  Json toJson() => {'by': by, 'kind': kind, 'args': args, 'result': result, 'at': at};
  factory Power.fromJson(Map j) =>
      Power(j['by'], j['kind'], (j['args'] as Map?)?.cast<String, Object?>(), j['result'], j['at']);
}

typedef Best = ({int dead, int injured, int shot});
Json _bestJson(Best b) => {'dead': b.dead, 'injured': b.injured, 'shot': b.shot};

/// [winner] is a seat, -1 for a stalemate, or null when no match was played.
typedef Result = ({int? winner, String reason, int at, List<Best>? best});

class Game {
  /// [orders] are the rules of a friend room or a match against the computer; a quick match brings
  /// [offers], one set per seat, and the supply draw decides whose stand.
  Game({
    required this.code,
    required ({String id, String name}) host,
    ({String id, String name})? guest,
    required int now,
    this.timers = true,
    Object? orders,
    List<Object?>? offers,
  }) : created = now,
       p = [Seat(host.id, host.name), guest == null ? null : Seat(guest.id, guest.name)],
       orders = offers == null ? Orders.clean(orders) : null,
       offers = offers?.map(Orders.clean).toList(),
       deadline = timers ? now + Times.lobby : null;

  /// Training: the enemy squad hides a code and never fires back.
  factory Game.drill({required String name, required int now, String? secret, String? mine}) {
    final g = Game(
      code: 'DRILL',
      host: (id: 'me', name: name),
      guest: (id: 'drill', name: drillName),
      now: now,
      timers: false,
    );
    g.isDrill = true;
    for (final s in g.p) {
      s!.joined = true;
    }
    g.p[1]!.secret = secret ?? randomCode();
    g.p[0]!
      ..secret = mine ?? randomCode()
      ..supplies = powers.length;
    g.phase = 'battle';
    g.started = now;
    return g;
  }

  final String code;
  final int created;
  final bool timers;
  final List<Seat?> p;
  Orders? orders;
  final List<Orders>? offers;
  bool isDrill = false;
  int? stand, clockEnd, deadline, started;
  bool timeUp = false, lastStand = false, recorded = false;
  String phase = 'lobby';
  int rpsRound = 0, first = 0, turn = 0, round = 1, match = 1;
  List<Volley> volleys = [];
  List<Power> spent = [];
  Result? result;
  List<bool> rematch = [false, false];

  Orders get rules => orders ?? Orders.standard;
  int get turnMs => turnSeconds[rules.minutes]! * 1000;
  int get clockMs => rules.minutes * 60000;

  int? _later(int now, int ms) => timers ? now + ms : null;

  Reply join(String id, String name, int now) {
    var s = p.indexWhere((x) => x?.id == id);
    if (s < 0) {
      if (p[1] != null || phase != 'lobby') return const Reply.error('This room is already full');
      p[1] = Seat(id, name);
      s = 1;
    }
    final ev = <Dispatch>[];
    if (!p[s]!.joined) {
      p[s]!.joined = true;
      ev.add((seat: 1 - s, event: {'t': 'joined', 'name': p[s]!.name}));
    }
    if (phase == 'lobby' && p[0]!.joined && (p[1]?.joined ?? false)) _startSupply(now, ev);
    return Reply(ev, seat: s);
  }

  void _both(List<Dispatch> ev, Json Function(int s) make) {
    for (final s in const [0, 1]) {
      ev.add((seat: s, event: make(s)));
    }
  }

  static String _who(int who, int s) => who == s ? 'me' : 'opp';

  void _startSupply(int now, List<Dispatch> ev) {
    phase = 'supply';
    deadline = _later(now, 1500 + Times.supply);
    _both(ev, (s) => {'t': 'supply'});
  }

  void _resolveRps(int now, List<Dispatch> ev) {
    final r = rps(p[0]!.pick!, p[1]!.pick!);
    rpsRound++;
    if (r == 0) {
      _both(ev, (s) => {'t': 'rps', 'me': p[s]!.pick, 'opp': p[1 - s]!.pick, 'result': 'draw'});
      p[0]!.pick = p[1]!.pick = null;
      deadline = _later(now, Times.graceRps + Times.supply);
      return;
    }
    final w = r == 1 ? 0 : 1;
    if (offers != null) {
      orders = offers![w];
      stand = w;
    }
    // The winner takes the crates in the orders, the loser one fewer and the first shot. With every
    // supply off there are no crates, and the first shot is the prize.
    final o = rules;
    p[w]!.supplies = o.anySupply ? o.crates : 0;
    p[1 - w]!.supplies = o.anySupply ? o.crates - 1 : 0;
    first = o.anySupply ? 1 - w : w;
    turn = first;
    _both(
      ev,
      (s) => {
        't': 'rps',
        'me': p[s]!.pick,
        'opp': p[1 - s]!.pick,
        'result': s == w ? 'win' : 'lose',
        'supplies': {'me': p[s]!.supplies, 'opp': p[1 - s]!.supplies},
        'first': _who(first, s),
        'orders': o.toJson(),
        'stand': offers == null ? null : _who(w, s),
      },
    );
    phase = 'deploy';
    deadline = _later(now, Times.graceRps + Times.deploy);
  }

  void _startBattle(int now, List<Dispatch> ev) {
    phase = 'battle';
    turn = first;
    round = 1;
    lastStand = false;
    started = now;
    clockEnd = now + Times.graceBattle + clockMs;
    timeUp = false;
    deadline = _later(now, Times.graceBattle + turnMs);
    _both(ev, (s) => {'t': 'battle', 'first': _who(first, s)});
  }

  Json _resultView(int s) {
    final r = result!;
    return {
      'winner': switch (r.winner) {
        -1 => 'draw',
        null => 'none',
        final w => _who(w, s),
      },
      'reason': r.reason,
      'codes': {'me': p[s]?.secret, 'opp': p[1 - s]?.secret},
      if (r.best case final b?) 'best': {'me': _bestJson(b[s]), 'opp': _bestJson(b[1 - s])},
    };
  }

  /// Each side's best volley by its true score, and the shot on which it was first reached.
  List<Best> bestVolleys() => [
    for (final s in const [0, 1]) _best(s),
  ];

  Best _best(int s) {
    Best best = (dead: 0, injured: 0, shot: 0);
    var n = 0;
    for (final v in volleys) {
      if (v.by != s) continue;
      n++;
      if (v.miss) continue;
      if (v.dead > best.dead || (v.dead == best.dead && v.injured > best.injured)) {
        best = (dead: v.dead, injured: v.injured, shot: n);
      }
    }
    return best;
  }

  /// Time is up: more dead wins, then more injured, then fewer shots to get there.
  ({int winner, List<Best> best}) closest() {
    final best = bestVolleys();
    final [a, b] = best;
    var winner = -1;
    if (a.dead != b.dead) {
      winner = a.dead > b.dead ? 0 : 1;
    } else if (a.injured != b.injured) {
      winner = a.injured > b.injured ? 0 : 1;
    } else if (a.dead + a.injured > 0 && a.shot != b.shot) {
      winner = a.shot < b.shot ? 0 : 1;
    }
    return (winner: winner, best: best);
  }

  void _finishTime(int now, List<Dispatch> ev) {
    final c = closest();
    _finish(c.winner, 'time', now, ev, c.best);
  }

  void _finish(int? winner, String reason, int now, List<Dispatch> ev, [List<Best>? best]) {
    phase = 'over';
    result = (winner: winner, reason: reason, at: now, best: best);
    deadline = null;
    _both(ev, (s) => {'t': 'over', ..._resultView(s)});
  }

  void _volley(int s, String? guess, int now, List<Dispatch> ev) {
    final o = 1 - s;
    final opp = p[o]!;
    final Volley v;
    if (guess == null) {
      v = Volley.miss(s, round);
    } else {
      final r = score(guess, opp.secret!);
      v = Volley(s, round, guess, r.dead, r.injured, opp.smoke && r.dead < 4);
      opp.smoke = false;
    }
    volleys.add(v);
    ev.add((seat: s, event: {'t': 'volley', ...v.view(s)}));
    ev.add((seat: o, event: {'t': 'volley', ...v.view(o)}));

    final cracked = v.dead == 4;
    if (isDrill) {
      p[s]!.smoke = false;
      if (cracked) return _finish(s, 'cracked', now, ev);
      round++;
      return;
    }
    if (cracked && s == first) {
      lastStand = true;
      turn = o;
      deadline = _later(now, Times.graceVolley + turnMs);
      _both(ev, (x) => {'t': 'laststand', 'by': _who(s, x)});
      return;
    }
    if (cracked) return _finish(lastStand ? -1 : s, 'cracked', now, ev);
    if (s != first) {
      if (lastStand) return _finish(first, 'cracked', now, ev);
      // The second shot of a round closes it; if the clock ran out meanwhile, the match ends here.
      if (timeUp || (clockEnd != null && now >= clockEnd!)) return _finishTime(now, ev);
      round++;
    }
    turn = o;
    deadline = _later(now, Times.graceVolley + turnMs);
  }

  void _reset(int now, List<Dispatch> ev) {
    for (final s in p) {
      s!._reset();
    }
    rpsRound = first = turn = 0;
    round = 1;
    lastStand = recorded = timeUp = false;
    volleys = [];
    spent = [];
    result = null;
    rematch = [false, false];
    match++;
    started = clockEnd = null;
    if (offers != null) orders = stand = null;
    _both(ev, (s) => {'t': 'restart'});
    _startSupply(now, ev);
  }

  Reply act(int s, Map? msg, int now) {
    final ev = <Dispatch>[];
    final me = p[s];
    final o = 1 - s;
    final opp = p[o];
    if (me == null) return const Reply.error('Not in this room');
    switch (msg?['t']) {
      case 'pick':
        final pick = msg!['pick'];
        if (phase != 'supply') return const Reply.error('Not now');
        if (!hands.contains(pick)) return const Reply.error('Pick rock, paper or scissors');
        if (me.pick != null) return const Reply.error('Already picked');
        me.pick = pick as String;
        ev.add((seat: o, event: {'t': 'picked'}));
        if (opp!.pick != null) _resolveRps(now, ev);
      case 'deploy':
        final code = msg!['code'];
        if (phase != 'deploy') return const Reply.error('Not now');
        if (!isCode(code)) return const Reply.error('Four different digits');
        if (me.secret != null) return const Reply.error('Your code is already locked');
        me.secret = code as String;
        ev.add((seat: o, event: {'t': 'ready'}));
        if (opp!.secret != null) _startBattle(now, ev);
      case 'power':
        return _power(s, msg!, now);
      case 'fire':
        final guess = msg!['guess'];
        if (phase != 'battle' || turn != s) return const Reply.error('Not your turn');
        if (!isCode(guess)) return const Reply.error('Four different digits');
        me.timeouts = 0;
        _volley(s, guess as String, now, ev);
      case 'rematch':
        if (phase != 'over') return const Reply.error('Not now');
        if (opp == null || !const ['cracked', 'timeout', 'left', 'time'].contains(result!.reason)) {
          return const Reply.error('No rematch for this one');
        }
        if (offers != null && msg!['orders'] != null) offers![s] = Orders.clean(msg['orders']);
        rematch[s] = true;
        ev.add((seat: o, event: {'t': 'rematch'}));
        if (rematch[0] && rematch[1]) _reset(now, ev);
      case 'leave':
        if (phase == 'over') return Reply(ev);
        phase == 'lobby' ? _finish(null, 'cancelled', now, ev) : _finish(o, 'left', now, ev);
      default:
        return const Reply.error('Unknown message');
    }
    return Reply(ev);
  }

  Reply _power(int s, Map msg, int now) {
    final me = p[s]!;
    final kind = msg['kind'];
    if (phase != 'battle' || turn != s) return const Reply.error('Not your turn');
    if (kind is! String || !powers.contains(kind)) return const Reply.error('Unknown supply');
    if (!rules.allows(kind)) return Reply.error('${powerNames[kind]} is off in this match');
    if (me.supplies < 1) return const Reply.error('No crates left');
    if (!isDrill && me.powerAt == volleys.length) return const Reply.error('One supply per turn');
    final theirs = p[1 - s]!.secret!;
    final d = '${msg['digit']}';
    final digit = d.length == 1 && '0123456789'.contains(d);
    Json? args;
    var result = true;
    switch (kind) {
      case 'recon':
        if (!digit) return const Reply.error('Pick a digit');
        args = {'digit': d};
        result = theirs.contains(d);
      case 'sniper':
        final pos = msg.containsKey('pos') ? jsNumber(msg['pos']) : double.nan;
        if (!digit || !const [0, 1, 2, 3].contains(pos)) {
          return const Reply.error('Pick a digit and a position');
        }
        args = {'digit': d, 'pos': pos.toInt()};
        result = theirs[pos.toInt()] == d;
      default:
        if (me.smoke) return const Reply.error('Your smoke is already up');
        me.smoke = true;
    }
    me.supplies--;
    me.powerAt = volleys.length;
    spent.add(Power(s, kind, args, result, volleys.length));
    if (timers) deadline = math.max(deadline!, now + Times.powerFloor);
    return Reply([
      (seat: s, event: {'t': 'power', 'by': 'me', 'kind': kind, 'args': args, 'result': result}),
      (seat: 1 - s, event: {'t': 'power', 'by': 'opp', 'kind': kind}),
    ]);
  }

  /// The drill squad's one move, so the next volley reports only its hits.
  List<Dispatch> drillSmoke() {
    if (!isDrill || phase != 'battle' || p[1]!.smoke) return [];
    p[1]!.smoke = true;
    spent.add(Power(1, 'smoke', null, true, volleys.length));
    return [
      (seat: 0, event: {'t': 'power', 'by': 'opp', 'kind': 'smoke'}),
    ];
  }

  /// Plays out whatever deadline has passed: a random hand, an assigned code, a misfire or a forfeit.
  /// When the match clock runs out mid-round, the round is played out first.
  List<Dispatch> tick(int now, [Rng rng = systemRng]) {
    final ev = <Dispatch>[];
    if (phase == 'battle' && clockEnd != null && now >= clockEnd! && !timeUp) {
      timeUp = true;
      if (turn == first && !lastStand) {
        _finishTime(now, ev);
        return ev;
      }
      _both(ev, (s) => {'t': 'timeup', 'by': _who(turn, s)});
    }
    if (!timers || deadline == null || now < deadline!) return ev;
    switch (phase) {
      case 'lobby':
        _finish(null, 'noshow', now, ev);
      case 'supply':
        for (final s in p) {
          s!.pick ??= hands[(rng() * 3).floor()];
        }
        _resolveRps(now, ev);
      case 'deploy':
        for (final s in const [0, 1]) {
          if (p[s]!.secret != null) continue;
          p[s]!.secret = randomCode(rng);
          ev.add((seat: s, event: {'t': 'assigned', 'code': p[s]!.secret}));
        }
        _startBattle(now, ev);
      case 'battle':
        final s = turn;
        p[s]!.timeouts++;
        p[s]!.timeouts >= Times.maxTimeouts ? _finish(1 - s, 'timeout', now, ev) : _volley(s, null, now, ev);
    }
    return ev;
  }

  /// Moves every running clock on, so a match against the computer stands still while paused.
  void shiftClocks(int ms) {
    if (clockEnd != null) clockEnd = clockEnd! + ms;
    if (deadline != null) deadline = deadline! + ms;
  }

  /// The earliest moment [tick] has work to do.
  int? get nextWake {
    final at = [if (timers) ?deadline, if (phase == 'battle' && !timeUp) ?clockEnd];
    return at.isEmpty ? null : at.reduce(math.min);
  }

  Json view(int s, int now) {
    final me = p[s]!;
    final opp = p[1 - s];
    return {
      't': 'state',
      'code': code, 'phase': phase, 'now': now, 'deadline': deadline, 'match': match, //
      'orders': orders?.toJson(),
      'offers': offers == null ? null : {'me': offers![s].toJson(), 'opp': offers![1 - s].toJson()},
      'stand': stand == null ? null : _who(stand!, s),
      'clock': clockEnd, 'timeUp': timeUp, 'turnMs': turnMs, //
      'me': {
        'name': me.name, 'supplies': me.supplies, 'secret': me.secret, 'pick': me.pick, 'smoke': me.smoke, //
        'powerUsed': me.powerAt == volleys.length,
      },
      'opp': opp == null
          ? null
          : {
              'name': opp.name, 'supplies': opp.supplies, 'ready': opp.secret != null, //
              'picked': opp.pick != null, 'joined': opp.joined, 'smoke': opp.smoke,
            },
      'turn': phase == 'battle' ? _who(turn, s) : null,
      'first': _who(first, s),
      'round': round,
      'lastStand': lastStand,
      'volleys': [for (final v in volleys) v.view(s)],
      'powers': [
        for (final x in spent)
          if (x.by == s) {'kind': x.kind, 'args': x.args, 'result': x.result, 'at': x.at},
      ],
      'oppPowers': [
        for (final x in spent)
          if (x.by != s) {'kind': x.kind, 'at': x.at},
      ],
      'result': result == null ? null : _resultView(s),
      'rematch': {'me': rematch[s], 'opp': rematch[1 - s]},
    };
  }

  /// The whole match, secrets included, in the same shape as the web engine's state.
  Json toJson() => {
    'code': code, 'created': created, 'timers': timers, //
    'orders': orders?.toJson(),
    'offers': offers?.map((o) => o.toJson()).toList(),
    'stand': stand, 'clockEnd': clockEnd, 'timeUp': timeUp, //
    'p': [for (final s in p) s?.toJson()],
    'phase': phase, 'rpsRound': rpsRound, 'first': first, 'turn': turn, 'round': round, //
    'lastStand': lastStand,
    'volleys': [for (final v in volleys) v.toJson()],
    'powers': [for (final x in spent) x.toJson()],
    'deadline': deadline,
    'result': result == null
        ? null
        : {
            'winner': result!.winner,
            'reason': result!.reason,
            'at': result!.at,
            if (result!.best case final b?) 'best': b.map(_bestJson).toList(),
          },
    'rematch': [...rematch],
    'match': match, 'started': started, 'recorded': recorded, //
    if (isDrill) 'drill': true,
  };

  Game.fromJson(Map j)
    : code = j['code'],
      created = j['created'],
      timers = j['timers'],
      p = [for (final s in j['p'] as List) s == null ? null : Seat.fromJson(s)],
      orders = j['orders'] == null ? null : Orders.clean(j['orders']),
      offers = (j['offers'] as List?)?.map(Orders.clean).toList() {
    isDrill = j['drill'] == true;
    stand = j['stand'];
    clockEnd = j['clockEnd'];
    deadline = j['deadline'];
    started = j['started'];
    timeUp = j['timeUp'];
    lastStand = j['lastStand'];
    recorded = j['recorded'];
    phase = j['phase'];
    rpsRound = j['rpsRound'];
    first = j['first'];
    turn = j['turn'];
    round = j['round'];
    match = j['match'];
    volleys = [for (final v in j['volleys'] as List) Volley.fromJson(v)];
    spent = [for (final x in j['powers'] as List) Power.fromJson(x)];
    rematch = (j['rematch'] as List).cast<bool>().toList();
    if (j['result'] case final Map r) {
      result = (
        winner: r['winner'],
        reason: r['reason'],
        at: r['at'],
        best: (r['best'] as List?)
            ?.map<Best>((b) => (dead: b['dead'], injured: b['injured'], shot: b['shot']))
            .toList(),
      );
    }
  }
}
