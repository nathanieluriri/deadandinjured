import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Frame times and memory for the phase 0 finish line, one line a minute.
class Recorder extends ChangeNotifier {
  final _watch = Stopwatch();
  final List<int> _gaps = [], _work = [];
  final List<String> minutes = [];
  int? _last;
  int _shownAt = 0;
  double fps = 0;
  String notes = '';

  Duration get elapsed => _watch.elapsed;

  void start() {
    _watch.start();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void restart(String reason) {
    _gaps.clear();
    _work.clear();
    _last = null;
    notes = reason;
  }

  void _onTimings(List<FrameTiming> frames) {
    for (final f in frames) {
      final done = f.timestampInMicroseconds(FramePhase.rasterFinish);
      if (_last case final last?) _gaps.add(done - last);
      _last = done;
      _work.add(math.max(f.buildDuration.inMicroseconds, f.rasterDuration.inMicroseconds));
    }
    final now = _watch.elapsed.inSeconds;
    if (now == _shownAt || _gaps.isEmpty) return;
    _shownAt = now;
    final recent = _gaps.sublist(math.max(0, _gaps.length - 60));
    fps = recent.length * 1e6 / recent.fold(0, (a, b) => a + b);
    if (now % 60 == 0) {
      minutes.add('min ${now ~/ 60}: ${summary()}');
      _gaps.clear();
      _work.clear();
    }
    notifyListeners();
  }

  String summary() {
    if (_gaps.isEmpty) return 'no frames yet';
    final gaps = [..._gaps]..sort(), work = [..._work]..sort();
    String ms(List<int> l, double q) => (l[((l.length - 1) * q).round()] / 1000).toStringAsFixed(1);
    final mean = gaps.length * 1e6 / gaps.fold(0, (a, b) => a + b);
    // A frame is late when it arrives more than half a 60 Hz beat after it was due.
    final late = gaps.where((g) => g > 25000).length * 100 / gaps.length;
    return '${mean.toStringAsFixed(1)} fps, late ${late.toStringAsFixed(1)}%, '
        'gap p50 ${ms(gaps, .5)} p99 ${ms(gaps, .99)} max ${ms(gaps, 1)} ms, '
        'cpu p50 ${ms(work, .5)} p99 ${ms(work, .99)} ms, ${memory()} MB$notes';
  }

  static int memory() => kIsWeb ? 0 : ProcessInfo.currentRss ~/ (1024 * 1024);

  String report(String extra) => [
    'Dead & Injured field test',
    kIsWeb ? 'web' : '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    'build ${kProfileMode ? 'profile' : (kReleaseMode ? 'release' : 'debug')}, ran ${elapsed.inSeconds} s',
    extra,
    ...minutes,
    'now: ${summary()}',
  ].join('\n');

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }
}
