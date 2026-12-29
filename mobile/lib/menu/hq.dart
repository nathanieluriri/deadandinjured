import 'dart:async';

import 'package:engine/engine.dart';
import 'package:flutter/widgets.dart';

import '../audio/sound.dart';
import '../career/store.dart';
import '../field/battlefield.dart';
import '../match/controller.dart';
import '../match/field.dart';
import '../match/source.dart';
import '../net/api.dart';
import '../net/remote.dart';
import '../platform/updater.dart';

enum Place { corner, war, map, front, signals, radio, board, manual, tag, daily, settings }

/// Runs the game: where the player is, the match being played and everything that outlives a screen.
class Hq extends ChangeNotifier {
  Hq({required this.store, required this.sound, required this.api, required this.updater}) {
    _levels();
  }
  final Store store;
  final Sound sound;
  final Api api;
  final Updater updater;
  Battlefield? world;
  Field get field => world ?? const EmptyField();
  bool systemReduced = false;
  bool get reduced => store.reduced ?? systemReduced;

  Place place = Place.corner;
  MatchController? match;
  Level? level;
  Debrief? debrief;
  int front = 0;
  Battle? battle;

  Search? search;
  String radio = '';
  String? hosting;

  /// An invite that opened the app.
  String? invited;

  void _levels() => sound.levels(effects: store.effects, music: store.music, ambience: store.ambience);

  void settings(void Function(Store) edit) {
    store.change(edit);
    _levels();
    match
      ?..haptics = store.haptics
      ..reduced = reduced;
    world?.reduced = reduced;
    notifyListeners();
  }

  void ready(Battlefield w) {
    world = w;
    w
      ..reduced = reduced
      ..uniform = store.uniformColor;
    sound.mood = Mood.menu;
    notifyListeners();
  }

  void go(Place to) {
    if (to == place && match == null) return;
    if (place == Place.radio && to != Place.radio) stopSearch();
    place = to;
    sound
      ..play('step')
      ..mood = Mood.menu
      ..place = to.name;
    final w = world;
    if (w != null) {
      w
        ..trench = true
        ..parade(to == Place.front);
      const shots = {
        Place.war: 'war',
        Place.map: 'map',
        Place.front: 'front',
        Place.signals: 'signals',
        Place.radio: 'radio',
        Place.board: 'board',
        Place.manual: 'manual',
      };
      final shot = shots[to] ?? 'corner';
      reduced ? w.shot(shot, seconds: 0) : w.travel(shot);
    }
    notifyListeners();
  }

  /// A press on the world itself, in the corner.
  void touch(Offset at, Size size) {
    switch (world?.signAt(at.dx, at.dy, size.width, size.height)) {
      case 'solo':
        go(Place.war);
      case 'friend':
        go(Place.signals);
      case 'quick':
        go(Place.radio);
      case 'board':
        go(Place.board);
      case 'drill':
        drill();
    }
  }

  // ---- matches

  String get me => api.player?.name ?? (store.name.isEmpty ? 'You' : store.name);

  void drill() => _begin(DrillMatch(me), MatchKind.drill);

  void solo(Level l) => _begin(LocalMatch(l, me, orders: store.orders), MatchKind.solo, level: l);

  void fight(Battle b) => _begin(
    LocalMatch(b.level, me, battle: b),
    MatchKind.battle,
    level: b.level,
    battle: b,
  );

  void room(String code, MatchKind kind) => _begin(RemoteMatch(api, code), kind);

  void watch(Json recording) => _begin(ReplayMatch(recording), MatchKind.replay);

  void _begin(MatchSource source, MatchKind kind, {Level? level, Battle? battle}) {
    stopSearch();
    match?.dispose();
    this.level = level;
    this.battle = battle;
    debrief = null;
    world
      ?..parade(false)
      ..reset();
    final m = match = MatchController(
      source: source,
      field: field,
      sound: sound,
      kind: kind,
      battle: battle,
      haptics: store.haptics,
      reduced: reduced,
      onOver: (s, r) {
        debrief = store.finish(kind, s, battle: battle, level: level);
        if (kind != MatchKind.drill && s.result!['winner'] != 'none') {
          store.keep(r, battle?.name ?? s.oppName, s.result!['winner'] as String);
        }
        if (!source.local) unawaited(api.refresh().catchError((_) {}));
        if (kind == MatchKind.solo || kind == MatchKind.battle) _record(s);
      },
    );
    Timer(const Duration(seconds: 2), () {
      if (match == m) world?.trench = false;
    });
    m.start();
    notifyListeners();
  }

  void _record(MatchState s) {
    final result = const {'me': 'win', 'opp': 'loss', 'draw': 'draw'}[s.result!['winner']];
    if (api.player == null || result == null) return;
    unawaited(api.call('/api/solo', {'result': result}).catchError((_) => <String, Object?>{}));
  }

  void leave([Place to = Place.corner]) {
    final m = match;
    if (m == null) return;
    if (!m.source.local && m.state?.phase != 'over') m.source.send({'t': 'leave'});
    match = null;
    m.dispose();
    hosting = null;
    world
      ?..cut()
      ..reset();
    place = Place.radio;
    go(to);
  }

  // ---- quick match

  void seek() {
    search?.cancel();
    radio = 'Tuning in';
    go(Place.radio);
    sound.play('radio');
    search = Search(
      api,
      store.orders,
      onQueue: (n) {
        radio = n > 1 ? '$n soldiers on the air' : 'You are the only one on the air';
        notifyListeners();
      },
      onMatched: (code) {
        search = null;
        sound.play('found');
        room(code, MatchKind.quick);
      },
      onFail: () {
        radio = 'The radio lost the signal.';
        search = null;
        notifyListeners();
      },
    );
    notifyListeners();
  }

  void stopSearch() {
    search?.cancel();
    search = null;
  }

  // ---- links

  void open(Uri link) {
    final m = RegExp(r'^/?(?:r/)?([A-Za-z0-9]{5})/?$')
        .firstMatch(link.host == 'r' ? 'r${link.path}' : link.path);
    final code = m?[1]?.toUpperCase();
    if (code == null || !roomRe.hasMatch(code)) return;
    if (match != null && match!.state?.phase != 'over') {
      match!.say('Invite $code is waiting. Finish this battle first.');
      invited = code;
      return;
    }
    if (match != null) leave();
    invited = code;
    go(Place.signals);
  }
}
