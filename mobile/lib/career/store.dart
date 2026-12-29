import 'dart:convert';

import 'package:engine/engine.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../match/controller.dart';
import '../match/source.dart';

enum Quality { auto, low, high }

/// What a finished match earned.
class Debrief {
  Debrief(this.record);
  final Record record;
  int xp = 0;
  String? promoted;
  List<Medal> medals = [];
  List<bool>? battle;
  List<Kit> kit = [];
}

/// Settings, career and replays, kept on this device.
class Store extends ChangeNotifier {
  Store._(this._prefs) {
    Map<String, Object?> read(String k) {
      try {
        return (jsonDecode(_prefs.getString(k) ?? '{}') as Map).cast();
      } catch (_) {
        return {};
      }
    }

    final s = read('settings'), c = read('career');
    double level(String k, double d) => ((s[k] as num?)?.toDouble() ?? d).clamp(0, 1);
    effects = level('effects', 1);
    music = level('music', 0.6);
    ambience = level('ambience', 0.8);
    haptics = s['haptics'] as bool? ?? true;
    reduced = s['reduced'] as bool?;
    quality = Quality.values.asNameMap()[s['quality']] ?? Quality.auto;
    orders = Orders.clean(s['orders']);
    name = s['name'] as String? ?? '';
    trained = s['trained'] as bool? ?? false;
    uniform = s['uniform'] as String? ?? uniforms.first.id;
    ink = s['ink'] as String? ?? inks.first.id;
    totals = Totals(c['totals'] as Map?);
    xp = c['xp'] as int? ?? 0;
    medalIds = {...?(c['medals'] as List?)?.cast<String>()};
    battles = {...?(c['battles'] as Map?)?.cast<String, int>()};
    daily = (c['daily'] as Map?)?.cast<String, Object?>() ?? {};
  }

  static Future<Store> load() async => Store._(await SharedPreferences.getInstance());
  final SharedPreferences _prefs;

  late double effects, music, ambience;
  late bool haptics, trained;
  bool? reduced;
  late Quality quality;
  late Orders orders;
  late String name, uniform, ink;
  late Totals totals;
  late int xp;
  late Set<String> medalIds;
  late Map<String, int> battles;
  late Map<String, Object?> daily;

  void change(void Function(Store) edit) {
    edit(this);
    save();
    notifyListeners();
  }

  void save() {
    _prefs
      ..setString(
        'settings',
        jsonEncode({
          'effects': effects, 'music': music, 'ambience': ambience, 'haptics': haptics, 'reduced': reduced, //
          'quality': quality.name,
          'orders': orders.toJson(),
          'name': name,
          'trained': trained,
          'uniform': uniform,
          'ink': ink,
        }),
      )
      ..setString(
        'career',
        jsonEncode({
          'totals': totals.toJson(), 'xp': xp, 'medals': [...medalIds], 'battles': battles, 'daily': daily, //
        }),
      );
  }

  int get rank => rankOf(xp);
  int get uniformColor => uniforms.firstWhere((k) => k.id == uniform, orElse: () => uniforms.first).color;
  int get inkColor => inks.firstWhere((k) => k.id == ink, orElse: () => inks.first).color;

  bool taken(String battle) => (battles[battle] ?? 0) & 1 == 1;

  /// A front opens once four battles of the one before are won; a battle once the one before it is.
  bool open(Battle b) {
    final f = fronts.indexWhere((x) => x.battles.contains(b));
    final i = fronts[f].battles.indexOf(b);
    if (i > 0) return taken(fronts[f].battles[i - 1].id) || taken(b.id);
    return f == 0 || fronts[f - 1].battles.where((x) => taken(x.id)).length >= 4;
  }

  Debrief finish(MatchKind kind, MatchState s, {Battle? battle, Level? level}) {
    final r = Record.of(s.j, minutes: (s.orders ?? Orders.standard).minutes);
    final d = Debrief(r);
    if (kind == MatchKind.drill) {
      if (!trained) d.xp = 50;
      trained = true;
    } else if (r.outcome != 'none') {
      final before = _open();
      final t = totals;
      t.played++;
      t.crates += r.cratesUsed;
      final live = kind == MatchKind.room || kind == MatchKind.quick;
      if (live) t.live++;
      if (r.won) {
        t.won++;
        t.streak++;
        if (t.streak > t.bestStreak) t.bestStreak = t.streak;
        if (r.cracked) t.cracked++;
        if (live) t.liveWon++;
        if ((battle?.level ?? level) == Level.general) t.generals++;
      } else {
        t.streak = 0;
        if (r.outcome == 'draw') t.drawn++;
      }
      // Leaving early earns nothing, so there is no reward for giving up quickly.
      d.xp = r.won
          ? 100
          : r.outcome == 'draw'
          ? 50
          : (r.reason == 'left' || r.reason == 'timeout' ? 0 : 30);
      if (battle != null) {
        d.battle = battleMedals(battle, r);
        final had = battles[battle.id] ?? 0;
        var got = had;
        for (var i = 0; i < 3; i++) {
          if (d.battle![i]) got |= 1 << i;
        }
        for (var i = 0; i < 3; i++) {
          if ((got & ~had) >> i & 1 == 1) d.xp += 40;
        }
        battles[battle.id] = got;
      }
      _award(d, r);
      d.kit = [..._open().difference(before)];
    }
    _climb(d);
    save();
    notifyListeners();
    return d;
  }

  Set<Kit> _open() => {
    for (final k in [...uniforms, ...inks])
      if (k.open(xp, medalIds.length)) k,
  };

  void _award(Debrief d, Record? r) {
    for (final m in medals) {
      if (medalIds.contains(m.id) || !m.test(totals, r, battles)) continue;
      medalIds.add(m.id);
      d.medals.add(m);
      d.xp += 25;
    }
  }

  void _climb(Debrief d) {
    final was = rank;
    xp += d.xp;
    if (rank > was) d.promoted = ranks[rank];
  }

  static String today() => DateTime.now().toUtc().toIso8601String().substring(0, 10);
  List<String> get dailyGuesses =>
      daily['day'] == today() ? (daily['guesses'] as List).cast<String>() : const [];
  bool get dailyDone => dailyGuesses.length >= dailyShots || dailyGuesses.contains(dailyCode(today()));
  bool get dailyWon => dailyGuesses.contains(dailyCode(today()));

  Debrief? fireDaily(String guess) {
    if (dailyDone) return null;
    final day = today();
    daily = {
      ...daily,
      'day': day,
      'guesses': [...dailyGuesses, guess],
    };
    Debrief? d;
    if (dailyDone) {
      final won = guess == dailyCode(day);
      if (won) {
        final yesterday = DateTime.parse('${day}T00:00:00Z').subtract(const Duration(days: 1));
        totals.dailies++;
        totals.dailyStreak = daily['won'] == yesterday.toIso8601String().substring(0, 10)
            ? totals.dailyStreak + 1
            : 1;
        daily['won'] = day;
      } else {
        totals.dailyStreak = 0;
      }
      d = Debrief(_dailyRecord)..xp = won ? 80 : 20;
      _award(d, null);
      _climb(d);
    }
    save();
    notifyListeners();
    return d;
  }

  static const _dailyRecord = Record(
    outcome: 'none',
    reason: 'daily',
    shots: 0,
    cratesUsed: 0,
    cratesLeft: 0,
    theirBest: 0,
    lastStand: false, //
    clockLeft: 0,
    bestInjured: 0,
    smoked: false,
  );

  // ---- replays

  List<({int at, String title, String verdict})> get replays => [
    for (final s in _prefs.getStringList('replays') ?? const <String>[])
      if (s.split('\t') case [final at, final title, final verdict])
        (at: int.parse(at), title: title, verdict: verdict),
  ];

  void keep(Recording r, String title, String verdict) {
    if (!r.finished) return;
    r.title = title;
    final at = DateTime.now().millisecondsSinceEpoch;
    final list = ['$at\t$title\t$verdict', ...?_prefs.getStringList('replays')];
    while (list.length > 20) {
      _prefs.remove('replay-${list.removeLast().split('\t').first}');
    }
    _prefs
      ..setString('replay-$at', jsonEncode(r.toJson()))
      ..setStringList('replays', list);
  }

  Json? replay(int at) {
    try {
      return (jsonDecode(_prefs.getString('replay-$at')!) as Map).cast();
    } catch (_) {
      return null;
    }
  }
}
