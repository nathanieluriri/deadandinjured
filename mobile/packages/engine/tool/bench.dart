import 'package:engine/engine.dart';

/// Times the General's slowest single decision. Compile it for a fair number:
/// dart compile exe tool/bench.dart
void main() {
  final times = <int>[];
  for (var n = 0; n < 400; n++) {
    final ai = Commander(Level.general, seededRng(n));
    final secret = randomCode(seededRng(n + 5000));
    for (var turn = 0; turn < 10; turn++) {
      final w = Stopwatch()..start();
      final g = ai.guess();
      times.add(w.elapsedMicroseconds);
      final s = score(g, secret);
      if (s.dead == 4) break;
      ai.learn({'guess': g, 'dead': s.dead, 'injured': s.injured});
    }
  }
  times.sort();
  print('${times.length} moves, median ${times[times.length ~/ 2]} us, slowest ${times.last} us');
}
