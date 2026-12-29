import 'dart:math' as math;
import 'dart:typed_data';

import 'rules.dart';

enum Level {
  recruit('Recruit', 'Fires half blind'),
  sergeant('Sergeant', 'Never wastes a shot'),
  general('General', 'Reads every volley');

  const Level(this.title, this.note);
  final String title, note;
}

typedef Supply = ({String kind, String? digit, int? pos});

bool _fits(String code, Json v) {
  if (v['miss'] == true) return true;
  final r = score(v['guess'] as String, code);
  if (v['hits'] case final int hits) return r.dead + r.injured == hits;
  return r.dead == v['dead'] && r.injured == v['injured'];
}

/// How much a guess is expected to tell, in bits, against the codes still possible.
double entropy(String guess, List<String> cands, Int32List counts) {
  counts.fillRange(0, 25, 0);
  for (final c in cands) {
    final r = score(guess, c);
    counts[r.dead * 5 + r.injured]++;
  }
  var h = 0.0;
  for (final n in counts) {
    if (n == 0) continue;
    final p = n / cands.length;
    h -= p * math.log(p) / math.ln2;
  }
  return h;
}

/// The computer's side of a match: it keeps every code still possible and narrows it with each
/// volley and each supply it spends.
class Commander {
  Commander([this.level = Level.sergeant, this.rng = systemRng]);

  final Level level;
  final Rng rng;
  List<String> cands = [...allCodes];
  final List<Json> history = [];
  final Set<String> fired = {};

  /// [v] is one of this side's own volleys, as the state shows it to them.
  void learn(Json v) {
    if (v['miss'] == true) return;
    history.add(v);
    cands = cands.where((c) => _fits(c, v)).toList();
  }

  void learnPower(String kind, Json? args, bool result) {
    final d = args?['digit'] as String?;
    if (kind == 'recon') cands = cands.where((c) => c.contains(d!) == result).toList();
    if (kind == 'sniper') cands = cands.where((c) => (c[args!['pos'] as int] == d) == result).toList();
  }

  String _pick(List<String> list) => list[(rng() * list.length).floor()];

  /// The supply to spend this turn, if any. [threat] is the best dead count scored against this side.
  Supply? choosePower(int supplies, int threat, int turn, [Orders allowed = Orders.standard]) {
    final p = _pickPower(supplies, threat, turn, allowed);
    return p != null && allowed.allows(p.kind) ? p : null;
  }

  Supply? _pickPower(int supplies, int threat, int turn, Orders allowed) {
    const Supply smoke = (kind: 'smoke', digit: null, pos: null);
    if (supplies < 1 || cands.length <= 1) return null;
    if (level == Level.recruit) return turn >= 3 && rng() < 0.25 ? smoke : null;
    if (allowed.smoke) {
      if (threat >= 3 || (threat == 2 && level == Level.general && rng() < 0.5)) return smoke;
    }
    if (level == Level.sergeant && (turn < 2 || rng() < 0.55)) return null;

    Supply? best;
    var bestGap = double.infinity;
    void weigh(Supply s, int n) {
      final gap = (n - cands.length / 2).abs();
      if (gap < bestGap) {
        bestGap = gap;
        best = s;
      }
    }

    if (cands.length > 12 && allowed.recon) {
      for (final d in '0123456789'.split('')) {
        weigh((kind: 'recon', digit: d, pos: null), cands.where((c) => c.contains(d)).length);
      }
      return best;
    }
    if (level == Level.general && cands.length > 2 && allowed.sniper) {
      for (var pos = 0; pos < len; pos++) {
        for (final d in '0123456789'.split('')) {
          final n = cands.where((c) => c[pos] == d).length;
          if (n > 0 && n < cands.length) weigh((kind: 'sniper', digit: d, pos: pos), n);
        }
      }
      return best;
    }
    return null;
  }

  String guess() {
    final g = choose();
    fired.add(g);
    return g;
  }

  List<String> _fresh(List<String> list) => list.where((c) => !fired.contains(c)).toList();

  /// Codes that fit only the volleys this commander still remembers.
  List<String> _loose(int certain, double forget) {
    final kept = [
      for (final (i, v) in history.indexed)
        if (i >= certain || rng() > forget) v,
    ];
    return _fresh([
      for (final c in allCodes)
        if (kept.every((v) => _fits(c, v))) c,
    ]);
  }

  String choose() {
    if (level == Level.recruit) {
      if (history.isEmpty || (history.length < 5 && rng() < 0.45)) {
        String g;
        do {
          g = randomCode(rng);
        } while (fired.contains(g));
        return g;
      }
      final loose = _loose(history.length - 1, 0.5);
      if (loose.isNotEmpty) return _pick(loose);
      final left = _fresh(cands);
      return _pick(left.isEmpty ? cands : left);
    }
    final left = _fresh(cands);
    final live = left.isEmpty ? cands : left;
    if (level == Level.sergeant && history.length > 1 && rng() < 0.5) {
      final loose = _loose(history.length - 2, 0.6);
      if (loose.isNotEmpty) return _pick(loose);
    }
    if (level == Level.sergeant || live.length <= 2) return _pick(live);
    if (history.isEmpty) return _pick(const ['0123', '4567', '1234', '5678', '2345']);
    final pool = live.length <= 350 ? [...live] : [for (var i = 0; i < 300; i++) _pick(live)];
    if (live.length > 3) {
      for (var i = 0; i < 60; i++) {
        pool.add(randomCode(rng));
      }
    }
    final counts = Int32List(25);
    final inSet = live.toSet();
    var best = pool.first;
    var bestH = -1.0;
    for (final g in pool) {
      if (fired.contains(g)) continue;
      final h = entropy(g, live, counts) + (inSet.contains(g) ? 0.05 : 0);
      if (h > bestH) {
        bestH = h;
        best = g;
      }
    }
    return best;
  }
}
