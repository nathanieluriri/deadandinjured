import 'dart:ui';

import 'package:dead_and_injured/main.dart';
import 'package:dead_and_injured/meter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

FrameTiming _frame(int at, {int build = 2000, int draw = 5000}) => FrameTiming(
  vsyncStart: at,
  buildStart: at,
  buildFinish: at + build,
  rasterStart: at + build,
  rasterFinish: at + build + draw,
  rasterFinishWallTime: at + build + draw,
);

void main() {
  test('a steady run passes', () {
    final score = Score.of('steady', [for (var i = 0; i < 600; i++) _frame(i * 16667)]);
    expect(score.onTime, 100);
    expect(score.worst, closeTo(16.7, 0.1));
    expect(score.work95, 5);
    expect(score.passes, isTrue);
  });

  test('one long freeze fails', () {
    final score = Score.of('freeze', [for (var i = 0; i < 600; i++) _frame(i * 16667 + (i > 300 ? 150000 : 0))]);
    expect(score.onTime, greaterThan(99));
    expect(score.passes, isFalse);
  });

  test('missing one beat in ten fails', () {
    final score = Score.of('late', [for (var i = 0; i < 600; i++) _frame((i + i ~/ 10) * 16667)]);
    expect(score.onTime, closeTo(90, 0.5));
    expect(score.under33, 100);
    expect(score.passes, isFalse);
  });

  testWidgets('the test plays through to its results on a small screen', (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('phone'),
      (call) async => switch (call.method) {
        'age' => 1200,
        'memory' => {'total': 212.0, 'graphics': 90.0},
        _ => {'phone': 'Some Phone With A Long Name', 'android': '14', 'ram': 2.9, 'cores': 8, 'bits': 32, 'hz': 60.0, 'gpu': 'PowerVR Rogue GE8322', 'engine': 'OpenGLES', 'saver': true},
      },
    );
    await tester.pumpWidget(const App());
    for (var i = 0; i < 400 && find.text('Start the test').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.tap(find.text('Start the test'));
    for (var i = 0; i < 2000 && find.text('Copy results').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Copy results'), findsOneWidget);
    expect(find.textContaining('battery saver on'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('212 MB'), 100);
    expect(tester.takeException(), isNull);
  });
}
