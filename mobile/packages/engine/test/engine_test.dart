import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:engine/engine.dart';
import 'package:test/test.dart';

final Map<String, dynamic> vectors = jsonDecode(
  utf8.decode(gzip.decode(File('test/vectors.json.gz').readAsBytesSync())),
);

String canon(Object? v) => switch (v) {
  List l => '[${l.map(canon).join(',')}]',
  Map m =>
    '{${(m.keys.cast<String>().toList()..sort()).map((k) => '${jsonEncode(k)}:${canon(m[k])}').join(',')}}',
  _ => jsonEncode(v),
};

int mix(int h, int x) => ((h ^ x) * 0x01000193) & 0xffffffff;
int hash(String s) => s.codeUnits.fold(0x811c9dc5, mix);

({String id, String name})? person(Map? m) => m == null ? null : (id: m['id'], name: m['name']);

String html(List<Bit> bits) => bits.map((b) {
  String tile(String d, String? cls) => cls == null ? '<i>$d</i>' : '<i class="$cls">$d</i>';
  return switch (b) {
    Words(:final text) => text,
    Pill(:final kind, :final text) => '<span class="pill $kind">$text</span>',
    Line(:final bits) => '<span class="drill-line">${html(bits)}</span>',
    Flare() => '<span class="flare"></span>',
    Tiles(:final digits, :final want, :final marks) =>
      '<span class="tiles${want ? ' want' : ''}">'
          '${digits.split('').indexed.map((e) => tile(e.$2, marks?[e.$1])).join()}</span>',
  };
}).join();

void main() {
  test('every pair of codes scores as on the web', () {
    var sum = 0x811c9dc5;
    for (final a in allCodes) {
      for (final b in allCodes) {
        final s = score(a, b);
        sum = mix(sum, s.dead * 5 + s.injured);
      }
    }
    expect(allCodes.length, 5040);
    expect(sum, vectors['scores']);
  });

  test('2,000 recorded matches replay identically', () {
    final matches = vectors['matches'] as List;
    expect(matches.length, 2000);
    var moves = 0;
    for (final (n, m) in matches.indexed) {
      final make = m['make'] as Map;
      var g = Game(
        code: make['code'],
        host: person(make['host'])!,
        guest: person(make['guest']),
        now: make['now'],
        timers: make['timers'],
        orders: make['orders'],
        offers: make['offers'],
      );
      for (final (i, s) in (m['steps'] as List).indexed) {
        moves++;
        final now = s['now'] as int;
        final reply = switch (s['op']) {
          'join' => g.join(s['id'], s['name'], now),
          'act' => g.act(s['seat'], s['msg'], now),
          'tick' => Reply(g.tick(now, seededRng(s['seed']))),
          _ => () {
            g.shiftClocks(s['ms']);
            return const Reply([]);
          }(),
        };
        final where = 'match $n step $i $s';
        expect(reply.error, s['error'], reason: where);
        expect(reply.seat, s['seat2'], reason: where);
        final c = g.closest();
        final seen = {
          'events': [
            for (final e in reply.events) [e.seat, e.event],
          ],
          'state': g.toJson(),
          'views': [
            for (final x in const [0, 1]) g.p[x] == null ? null : g.view(x, now),
          ],
          'wake': g.nextWake,
          'closest': {
            'winner': c.winner,
            'best': [
              for (final b in c.best) {'dead': b.dead, 'injured': b.injured, 'shot': b.shot},
            ],
          },
        };
        if (s['seen'] != null) expect(canon(seen), canon(s['seen']), reason: where);
        expect(hash(canon(seen)), s['check'], reason: where);
        // Carry on from a saved copy, so saving and resuming is proved on every move.
        g = Game.fromJson(jsonDecode(jsonEncode(g.toJson())));
      }
    }
    expect(moves, greaterThan(50000));
  });

  test('the commanders decide as on the web', () {
    for (final d in vectors['duels'] as List) {
      final ai = Commander(Level.values.byName(d['level']), seededRng(d['seed']));
      final allowed = Orders.clean(d['allowed']);
      for (final (turn, s) in (d['steps'] as List).indexed) {
        final power = ai.choosePower(s['supplies'], s['threat'], turn, allowed);
        expect(power?.kind, s['power']?['kind']);
        expect(power?.digit, s['power']?['digit']);
        expect(power?.pos, s['power']?['pos']);
        if (power != null && power.kind != 'smoke') {
          final secret = d['secret'] as String;
          ai.learnPower(power.kind, {
            'digit': power.digit,
            'pos': power.pos,
          }, power.kind == 'recon' ? secret.contains(power.digit!) : secret[power.pos!] == power.digit);
        }
        final guess = ai.choose();
        expect(isCode(guess), isTrue);
        final String theirs = s['guess'];
        if (guess != theirs) {
          // Two guesses can be worth the same to the last decimal place, where the two languages round apart.
          expect(ai.level, Level.general);
          final n = Int32List(25);
          double worth(String g) => entropy(g, ai.cands, n) + (ai.cands.contains(g) ? 0.05 : 0);
          expect(worth(guess), closeTo(worth(theirs), 1e-9));
        }
        ai.fired.add(theirs);
        ai.learn((s['v'] as Map).cast<String, Object?>());
        expect(ai.cands.length, s['left']);
      }
    }
  });

  test('the drill teaches the same lessons', () {
    final g = Game.drill(name: 'Alpha', now: 5000, secret: drillCode, mine: '3478');
    for (final s in vectors['drill'] as List) {
      final move = s['move'] as Map?;
      if (move?['t'] == 'drillSmoke') {
        g.drillSmoke();
      } else if (move != null) {
        expect(g.act(0, move, 5000).error, isNull);
      }
      expect(canon(g.toJson()), canon(s['state']));
      final l = lesson(g.view(0, 5000), (s['marks'] as Map).cast<String, String>());
      final t = l.tray;
      expect(
        canon({
          'lesson': l.number,
          'of': lessons.length,
          'name': l.name,
          'legend': l.legend,
          'said': html(l.said),
          'text': html(l.text),
          'tray': {'slots': t.slots, if (t.pool.isNotEmpty) 'pool': t.pool, if (t.swap) 'swap': true},
          'auto': l.ruleOut.isNotEmpty
              ? {'out': l.ruleOut}
              : l.closePencil
              ? {'pencil': false}
              : null,
          'want': switch (l.want) {
            WantGuess(:final guess) => {'guess': guess},
            WantPower(:final kind, :final digit, :final pos) => {'power': kind, 'digit': ?digit, 'pos': ?pos},
            WantMarks(:final digits) => {'marks': digits},
            WantFree(:final digits) => {'free': digits},
            WantNothing() => {'wait': true},
          },
        }),
        canon(s['lesson']),
      );
    }
  });

  test('orders pack into a link and back', () {
    for (var i = 0; i < 200; i++) {
      final o = Orders.random(seededRng(i));
      expect(Orders.parse(o.pack()), o);
    }
    expect(Orders.standard.pack(), '111310');
    expect(Orders.parse('111610'), isNull);
  });
}
