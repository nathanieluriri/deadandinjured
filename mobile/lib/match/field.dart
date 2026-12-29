import 'package:engine/engine.dart' show Json;

/// What the match asks of the world. The game draws it in 3D; tests use [EmptyField].
abstract interface class Field {
  Future<void> travel(String place);
  Future<void> shot(String name, {double seconds});
  void reset();

  /// Ends whatever is playing at once, for a player who has fallen behind.
  void cut();
  void hurry();
  set paused(bool on);

  void smoke(bool mine, bool on);
  void setCode(String code, {bool mine});
  void crate(bool on);
  void lockCode();
  void hands(bool on);
  Future<void> draw({
    required String me,
    required String opp,
    required String result,
    void Function(int beat)? onBeat,
  });

  /// Plays one volley and calls [onResult] when the smoke has cleared enough to read it.
  Future<void> volley(Json v, {required void Function() onResult});
  Future<void> recon({required bool mine, bool? found});
  Future<void> sniper({
    required bool mine,
    int? spot,
    bool? hit,
    void Function(bool on, bool kick)? onScope,
    void Function(String line)? onSay,
  });
  Future<void> ending({
    required String winner,
    required String reason,
    String? theirCode,
    required void Function() onVerdict,
  });
  void salute();
}

class EmptyField implements Field {
  const EmptyField();
  @override
  Future<void> travel(String place) async {}
  @override
  Future<void> shot(String name, {double seconds = 1}) async {}
  @override
  void reset() {}
  @override
  void cut() {}
  @override
  void hurry() {}
  @override
  set paused(bool on) {}
  @override
  void smoke(bool mine, bool on) {}
  @override
  void setCode(String code, {bool mine = true}) {}
  @override
  void crate(bool on) {}
  @override
  void lockCode() {}
  @override
  void hands(bool on) {}
  @override
  Future<void> draw({
    required String me,
    required String opp,
    required String result,
    void Function(int beat)? onBeat,
  }) async {
    for (var i = 0; i < 4; i++) {
      onBeat?.call(i);
    }
  }

  @override
  Future<void> volley(Json v, {required void Function() onResult}) async => onResult();
  @override
  Future<void> recon({required bool mine, bool? found}) async {}
  @override
  Future<void> sniper({
    required bool mine,
    int? spot,
    bool? hit,
    void Function(bool on, bool kick)? onScope,
    void Function(String line)? onSay,
  }) async {}
  @override
  Future<void> ending({
    required String winner,
    required String reason,
    String? theirCode,
    required void Function() onVerdict,
  }) async => onVerdict();
  @override
  void salute() {}
}
