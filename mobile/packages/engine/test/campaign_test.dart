import 'dart:math' as math;

import 'package:engine/engine.dart';
import 'package:test/test.dart';

/// Plays a battle with the General's head on your shoulders. Returns the final view.
Json play(Battle b, int seed) {
  final rng = seededRng(seed);
  var now = 0;
  final g = Game(
    code: 'SOLO',
    host: (id: 'me', name: 'Test'),
    guest: (id: 'cpu', name: b.level.title),
    now: now,
    timers: false,
    orders: b.orders,
  );
  g.join('me', 'Test', now);
  g.join('cpu', b.level.title, now);
  openBattle(g, b);
  final me = Commander(Level.general, rng), foe = Commander(b.level, rng);
  if (scoutPage(b) case final page?) me.learn(page);
  for (final (i, d) in intel(b).indexed) {
    if (d != null) me.learnPower('sniper', {'digit': d, 'pos': i}, true);
  }
  void hear(Reply r) {
    expect(r.error, isNull);
    for (final e in r.events) {
      final ai = e.seat == 0 ? me : foe, v = e.event;
      if (v['by'] != 'me') continue;
      if (v['t'] == 'volley') ai.learn(v);
      if (v['t'] == 'power') ai.learnPower(v['kind'] as String, v['args'] as Json?, v['result'] as bool);
    }
  }

  hear(g.act(0, {'t': 'deploy', 'code': randomCode(rng)}, now));
  expect(g.phase, 'battle');
  for (var i = 0; i < 80 && g.phase == 'battle'; i++) {
    now += 6000;
    drift(g, b);
    final s = g.turn, ai = s == 0 ? me : foe;
    final p = g.p[s]!;
    final use = ai.choosePower(p.supplies, 0, i ~/ 2, b.orders);
    if (use != null && p.powerAt != g.volleys.length) {
      hear(g.act(s, {'t': 'power', 'kind': use.kind, 'digit': ?use.digit, 'pos': ?use.pos}, now));
    }
    hear(g.act(s, {'t': 'fire', 'guess': ai.guess()}, now));
  }
  return g.view(0, now);
}

void main() {
  test('all 24 battles can be won, and every medal earned', () {
    expect(allBattles, hasLength(24));
    expect({for (final b in allBattles) b.id}, hasLength(24));
    for (final b in allBattles) {
      final got = [0, 0, 0];
      for (var s = 0; s < 40; s++) {
        final m = battleMedals(b, Record.of(play(b, s * 977 + 5), minutes: b.orders.minutes));
        for (var i = 0; i < 3; i++) {
          if (m[i]) got[i]++;
        }
      }
      expect(got[0], greaterThan(5), reason: '${b.id} won ${got[0]} of 40');
      expect(got[1], greaterThan(0), reason: '${b.id} within par ${b.par}: ${got[1]} of 40');
      if (b.honour != Honour.noCrates) {
        expect(got[2], greaterThan(0), reason: '${b.id} ${b.honour.name}: ${got[2]} of 40');
      }
    }
  });

  test('haze follows the count of your volleys', () {
    final b = battleById('a3')!;
    final v = play(b, 3);
    final mine = (v['volleys'] as List).where((x) => x['by'] == 'me').toList();
    for (final (i, x) in mine.indexed) {
      expect(x['hits'] != null, (i + 1) % 2 == 0);
    }
  });

  test('ranks rise with experience and end at Field Marshal', () {
    expect(rankOf(0), 0);
    var last = 0;
    for (var xp = 0; xp < 20000; xp += 37) {
      expect(rankOf(xp), greaterThanOrEqualTo(last));
      last = rankOf(xp);
    }
    expect(last, ranks.length - 1);
    expect({for (final m in medals) m.id}, hasLength(medals.length));
    expect(math.max(uniforms.last.rank, inks.last.medals), lessThanOrEqualTo(medals.length));
  });
}
