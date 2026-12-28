import 'dart:math' as math;
import 'dart:ui';

/// How one part of the test went, from the times Flutter keeps for every frame it shows.
class Score {
  Score._(this.name, this.frames, this.onTime, this.under33, this.worst, this.build95, this.draw95, this.work95);

  factory Score.of(String name, List<FrameTiming> all) {
    final gaps = <double>[];
    for (var i = 1; i < all.length; i++) {
      final a = all[i - 1].timestampInMicroseconds(FramePhase.vsyncStart);
      final b = all[i].timestampInMicroseconds(FramePhase.vsyncStart);
      gaps.add((b - a) / 1000);
    }
    double ms(Duration d) => d.inMicroseconds / 1000;
    final build = [for (final f in all) ms(f.buildDuration)];
    final draw = [for (final f in all) ms(f.rasterDuration)];
    final work = [for (final f in all) math.max(ms(f.buildDuration), ms(f.rasterDuration))];
    return Score._(
      name,
      all.length,
      share(gaps, onTimeGap),
      share(gaps, steadyGap),
      gaps.isEmpty ? 0 : gaps.reduce(math.max),
      percentile(build, 0.95),
      percentile(draw, 0.95),
      percentile(work, 0.95),
    );
  }

  // A screen only changes on its own beat, so a frame that missed a 60 a second beat shows as a
  // gap of 33 ms, never 20. Halfway between the two tells them apart, whatever the clock's jitter.
  static const onTimeGap = 25.0, steadyGap = 41.0;
  static const budget = 16.7, frozen = 100.0;

  final String name;
  final int frames;

  /// Percent of frames that kept to 60 a second, and to 30.
  final double onTime, under33;

  /// The longest a picture stood still, in milliseconds.
  final double worst;

  /// What 95 in 100 frames took to work out, to draw, and the slower of the two.
  final double build95, draw95, work95;

  bool get passes => frames > 0 && onTime >= 95 && work95 < budget && worst <= frozen;

  static double share(List<double> gaps, double limit) =>
      gaps.isEmpty ? 0 : 100 * gaps.where((g) => g <= limit).length / gaps.length;

  static double percentile(List<double> values, double p) {
    if (values.isEmpty) return 0;
    final sorted = [...values]..sort();
    return sorted[math.min(sorted.length - 1, (sorted.length * p).floor())];
  }

  String get line =>
      '$name: ${onTime.toStringAsFixed(1)}% on time, longest pause ${worst.round()} ms, '
      '95% took under ${work95.toStringAsFixed(1)} ms (${build95.toStringAsFixed(1)} + ${draw95.toStringAsFixed(1)}), '
      '${under33.toStringAsFixed(1)}% held 30, $frames frames';
}
