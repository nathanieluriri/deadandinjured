import 'dart:async';
import 'dart:math' as math;

double lerp(double a, double b, double t) => a + (b - a) * t;
double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
double smooth(double a, double b, double x) {
  final t = clamp01((x - a) / (b - a));
  return t * t * (3 - 2 * t);
}

double damp(double a, double b, double rate, double dt) => a + (b - a) * (1 - math.exp(-rate * dt));

abstract final class Ease {
  static double none(double t) => t;
  static double inOut(double t) => t * t * (3 - 2 * t);
  static double outCubic(double t) => 1 - math.pow(1 - t, 3).toDouble();
  static double inQuad(double t) => t * t;
  static double outBack(double t) {
    const c = 1.9;
    final u = t - 1;
    return 1 + (c + 1) * u * u * u + c * u * u;
  }

  static double outBounce(double t) {
    const n = 7.5625, d = 2.75;
    if (t < 1 / d) return n * t * t;
    if (t < 2 / d) return n * (t -= 1.5 / d) * t + 0.75;
    if (t < 2.5 / d) return n * (t -= 2.25 / d) * t + 0.9375;
    return n * (t -= 2.625 / d) * t + 0.984375;
  }
}

/// Thrown inside a sequence whose match has been left, to end it where it stands.
class Cut implements Exception {
  const Cut();
}

class _Job {
  _Job(this.seconds, this.each, this.ease, this.epoch);
  final double seconds;
  final void Function(double t)? each;
  final double Function(double) ease;
  final int epoch;
  final done = Completer<void>();
  double age = 0;
}

/// The field's own clock. Waits and tweens run on it, so slow motion, hurrying and pausing touch them all.
class Timeline {
  final List<_Job> _jobs = [];
  int epoch = 0;
  double pace = 1, slow = 1;
  bool paused = false;

  Future<void> wait(double seconds) => tween(seconds, null);

  Future<void> tween(
    double seconds,
    void Function(double t)? each, {
    double Function(double) ease = Ease.none,
  }) {
    final job = _Job(seconds, each, ease, epoch);
    _jobs.add(job);
    return job.done.future;
  }

  /// Runs [body], letting a [cut] end it quietly.
  Future<bool> run(Future<void> Function() body) async {
    try {
      await body();
      return true;
    } on Cut {
      return false;
    }
  }

  void spawn(Future<void> Function() body) => unawaited(run(body));

  void cut() {
    epoch++;
    pace = slow = 1;
    final gone = [..._jobs];
    _jobs.clear();
    for (final j in gone) {
      j.done.completeError(const Cut());
    }
  }

  double tick(double real) {
    if (paused) return 0;
    final dt = real * pace * slow;
    for (final j in [..._jobs]) {
      if (j.epoch != epoch) continue;
      j.age += dt;
      final t = j.seconds <= 0 ? 1.0 : clamp01(j.age / j.seconds);
      j.each?.call(j.ease(t));
      if (t >= 1 && _jobs.remove(j)) j.done.complete();
    }
    return dt;
  }
}
