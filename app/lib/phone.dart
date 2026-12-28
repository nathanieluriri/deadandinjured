import 'package:flutter/services.dart';

/// What the phone says about itself. Every answer can be missing, so the test never waits on one.
class Phone {
  static const _channel = MethodChannel('phone');

  String name = 'This phone', android = '?', gpu = '?', engine = '?';
  double ram = 0, hz = 0;
  int cores = 0, bits = 0;
  bool saver = false, auto = false;

  static Future<T?> _ask<T>(String what) async {
    try {
      return await _channel.invokeMethod<T>(what);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<Phone> ask() async {
    final m = await _ask<Map<Object?, Object?>>('about') ?? const {};
    return Phone()
      ..name = m['phone'] as String? ?? 'This phone'
      ..android = m['android'] as String? ?? '?'
      ..gpu = m['gpu'] as String? ?? '?'
      ..engine = m['engine'] as String? ?? '?'
      ..ram = m['ram'] as double? ?? 0
      ..hz = m['hz'] as double? ?? 0
      ..cores = m['cores'] as int? ?? 0
      ..bits = m['bits'] as int? ?? 0
      ..saver = m['saver'] as bool? ?? false
      ..auto = m['auto'] as bool? ?? false;
  }

  /// Seconds since the app was tapped open.
  static Future<double> age() async => (await _ask<int>('age') ?? 0) / 1000;

  /// Megabytes in use, and how many of them are pictures and drawing.
  static Future<(double, double)> memory() async {
    final m = await _ask<Map<Object?, Object?>>('memory') ?? const {};
    return (m['total'] as double? ?? 0, m['graphics'] as double? ?? 0);
  }

  String get line =>
      '$name, Android $android, ${ram.toStringAsFixed(1)} GB, $cores cores, $bits-bit, $gpu ($engine), ${hz.round()} Hz${saver ? ', battery saver on' : ''}';
}
