import 'dart:math' as math;

/// A source of numbers from 0 up to but not including 1, passed in everywhere so matches can be replayed.
typedef Rng = double Function();
typedef Json = Map<String, Object?>;

final _system = math.Random();
double systemRng() => _system.nextDouble();

/// The seeded generator shared with `mobile/tools/vectors.mjs`.
Rng seededRng(int seed) {
  var a = seed & 0xffffffff;
  int mul(int x, int y) => ((x & 0xffff) * y + ((((x >>> 16) * y) & 0xffff) << 16)) & 0xffffffff;
  return () {
    a = (a + 0x6d2b79f5) & 0xffffffff;
    var t = mul(a ^ (a >>> 15), a | 1);
    t = (t ^ ((t + mul(t ^ (t >>> 7), t | 61)) & 0xffffffff)) & 0xffffffff;
    return ((t ^ (t >>> 14)) & 0xffffffff) / 4294967296;
  };
}

const len = 4;
const hands = ['rock', 'paper', 'scissors'];
const powers = ['recon', 'sniper', 'smoke'];
const powerNames = {'recon': 'Recon', 'sniper': 'Sniper', 'smoke': 'Smoke'};
const minutesAllowed = [5, 10, 15];
const turnSeconds = {5: 30, 10: 45, 15: 60};

/// JavaScript's `Number(value)`, because orders and moves can arrive from the web as loose JSON.
num jsNumber(Object? v) => switch (v) {
  num n => n,
  bool b => b ? 1 : 0,
  null => 0,
  String s when s.trim().isEmpty => 0,
  String s => num.tryParse(s.trim()) ?? double.nan,
  _ => double.nan,
};

class Orders {
  const Orders({
    this.recon = true,
    this.sniper = true,
    this.smoke = true,
    this.crates = 3,
    this.minutes = 10,
  });

  static const standard = Orders();

  final bool recon, sniper, smoke;
  final int crates, minutes;

  factory Orders.clean(Object? o) {
    if (o is Orders) return o;
    if (o is String) return parse(o) ?? standard;
    if (o is! Map) return standard;
    bool flag(String k) => o[k] is bool ? o[k] as bool : true;
    final crates = o.containsKey('crates') ? jsNumber(o['crates']) : double.nan;
    final minutes = o.containsKey('minutes') ? jsNumber(o['minutes']) : double.nan;
    return Orders(
      recon: flag('recon'),
      sniper: flag('sniper'),
      smoke: flag('smoke'),
      crates: crates.isFinite ? (crates + 0.5).floor().clamp(1, 5) : standard.crates,
      minutes: minutesAllowed.contains(minutes) ? minutes.toInt() : standard.minutes,
    );
  }

  /// Six characters, safe in a URL: the three supply switches, the crates, then the minutes.
  String pack() => '${_bit(recon)}${_bit(sniper)}${_bit(smoke)}$crates${'$minutes'.padLeft(2, '0')}';

  static Orders? parse(String? s) {
    final m = RegExp(r'^([01])([01])([01])([1-5])(05|10|15)$').firstMatch(s ?? '');
    if (m == null) return null;
    return Orders(
      recon: m[1] == '1',
      sniper: m[2] == '1',
      smoke: m[3] == '1',
      crates: int.parse(m[4]!),
      minutes: int.parse(m[5]!),
    );
  }

  factory Orders.random([Rng rng = systemRng]) {
    final recon = rng() < 0.5, sniper = rng() < 0.5, smoke = rng() < 0.5;
    final crates = 1 + (rng() * 5).floor();
    return Orders(
      recon: recon,
      sniper: sniper,
      smoke: smoke,
      crates: crates,
      minutes: minutesAllowed[(rng() * 3).floor()],
    );
  }

  bool get anySupply => recon || sniper || smoke;
  bool allows(String kind) => switch (kind) {
    'recon' => recon,
    'sniper' => sniper,
    'smoke' => smoke,
    _ => false,
  };

  Json toJson() => {'recon': recon, 'sniper': sniper, 'smoke': smoke, 'crates': crates, 'minutes': minutes};

  @override
  bool operator ==(Object other) => other is Orders && other.pack() == pack();
  @override
  int get hashCode => pack().hashCode;
}

int _bit(bool b) => b ? 1 : 0;

final _code = RegExp(r'^[0-9]{4}$');
bool isCode(Object? s) => s is String && _code.hasMatch(s) && s.split('').toSet().length == len;

typedef Score = ({int dead, int injured});

Score score(String guess, String secret) {
  var dead = 0, injured = 0;
  for (var i = 0; i < len; i++) {
    final c = guess.codeUnitAt(i);
    for (var j = 0; j < len; j++) {
      if (c != secret.codeUnitAt(j)) continue;
      i == j ? dead++ : injured++;
      break;
    }
  }
  return (dead: dead, injured: injured);
}

/// 1 when a beats b, -1 when b beats a, 0 on a draw.
int rps(String a, String b) {
  if (a == b) return 0;
  const beats = {'rock': 'scissors', 'paper': 'rock', 'scissors': 'paper'};
  return beats[a] == b ? 1 : -1;
}

String randomCode([Rng rng = systemRng]) {
  final d = '0123456789'.split('');
  for (var i = d.length - 1; i > 0; i--) {
    final j = (rng() * (i + 1)).floor();
    final t = d[i];
    d[i] = d[j];
    d[j] = t;
  }
  return d.take(len).join();
}

final List<String> allCodes = List.unmodifiable([
  for (var n = 0; n < 10000; n++)
    if (isCode('$n'.padLeft(4, '0'))) '$n'.padLeft(4, '0'),
]);

final nameRe = RegExp(r'^[A-Za-z0-9][A-Za-z0-9 _-]{1,14}[A-Za-z0-9]$');
String cleanName(String? s) => (s ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');

final roomRe = RegExp(r'^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{5}$');

/// The code of the day, the same on every phone. [day] is a UTC date such as `2026-12-29`.
String dailyCode(String day) =>
    randomCode(seededRng(day.codeUnits.fold(2166136261, (h, c) => ((h ^ c) * 403) & 0xffffffff)));
const dailyShots = 7;
