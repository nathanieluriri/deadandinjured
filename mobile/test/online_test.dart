// Two apps against a real server. In web/: npx wrangler dev, then here:
//   XDG_DATA_HOME=/tmp/di SERVER_UNDER_TEST=http://127.0.0.1:8787 flutter test test/online_test.dart
import 'dart:async';
import 'dart:io';

import 'package:deadandinjured/audio/sound.dart';
import 'package:deadandinjured/match/controller.dart';
import 'package:deadandinjured/match/field.dart';
import 'package:deadandinjured/net/api.dart';
import 'package:deadandinjured/net/remote.dart';
import 'package:engine/engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> until(bool Function() done, String what) async {
  for (var i = 0; i < 400; i++) {
    if (done()) return;
    await Future<void>.delayed(const Duration(milliseconds: 30));
  }
  fail('waited too long for $what');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The test binding blocks the network, which is what this file is about.
  HttpOverrides.global = null;
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.linux);
  tearDown(() => debugDefaultTargetPlatformOverride = null);
  final server = Platform.environment['SERVER_UNDER_TEST'];
  final tag = DateTime.now().millisecondsSinceEpoch.toRadixString(36).substring(3);

  Future<Api> soldier(String name) async {
    final api = Api(base: server);
    await api.enlist('$name$tag');
    return api;
  }

  MatchController seat(Api api, String code) => MatchController(
    source: RemoteMatch(api, code),
    field: const EmptyField(),
    sound: Sound(),
    kind: MatchKind.room,
    haptics: false,
    reduced: true,
  )..start();

  Future<void> play(MatchController a, MatchController b) async {
    await until(() => a.state?.phase == 'supply' && b.state?.phase == 'supply' && !a.busy && !b.busy, 'the draw');
    a.pick('rock');
    b.pick('scissors');
    await until(() => a.state!.phase == 'deploy' && b.state!.phase == 'deploy' && a.canType && b.canType, 'deploy');
    for (final (m, code) in [(a, '4071'), (b, '5628')]) {
      code.split('').forEach(m.press);
      expect(m.canFire, isTrue);
      m.fire();
    }
    await until(() => a.state!.phase == 'battle' && b.state!.phase == 'battle' && b.canType, 'battle');
  }

  test('a friend room: draw, supplies, a dropped line, a finish and a rematch', () async {
    final host = await soldier('Host'), friend = await soldier('Mate');
    final room = await host.call('/api/rooms', {'orders': const Orders(crates: 2).toJson()});
    final code = room['code'] as String;
    expect(host.invite(code), endsWith('/r/$code'));
    final a = seat(host, code), b = seat(friend, code);
    await play(a, b);
    expect(a.state!.crates, 2);
    expect(b.state!.myTurn, isTrue, reason: 'the draw\'s loser fires first');
    expect(a.helps, isFalse, reason: 'no thinking help against people');

    b.taunt(1);
    await until(() => a.theirTaunt != null, 'a shout');
    '1234'.split('').forEach(b.press);
    await until(() => b.canFire, 'b ready');
    b.fire();
    await until(() => a.state!.myTurn && !a.busy, 'a\'s turn');
    expect(a.usePower('recon', digit: '5'), isTrue);
    await until(() => a.marks['5'] == 'in' && !a.busy, 'the recon report');

    a.source.resume();
    await until(() => a.state!.volleys.length == 1 && a.canFire == false && a.connection == '', 'the line back');
    '5628'.split('').forEach(a.press);
    await until(() => a.canFire, 'a ready');
    a.fire();
    await until(() => a.state!.phase == 'over' && b.verdict != null, 'the end');
    expect(a.verdict!.text, 'CRACKED');
    expect(b.verdict!.text, 'OVERRUN');

    a.rematch();
    await until(() => b.state!.theyCalled, 'the call');
    b.rematch();
    await until(() => a.state!.match == 2 && a.state!.phase == 'supply' && a.verdict == null, 'the rematch');
    await host.refresh();
    expect(host.player!.wins, 1);
    a.dispose();
    b.dispose();
  }, skip: server == null);

  test('quick match pairs two soldiers, and a sign-in survives a restart', () async {
    final a = await soldier('Ann'), b = await soldier('Bob');
    final codes = [Completer<String>(), Completer<String>()];
    for (final (i, api) in [a, b].indexed) {
      Search(api, Orders.standard, onQueue: (_) {}, onMatched: codes[i].complete, onFail: () => fail('no radio'));
    }
    final got = await Future.wait(codes.map((c) => c.future));
    expect(got[0], got[1]);
    final x = seat(a, got[0]), y = seat(b, got[1]);
    await until(() => x.state?.phase == 'supply' && y.state?.phase == 'supply', 'the match');
    expect(x.state!.offers, isNotNull);
    x.dispose();
    y.dispose();

    final again = Api(base: server);
    await again.restore();
    expect(again.player!.name, 'Bob$tag');
    await again.setPassword('correct horse');
    await again.logout();
    expect(again.player, isNull);
    await again.login('Bob$tag', 'correct horse');
    expect(again.player!.secured, isTrue);
    await expectLater(again.delete('nope'), throwsA(isA<ApiError>()));
    await again.delete('Bob$tag');
    expect(again.player, isNull);
  }, skip: server == null);

  test('a closed room says so', () async {
    final a = await soldier('Cat');
    final m = seat(a, 'ZZZZZ');
    await until(() => m.connection == 'refused', 'the refusal');
    m.dispose();
  }, skip: server == null);
}
