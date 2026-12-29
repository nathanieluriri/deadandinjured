import 'package:deadandinjured/audio/sound.dart';
import 'package:deadandinjured/career/store.dart';
import 'package:deadandinjured/main.dart';
import 'package:deadandinjured/match/console.dart';
import 'package:deadandinjured/match/controller.dart';
import 'package:deadandinjured/match/field.dart';
import 'package:deadandinjured/match/source.dart';
import 'package:deadandinjured/menu/hq.dart';
import 'package:deadandinjured/net/api.dart';
import 'package:deadandinjured/platform/updater.dart';
import 'package:engine/engine.dart' hide Tiles;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Hq> headquarters([Map<String, Object> saved = const {}]) async {
  SharedPreferences.setMockInitialValues(saved);
  return Hq(
    store: await Store.load(),
    sound: Sound(),
    api: Api(base: 'http://localhost', client: MockClient((_) async => http.Response('{"players":[]}', 200))),
    updater: Updater(),
  );
}

const sizes = {
  'small phone': Size(320, 568),
  'phone': Size(390, 844),
  'big phone': Size(430, 932),
  'tablet': Size(820, 1180),
  'laptop': Size(1280, 800),
  'wide screen': Size(1920, 1080),
};

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final (family, files) in const [
      ('Archivo', ['Archivo-Medium', 'Archivo-Bold']),
      ('Caveat', ['Caveat-Bold']),
      ('Courier Prime', ['CourierPrime-Regular', 'CourierPrime-Bold']),
      ('Stardos Stencil', ['StardosStencil-Bold']),
    ]) {
      final f = FontLoader(family);
      for (final x in files) {
        f.addFont(rootBundle.load('assets/fonts/$x.ttf'));
      }
      await f.load();
    }
  });

  Future<Hq> open(WidgetTester t, Size size, {double text = 1}) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final hq = await headquarters();
    hq.store.reduced = true;
    await t.pumpWidget(DeadAndInjured(hq, three: false));
    await t.pump();
    return hq;
  }

  Future<void> close(WidgetTester t, Hq hq) async {
    if (hq.match != null) hq.leave();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    for (final text in [1.0, 1.6]) {
      testWidgets('every place and a whole drill fit a $name at text size $text', (t) async {
        final hq = await open(t, size, text: text);
        for (final p in Place.values) {
          hq.battle = allBattles[7];
          hq.go(p);
          await t.pump(const Duration(milliseconds: 50));
          expect(t.takeException(), isNull, reason: '$p');
        }
        hq.drill();
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        final m = hq.match!;
        for (var i = 0; i < 60 && m.state?.phase == 'battle'; i++) {
          switch (m.lesson?.want) {
            case WantGuess(:final guess):
              guess.split('').forEach(m.press);
              m.fire();
            case WantPower(:final kind, :final digit, :final pos):
              m.usePower(kind, digit: digit, pos: pos);
            case WantMarks(:final digits):
              m.mark(digits.firstWhere((d) => m.marks[d] != 'in'));
            case WantFree(:final digits):
              for (final d in digits) {
                m.press(d);
              }
              if (m.input.length < 4) m.reuse(drillCode);
              m.fire();
            case WantNothing() || null:
              break;
          }
          await t.pump(const Duration(seconds: 3));
          expect(t.takeException(), isNull, reason: 'lesson ${m.lesson?.number}');
        }
        expect(m.state!.phase, 'over', reason: 'stopped at lesson ${m.lesson?.number}');
        await t.pump(const Duration(seconds: 3));
        expect(m.verdict!.text, 'CRACKED');
        expect(find.text('CRACKED'), findsOneWidget);
        expect(t.takeException(), isNull);
        expect(hq.store.trained, isTrue);
        await close(t, hq);
      });
    }
  }

  testWidgets('a skirmish by keyboard, from the draw to a volley', (t) async {
    final hq = await open(t, const Size(1280, 800));
    hq.solo(Level.recruit);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    final m = hq.match!;
    expect(m.state!.phase, 'supply');
    // The game reads the wall clock while the test's timers run on a fake one, so the turns are pushed by hand.
    final game = (m.source as LocalMatch).game;
    while (game.phase == 'supply') {
      m.pick(game.p[1]!.pick == null ? 'rock' : 'rock');
      await t.pump(const Duration(seconds: 3));
    }
    await t.pump(const Duration(seconds: 3));
    expect(m.state!.phase, 'deploy');
    for (final k in [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
    ]) {
      await t.sendKeyEvent(k, character: k.keyLabel);
    }
    expect(m.input, '1234');
    await t.sendKeyEvent(LogicalKeyboardKey.backspace);
    expect(m.input, '123');
    await t.sendKeyEvent(LogicalKeyboardKey.digit4, character: '4');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    for (var i = 0; i < 20 && !(m.state!.phase == 'battle' && m.state!.myTurn && !m.busy); i++) {
      await t.pump(const Duration(seconds: 3));
    }
    expect(m.state!.me['secret'], '1234');
    expect(m.canType, isTrue);
    m.reuse('5678');
    await t.pump();
    expect(find.text('FIRE'), findsOneWidget);
    await t.tap(find.byType(Trigger));
    await t.pump(const Duration(seconds: 3));
    expect(m.state!.volleys.where((v) => v['by'] == 'me'), hasLength(1));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(find.text('Cease fire'), findsOneWidget);
    expect(m.paused, isTrue);
    await close(t, hq);
  });

  testWidgets('the console names its controls and keeps them big enough to press', (t) async {
    final handle = t.ensureSemantics();
    final hq = await open(t, const Size(390, 844));
    hq.fight(allBattles.first);
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(hq.match!.state!.phase, 'deploy');
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    for (final e in find.byType(DigitKey).evaluate()) {
      expect(e.size!.shortestSide, greaterThanOrEqualTo(48));
    }
    expect(find.bySemanticsLabel('7'), findsOneWidget);
    await close(t, hq);
    handle.dispose();
  });

  test('a recording plays back to the same end', () async {
    final live = LocalMatch(Level.recruit, 'Test', battle: allBattles.first);
    final rec = Recording();
    live.onMessage = rec.add;
    live.start();
    await Future<void>.delayed(Duration.zero);
    live.send({'t': 'deploy', 'code': '1234'});
    live.send({'t': 'fire', 'guess': allBattles.first.theirCode});
    live.send({'t': 'leave'});
    expect(rec.finished, isTrue);
    live.close();
    final back = Recording.unpack(rec.toJson());
    expect(back.last['phase'], 'over');
    expect((back.last['volleys'] as List).first['guess'], allBattles.first.theirCode);
    final states = back.where((m) => m['t'] == 'state').toList();
    expect((states.first['volleys'] as List), isEmpty);
  });

  test('a player who falls behind gets the latest state, not every show', () async {
    final field = _Slow();
    final src = _Fed();
    final m = MatchController(
      source: src,
      field: field,
      sound: Sound(),
      kind: MatchKind.room,
      haptics: false,
    );
    final g = Game(
      code: 'ABCDE',
      host: (id: 'a', name: 'Ann'),
      guest: (id: 'b', name: 'Bob'),
      now: 0, //
      orders: const Orders(recon: false, sniper: false, smoke: false),
    );
    g.join('a', 'Ann', 0);
    g.join('b', 'Bob', 0);
    openBattle(g, allBattles.first);
    g.act(0, {'t': 'deploy', 'code': '1234'}, 1);
    src.onMessage!(g.view(0, 1));
    for (var i = 0; i < 6; i++) {
      final r = g.act(g.turn, {'t': 'fire', 'guess': i.isEven ? '5670' : '5678'}, 2 + i);
      for (final e in r.events.where((e) => e.seat == 0)) {
        src.onMessage!(e.event);
      }
      src.onMessage!(g.view(0, 2 + i));
    }
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(m.state!.volleys, hasLength(6));
    expect(field.volleys, lessThan(2));
    m.dispose();
  });

  test('a career keeps medals, ranks and open fronts between launches', () async {
    final hq = await headquarters();
    final s = hq.store;
    expect(s.open(allBattles[0]), isTrue);
    expect(s.open(allBattles[1]), isFalse);
    expect(s.open(fronts[1].battles.first), isFalse);
    for (final b in fronts[0].battles.take(4)) {
      s.battles[b.id] = 1;
    }
    expect(s.open(fronts[1].battles.first), isTrue);
    for (final g in ['0123', '4567', dailyCode(Store.today())]) {
      s.fireDaily(g);
    }
    expect(s.dailyWon, isTrue);
    expect(s.medalIds, contains('daily'));
    expect(s.xp, 105);
    final again = await Store.load();
    expect(again.xp, 105);
    expect(again.dailyGuesses, hasLength(3));
  });
}

class _Fed extends MatchSource {
  @override
  bool get local => false;
  @override
  void send(Json message) {}
  @override
  void close() {}
}

class _Slow extends EmptyField {
  int volleys = 0;
  @override
  Future<void> volley(Json v, {required void Function() onResult}) async {
    volleys++;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    onResult();
  }
}
