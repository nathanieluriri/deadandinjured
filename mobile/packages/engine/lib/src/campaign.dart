import 'commander.dart';
import 'game.dart';
import 'rules.dart';

/// How a campaign battle bends an ordinary match. Everything defaults to off.
class Twist {
  const Twist({
    this.haze = 0,
    this.known = const [],
    this.scout,
    this.crates,
    this.theirCrates,
    this.youFirst,
  });

  /// Their squad is in smoke on every nth volley of yours: 1 is every one.
  final int haze;

  /// Spots of their code you are told before the battle.
  final List<int> known;

  /// A volley the scouts fired before you arrived, with its result on the first page of the notebook.
  final String? scout;
  final int? crates, theirCrates;
  final bool? youFirst;
}

enum Honour {
  noCrates('Win without a crate'),
  neverThree('Never let them hit three dead'),
  allCrates('Use every crate and win'),
  noDead('Win before they score a dead'),
  quick('Win with half the clock left');

  const Honour(this.text);
  final String text;
}

class Battle {
  const Battle(
    this.id,
    this.name,
    this.brief,
    this.level,
    this.par,
    this.honour, {
    this.orders = Orders.standard,
    this.twist = const Twist(),
  });
  final String id, name, brief;
  final Level level;
  final int par;
  final Honour honour;
  final Orders orders;
  final Twist twist;

  int get seed => id.codeUnits.fold(7, (a, c) => a * 31 + c);
  String get theirCode => randomCode(seededRng(seed));
}

class Front {
  const Front(this.name, this.line, this.battles);
  final String name, line;
  final List<Battle> battles;
}

const _bare = Orders(recon: false, sniper: false, smoke: false, crates: 1, minutes: 15);
const _air = Orders(sniper: false, minutes: 15);
const _marsh = Orders(smoke: false, minutes: 15);

const fronts = [
  Front('The Trench', 'Reading dead and injured', [
    Battle(
      't1',
      'First Light',
      'A new recruit across the wire. No supplies on either side, only your four guns.',
      Level.recruit,
      9,
      Honour.neverThree,
      orders: _bare,
      twist: Twist(youFirst: true),
    ),
    Battle(
      't2',
      'The Scout\'s Page',
      'A scout fired once before you came up. His result is in your notebook.',
      Level.recruit,
      8,
      Honour.neverThree,
      orders: _bare,
      twist: Twist(scout: '0123'),
    ),
    Battle(
      't3',
      'Loose Lips',
      'A prisoner talked: you know the first soldier\'s digit.',
      Level.recruit,
      7,
      Honour.noDead,
      orders: _bare,
      twist: Twist(known: [0]),
    ),
    Battle(
      't4',
      'Second to Fire',
      'They open. Read what they give away, then answer.',
      Level.recruit,
      8,
      Honour.neverThree,
      orders: _bare,
      twist: Twist(youFirst: false),
    ),
    Battle(
      't5',
      'Sergeant\'s Watch',
      'A sergeant takes over their trench. He does not waste shots.',
      Level.sergeant,
      7,
      Honour.neverThree,
      orders: _bare,
      twist: Twist(youFirst: true, scout: '4567'),
    ),
    Battle(
      't6',
      'Over the Top',
      'Take the trench. No help this time.',
      Level.sergeant,
      7,
      Honour.quick,
      orders: _bare,
    ),
  ]),
  Front('The Airfield', 'Recon and smoke', [
    Battle(
      'a1',
      'Spotter',
      'Your first planes. Recon tells you whether a digit is in their code.',
      Level.recruit,
      7,
      Honour.allCrates,
      orders: _air,
      twist: Twist(crates: 3, theirCrates: 0),
    ),
    Battle(
      'a2',
      'One Crate',
      'One crate reached the front. Spend it well.',
      Level.sergeant,
      7,
      Honour.noCrates,
      orders: Orders(sniper: false, crates: 1, minutes: 15),
      twist: Twist(crates: 1, theirCrates: 1),
    ),
    Battle(
      'a3',
      'Low Cloud',
      'Smoke rolls over their line every other volley. You will count hits, not dead.',
      Level.recruit,
      8,
      Honour.neverThree,
      orders: _air,
      twist: Twist(haze: 2),
    ),
    Battle(
      'a4',
      'Their Air Force',
      'They hold five crates and you hold one.',
      Level.sergeant,
      7,
      Honour.neverThree,
      orders: _air,
      twist: Twist(crates: 1, theirCrates: 5),
    ),
    Battle(
      'a5',
      'Blind Field',
      'Smoke on every volley. Two planes are all the eyes you have.',
      Level.recruit,
      9,
      Honour.allCrates,
      orders: _air,
      twist: Twist(haze: 1, crates: 2, theirCrates: 0),
    ),
    Battle(
      'a6',
      'The Hangar',
      'The airfield\'s last sergeant, fully supplied. Take the hangar.',
      Level.sergeant,
      6,
      Honour.quick,
      orders: _air,
      twist: Twist(crates: 3, theirCrates: 3),
    ),
  ]),
  Front('The Marsh', 'Snipers and position', [
    Battle(
      'm1',
      'Marksman',
      'Snipers test one digit in one spot. Try them on a slow opponent.',
      Level.recruit,
      7,
      Honour.allCrates,
      orders: _marsh,
      twist: Twist(crates: 3, theirCrates: 0),
    ),
    Battle(
      'm2',
      'The Last Man',
      'Fog hides who fell, but you know the fourth soldier\'s digit.',
      Level.recruit,
      9,
      Honour.neverThree,
      orders: _marsh,
      twist: Twist(haze: 1, known: [3]),
    ),
    Battle(
      'm3',
      'Two Lines',
      'Two pages from the scouts\' notebook would be better. You have one.',
      Level.sergeant,
      6,
      Honour.noCrates,
      orders: _marsh,
      twist: Twist(scout: '6789'),
    ),
    Battle(
      'm4',
      'Standing Water',
      'They open, they are supplied, and the fog comes and goes.',
      Level.sergeant,
      8,
      Honour.neverThree,
      orders: _marsh,
      twist: Twist(youFirst: false, haze: 3, crates: 2, theirCrates: 3),
    ),
    Battle(
      'm5',
      'A General Visits',
      'The General comes to look at the marsh. You know the middle of the code.',
      Level.general,
      5,
      Honour.neverThree,
      orders: _marsh,
      twist: Twist(known: [1, 2], theirCrates: 1),
    ),
    Battle(
      'm6',
      'Causeway',
      'Cross the marsh. The sergeant has everything you have.',
      Level.sergeant,
      6,
      Honour.quick,
      orders: _marsh,
      twist: Twist(crates: 2, theirCrates: 2, youFirst: true),
    ),
  ]),
  Front('The Capital', 'Everything, on a clock', [
    Battle(
      'c1',
      'City Gates',
      'Ten minutes, every supply, a sergeant at the gate.',
      Level.sergeant,
      6,
      Honour.neverThree,
      twist: Twist(crates: 3, theirCrates: 2),
    ),
    Battle(
      'c2',
      'Five Minutes',
      'The bridge goes up in five minutes. Closest to cracking takes it.',
      Level.sergeant,
      6,
      Honour.noCrates,
      orders: Orders(minutes: 5),
    ),
    Battle(
      'c3',
      'Burning Streets',
      'Smoke in the streets every other volley.',
      Level.sergeant,
      7,
      Honour.allCrates,
      twist: Twist(haze: 2, crates: 3, theirCrates: 2),
    ),
    Battle(
      'c4',
      'The General',
      'He reads every volley. A stolen page gives you a start.',
      Level.general,
      6,
      Honour.neverThree,
      twist: Twist(scout: '0246', youFirst: true, crates: 3, theirCrates: 1),
    ),
    Battle(
      'c5',
      'Under Siege',
      'The General opens, and time is short. One of his soldiers is known to you.',
      Level.general,
      6,
      Honour.quick,
      orders: Orders(minutes: 5),
      twist: Twist(known: [2], youFirst: false, crates: 3, theirCrates: 2),
    ),
    Battle(
      'c6',
      'Surrender',
      'The General, five crates, his own city. End the war.',
      Level.general,
      6,
      Honour.neverThree,
      orders: Orders(crates: 5),
      twist: Twist(crates: 5, theirCrates: 5, youFirst: true),
    ),
  ]),
];

final allBattles = [for (final f in fronts) ...f.battles];
Battle? battleById(String id) => allBattles.where((b) => b.id == id).firstOrNull;
Battle? battleAfter(String id) {
  final i = allBattles.indexWhere((b) => b.id == id) + 1;
  return i > 0 && i < allBattles.length ? allBattles[i] : null;
}

/// What you know of their code before the first shot, by digit, `null` where you know nothing.
List<String?> intel(Battle b) => [
  for (var i = 0; i < len; i++) b.twist.known.contains(i) ? b.theirCode[i] : null,
];

/// The scouts' volley as a notebook page, or null.
Json? scoutPage(Battle b) {
  final g = b.twist.scout;
  if (g == null) return null;
  final r = score(g, b.theirCode);
  return {'by': 'me', 'guess': g, 'dead': r.dead, 'injured': r.injured, 'scout': true};
}

/// Plays the draw for both sides the way the battle needs it and hides their code. You still deploy your own.
List<Dispatch> openBattle(Game g, Battle b) {
  final t = b.twist;
  g.phase = 'deploy';
  g.first = t.youFirst == null ? (b.seed.isEven ? 0 : 1) : (t.youFirst! ? 0 : 1);
  g.p[0]!.supplies = b.orders.anySupply ? t.crates ?? b.orders.crates : 0;
  g.p[1]!
    ..supplies = b.orders.anySupply ? t.theirCrates ?? b.orders.crates : 0
    ..secret = b.theirCode;
  return const [];
}

/// Keeps the haze over their squad. Call it whenever the turn may have come back to you.
void drift(Game g, Battle b) {
  final n = b.twist.haze;
  if (n == 0 || g.phase != 'battle' || g.turn != 0) return;
  final shots = g.volleys.where((v) => v.by == 0).length;
  if ((shots + 1) % n == 0) g.p[1]!.smoke = true;
}

/// What a finished match came to, read from the final state a player sees.
class Record {
  const Record({
    required this.outcome,
    required this.reason,
    required this.shots,
    required this.cratesUsed,
    required this.cratesLeft,
    required this.theirBest,
    required this.lastStand,
    required this.clockLeft,
    required this.bestInjured,
    required this.smoked,
  });

  factory Record.of(Json state, {required int minutes}) {
    final volleys = (state['volleys'] as List).cast<Map>();
    final mine = volleys.where((v) => v['by'] == 'me' && v['miss'] != true).toList();
    final theirs = volleys.where((v) => v['by'] == 'opp');
    final result = state['result'] as Map?;
    final clock = state['clock'] as int?;
    return Record(
      outcome: result?['winner'] as String? ?? 'none',
      reason: result?['reason'] as String? ?? '',
      shots: mine.length,
      cratesUsed: (state['powers'] as List).length,
      cratesLeft: (state['me'] as Map)['supplies'] as int,
      theirBest: theirs.fold(0, (a, v) => (v['dead'] as int? ?? 0) > a ? v['dead'] as int : a),
      lastStand: state['lastStand'] == true,
      clockLeft: clock == null ? 0 : (clock - (state['now'] as int)) / (minutes * 60000),
      bestInjured: mine.fold(0, (a, v) => (v['injured'] as int? ?? 0) > a ? v['injured'] as int : a),
      smoked: mine.any((v) => v['smoked'] == true),
    );
  }

  /// `me`, `opp`, `draw` or `none`.
  final String outcome, reason;
  final int shots, cratesUsed, cratesLeft, theirBest, bestInjured;
  final bool lastStand, smoked;
  final double clockLeft;
  bool get won => outcome == 'me';
  bool get cracked => won && reason == 'cracked';
}

/// The three medals of a battle: won, won within par, and its honour.
List<bool> battleMedals(Battle b, Record r) => [
  r.won,
  r.won && r.shots <= b.par,
  r.won &&
      switch (b.honour) {
        Honour.noCrates => r.cratesUsed == 0,
        Honour.neverThree => r.theirBest < 3,
        Honour.allCrates => r.cratesLeft == 0,
        Honour.noDead => r.theirBest == 0,
        Honour.quick => r.clockLeft >= 0.5,
      },
];
