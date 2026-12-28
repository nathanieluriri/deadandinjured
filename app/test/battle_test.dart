import 'dart:io';
import 'dart:ui' as ui;

import 'package:dead_and_injured/battle/battle.dart';
import 'package:dead_and_injured/battle/book.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _size = ui.Size(432, 960);

Future<void> _save(Battle battle, String name) async {
  final recorder = ui.PictureRecorder();
  BattlePainter(battle).paint(ui.Canvas(recorder), _size);
  final image = await recorder.endRecording().toImage(_size.width.toInt(), _size.height.toInt());
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File('build/frames/$name.png')
    ..createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Book book;
  setUpAll(() async {
    book = await Book.load(rootBundle);
    await (FontLoader('Stencil')..addFont(rootBundle.load('assets/fonts/stardos-stencil-700.ttf'))).load();
  });

  test('a point of the world lands where the web game puts it', () {
    for (final shot in book.shots.values) {
      for (final squad in shot.squads) {
        for (var i = 0; i < 4; i++) {
          expect(shot.lens.aim(-3.0 + i * 2, 0, squad.side == 0 ? 6 : -18), isTrue);
          expect(shot.lens.x, closeTo(squad.spots[i][0], 0.1), reason: '${shot.name} ${squad.side} $i');
          expect(shot.lens.y, closeTo(squad.spots[i][1], 0.1), reason: '${shot.name} ${squad.side} $i');
        }
      }
    }
  });

  test('the pictures stay small enough for a phone with 2 GB', () {
    expect(book.megabytes, lessThan(65));
  });

  test('the hardest battle never runs out of room, and every volley ends', () {
    final battle = Battle(book)..begin(smoke: true, times: 2);
    final solid = Batch(1200), bright = Batch(500);
    var most = 0, brightest = 0, seconds = 0.0;
    while (battle.volleys < 8 && seconds < 120) {
      battle
        ..step(1 / 60)
        ..fill(solid, bright);
      seconds += 1 / 60;
      if (solid.n > most) most = solid.n;
      if (bright.n > brightest) brightest = bright.n;
    }
    printOnFailure('most $most, brightest $brightest, $seconds s');
    expect(battle.volleys, 8);
    expect(most, lessThan(1200));
    expect(brightest, lessThan(500));
  });

  test('one volley each way, drawn for looking at', () async {
    final battle = Battle(book)..begin(smoke: false, times: 1);
    var frame = 0;
    while (battle.volleys < 2) {
      battle.step(1 / 60);
      if (frame % 24 == 0) await _save(battle, 'plain_${(frame / 60).toStringAsFixed(1).padLeft(4, '0')}');
      frame++;
    }
    battle.begin(smoke: true, times: 2);
    frame = 0;
    while (battle.volleys < 1) {
      battle.step(1 / 60);
      if (frame % 60 == 0) await _save(battle, 'smoke_${(frame / 60).toStringAsFixed(1).padLeft(4, '0')}');
      frame++;
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
