import 'dart:async';

import 'package:engine/engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../audio/sound.dart';
import 'field.dart';
import 'source.dart';

enum MatchKind { drill, solo, battle, room, quick, replay }

/// Words stamped over the field for a moment.
typedef Stamp = ({String big, String small, bool plain, int id});

/// The latest state of a match as this player sees it.
extension type MatchState(Json j) {
  String get phase => j['phase'] as String;
  String get code => j['code'] as String;
  int get match => j['match'] as int;
  int? get deadline => j['deadline'] as int?;
  int? get clock => j['clock'] as int?;
  bool get timeUp => j['timeUp'] == true;
  bool get lastStand => j['lastStand'] == true;
  int get turnMs => j['turnMs'] as int? ?? 45000;
  Orders? get orders => j['orders'] == null ? null : Orders.clean(j['orders']);
  ({Orders me, Orders opp})? get offers {
    final o = j['offers'] as Map?;
    return o == null ? null : (me: Orders.clean(o['me']), opp: Orders.clean(o['opp']));
  }

  String? get stand => j['stand'] as String?;
  Map get me => j['me'] as Map;
  Map? get opp => j['opp'] as Map?;
  bool get myTurn => j['turn'] == 'me';
  String? get turn => j['turn'] as String?;
  List<Json> get volleys => (j['volleys'] as List).cast<Json>();
  List<Json> get powers => (j['powers'] as List).cast<Json>();
  List<Json> get oppPowers => (j['oppPowers'] as List).cast<Json>();
  Map? get result => j['result'] as Map?;
  bool get called => (j['rematch'] as Map?)?['me'] == true;
  bool get theyCalled => (j['rematch'] as Map?)?['opp'] == true;
  String get oppName => opp?['name'] as String? ?? 'The enemy';
  int get crates => me['supplies'] as int? ?? 0;
}

/// Holds the latest state, the typed guess and the pencil marks, and plays events one at a time. State is the truth;
/// events only drive the show.
class MatchController extends ChangeNotifier {
  MatchController({
    required this.source,
    required this.field,
    required this.sound,
    required this.kind,
    this.battle,
    this.haptics = true,
    this.reduced = false,
    this.onOver,
    this.now = wallClock,
  }) {
    source.onMessage = _hear;
  }

  final MatchSource source;
  final Field field;
  final Sound sound;
  final MatchKind kind;
  final Battle? battle;
  bool haptics, reduced;
  final int Function() now;

  /// Called once for each finished match with its final state and recording.
  final void Function(MatchState state, Recording recording)? onOver;

  MatchState? state;
  String input = '';
  int? cursor;
  final Map<String, String> marks = {};

  /// Pencil marks by digit and spot, such as `53`: digit 5 in spot 3 (from 0), `in` or `out`.
  final Map<String, String> grid = {};
  Stamp? stamp;
  String hint = '', announcement = '';
  String? toast, speech, theirTaunt, myTaunt;
  int beat = -1, theirAim = 0;
  bool scope = false, scopeKick = false, online = true, lineCut = false, told = false, theyCalled = false;
  ({String text, String line, String winner})? verdict;
  Lesson? lesson;
  String connection = '';
  bool paused = false;

  final _recording = Recording();
  final List<(Json, int)> _queue = [];
  bool _busy = false, _firing = false, _powerSent = false, _dead = false;
  int _run = 0, _stampId = 0, _offset = 0, _reported = -1;
  int _lastTaunt = 0;
  Timer? _tick;
  int _lastSecond = -1;

  bool get busy => _busy || _queue.isNotEmpty;
  bool get helps => source.local;
  int get serverNow => now() + _offset;

  void start() {
    sound.mood = Mood.battle;
    source.start();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => _clockTick());
  }

  @override
  void dispose() {
    _dead = true;
    _run++;
    _tick?.cancel();
    source.close();
    super.dispose();
  }

  void _changed() {
    if (!_dead) notifyListeners();
  }

  // ---- hearing

  void _hear(Json m) {
    if (_dead) return;
    _recording.add(m);
    switch (m['t']) {
      case 'state' || 'rps' || 'volley' || 'power' || 'over' || 'laststand' || 'timeup' || 'restart':
        if (m['t'] == 'state') {
          _offset = (m['now'] as int) - now();
          if (kind != MatchKind.replay) _reportOver(MatchState(m));
        }
        _queue.add((m, _run));
        _pump();
      case 'assigned':
        say('Out of time: HQ assigned your code, ${m['code']}');
      case 'picked':
        sound.play('click');
        hint = '${state?.oppName ?? 'They'} picked.';
      case 'joined':
        if (!source.local) say('${m['name']} joined');
      case 'ready':
        sound.play('lock', far: true);
        hint = '${state?.oppName ?? 'They'} hid their code.';
      case 'rematch':
        theyCalled = true;
        sound.play('ring');
        announce('${state?.oppName} is calling for a rematch.');
      case 'taunt':
        if (!muted) _taunt(m['id'] as int, mine: false);
      case 'aim':
        theirAim = m['n'] as int;
      case 'presence':
        online = m['opp'] == true;
      case 'status':
        connection = m['text'] as String? ?? '';
        lineCut = m['cut'] == true;
      case 'error':
        sound.play('error');
        _buzz(HapticFeedback.vibrate);
        say(m['msg'] as String);
        _firing = _powerSent = false;
    }
    _changed();
  }

  bool muted = false;

  void _reportOver(MatchState s) {
    if (s.phase != 'over' || s.result == null || _reported == s.match) return;
    _reported = s.match;
    onOver?.call(s, _recording);
  }

  Future<void> _pump() async {
    if (_busy) return;
    _busy = true;
    while (_queue.isNotEmpty && !_dead) {
      // Fallen behind, after a stay in the background or a lost line: skip the show and take the latest state.
      if (kind != MatchKind.replay && _queue.where((q) => q.$1['t'] == 'volley').length > 1) {
        final latest = _queue.lastWhere((q) => q.$1['t'] == 'state', orElse: () => _queue.last);
        _queue.clear();
        field.cut();
        if (latest.$1['t'] == 'state') await _guard(() => _apply(MatchState(latest.$1), quiet: true));
        continue;
      }
      final (m, run) = _queue.removeAt(0);
      if (run != _run) continue;
      await _guard(
        () => switch (m['t']) {
          'state' => _apply(MatchState(m)),
          'rps' => _rps(m),
          'volley' => _volley(m),
          'power' => _power(m),
          'over' => _over(m),
          'laststand' => _lastStand(m),
          'timeup' => _timeUp(m),
          _ => _restart(),
        },
      );
    }
    _busy = false;
    _changed();
  }

  Future<void> _guard(Future<void> Function() play) async {
    try {
      await play();
    } catch (e, s) {
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: s, library: 'match'));
    }
    _changed();
  }

  Future<void> _wait(double seconds) => reduced && seconds < 1
      ? Future.value()
      : Future.delayed(Duration(milliseconds: (seconds * 1000).round()));

  // ---- saying

  void _show(String big, [String small = '', bool plain = false]) {
    final id = ++_stampId;
    stamp = (big: big, small: small, plain: plain, id: id);
    _changed();
    Timer(const Duration(milliseconds: 1900), () {
      if (stamp?.id != id) return;
      stamp = null;
      _changed();
    });
  }

  void say(String text) {
    toast = text;
    announce(text);
    _changed();
    Timer(const Duration(milliseconds: 3200), () {
      if (toast != text) return;
      toast = null;
      _changed();
    });
  }

  void announce(String text) => announcement = text;

  void _buzz(Future<void> Function() feel) {
    if (haptics) feel();
  }

  // ---- the show

  Future<void> _apply(MatchState s, {bool quiet = false}) async {
    final prev = state;
    final fresh = prev == null || prev.match != s.match;
    final moved = fresh || prev.phase != s.phase;
    state = s;
    if (moved) {
      _firing = _powerSent = false;
      await _enter(s, fresh ? null : prev, quiet);
    }
    field
      ..smoke(true, s.me['smoke'] == true)
      ..smoke(false, s.opp?['smoke'] == true);
    if (s.phase == 'battle' && !moved && prev.turn != s.turn) {
      _firing = _powerSent = false;
      if (s.myTurn) {
        sound.play('bugle');
        _buzz(HapticFeedback.lightImpact);
        Timer(const Duration(milliseconds: 130), () => _buzz(HapticFeedback.lightImpact));
        announce('Your shot.');
        hint = s.lastStand ? 'Last stand. One shot to draw level.' : '';
      } else {
        sound.play('radio');
        hint = s.lastStand ? 'Their last stand.' : '${s.oppName} is taking aim. Line up your reply.';
      }
    }
    final tense = s.lastStand || s.volleys.any((v) => (v['dead'] as int? ?? 0) >= 3);
    sound.mood = s.phase == 'over'
        ? Mood.calm
        : tense
        ? Mood.tension
        : Mood.battle;
    if (kind == MatchKind.drill) _coach(s);
    if (s.phase == 'over' && s.result != null && verdict == null) {
      await _over(s.result!.cast<String, Object?>());
    }
    if (s.phase == 'over' && verdict != null) told = true;
  }

  Future<void> _enter(MatchState s, MatchState? prev, bool quiet) async {
    final still = quiet || reduced;
    input = '';
    cursor = null;
    switch (s.phase) {
      case 'supply':
        field.reset();
        _clear();
        field.hands(true);
        sound.play('found');
        hint = _drawNote(s);
        await field.shot('supply', seconds: still ? 0 : 1.6);
      case 'deploy':
        field.hands(false);
        input = s.me['secret'] as String? ?? '';
        field
          ..setCode(input)
          ..crate(true);
        hint = 'Hide your code: four different digits.';
        await field.shot('deploy', seconds: still ? 0 : 1.4);
      case 'battle':
        if (prev == null) field.reset();
        field
          ..hands(false)
          ..setCode(s.me['secret'] as String? ?? '')
          ..crate(false);
        await field.shot('home', seconds: still ? 0 : 1.3);
        if (!quiet) {
          kind == MatchKind.drill
              ? _show('Boot camp', 'they hold their fire', true)
              : _show('Battle', 'stations', true);
        }
        sound.play(s.myTurn ? 'bugle' : 'radio');
        hint = s.myTurn
            ? 'You fire first. Four digits, then FIRE.'
            : '${s.oppName} fires first. Line up your reply.';
      case 'over':
        break;
    }
  }

  void _clear() {
    marks.clear();
    grid.clear();
    verdict = null;
    stamp = null;
    told = theyCalled = false;
    lesson = null;
    beat = -1;
  }

  String _drawNote(MatchState s) {
    final prize = (s.orders ?? s.offers?.me)?.anySupply ?? true;
    if (s.offers != null) return 'Win the draw and your orders stand.';
    return prize ? 'Winner takes the crates. Loser fires first.' : 'Winner fires first.';
  }

  Future<void> _rps(Json m) async {
    final result = m['result'] as String;
    await field.draw(
      me: m['me'] as String,
      opp: m['opp'] as String,
      result: result,
      onBeat: (b) {
        beat = b;
        _buzz(HapticFeedback.lightImpact);
        _changed();
      },
    );
    beat = -1;
    switch (result) {
      case 'draw':
        field.hands(true);
        hint = 'Both the same. Draw again.';
        _show('Draw', 'again', true);
      case 'win':
        _show('Draw won', m['orders'] == 'me' ? 'your orders stand' : 'the crates are yours', true);
      default:
        _show('Draw lost', m['orders'] == 'opp' ? 'their orders stand' : 'but you fire first', true);
    }
    await _wait(0.9);
  }

  int number(Json v) => (state?.volleys.where((x) => x['by'] == v['by']).length ?? 0) + 1;

  Future<void> _volley(Json v) async {
    final mine = v['by'] == 'me';
    _firing = mine;
    if (mine) {
      input = '';
      cursor = null;
      if (v['miss'] != true) {
        _buzz(HapticFeedback.heavyImpact);
        for (var i = 1; i <= 4; i++) {
          Timer(Duration(milliseconds: 420 + i * 190), () => _buzz(HapticFeedback.lightImpact));
        }
      }
    }
    _changed();
    await field.volley(v, onResult: () => _volleyResult(v, mine));
    _firing = false;
  }

  void _volleyResult(Json v, bool mine) {
    sound.play('stamp');
    final who = mine ? 'Your volley' : "${state?.oppName ?? 'Their'}'s volley";
    if (v['miss'] == true) {
      _show('Misfire', mine ? 'out of time' : 'they ran out of time', true);
      announce('$who: misfire.');
      return _changed();
    }
    final spoken = (v['guess'] as String).split('').join(' ');
    if (v['hits'] case final int n) {
      _show(n == 1 ? '1 hit' : '$n hits', 'lost in the smoke', true);
      announce('$who $spoken: $n hits in the smoke.');
      return _changed();
    }
    final dead = v['dead'] as int, injured = v['injured'] as int;
    if (!mine) {
      if (dead > 0) _buzz(HapticFeedback.heavyImpact);
      if (injured > 0) _buzz(HapticFeedback.mediumImpact);
    }
    if (dead == 4) {
      _buzz(HapticFeedback.heavyImpact);
      Timer(const Duration(milliseconds: 260), () => _buzz(HapticFeedback.heavyImpact));
      _show('4 dead', mine ? 'code cracked' : 'your code is cracked');
    } else if (dead + injured == 0) {
      _show('Missed', mine ? 'nothing hit' : 'they hit nothing', true);
    } else {
      _show('$dead dead', '$injured injured');
    }
    announce('$who $spoken: $dead dead, $injured injured.');
    _changed();
  }

  Future<void> _power(Json p) async {
    final mine = p['by'] == 'me', kind = p['kind'] as String;
    if (!mine) {
      if (this.kind == MatchKind.drill) await _wait(1.6);
      say(
        '${state?.oppName ?? 'They'} ${switch (kind) {
          'recon' => 'sent a plane over your line',
          'sniper' => 'has a sniper on you',
          _ => 'popped smoke',
        }}',
      );
      if (kind == 'smoke') {
        sound.play('smoke', far: true);
        field.smoke(false, true);
        await _wait(0.9);
      } else {
        kind == 'recon' ? await field.recon(mine: false) : await field.sniper(mine: false);
      }
      return;
    }
    final result = p['result'] == true;
    final args = p['args'] as Map?;
    final digit = args?['digit'] as String? ?? '';
    switch (kind) {
      case 'recon':
        await field.recon(mine: true, found: result);
        sound.play(result ? 'yes' : 'no');
        _show('$digit ${result ? 'is in' : 'is out'}', 'recon report', true);
        marks[digit] = result ? 'in' : 'out';
        if (!result) {
          for (var i = 0; i < len; i++) {
            grid['$digit$i'] = 'out';
          }
        }
        announce('Recon: $digit ${result ? 'is' : 'is not'} in their code.');
      case 'sniper':
        final pos = args!['pos'] as int;
        await field.sniper(
          mine: true,
          spot: pos,
          hit: result,
          onScope: (on, kick) {
            scope = on;
            scopeKick = kick;
            _changed();
          },
          onSay: _speak,
        );
        sound.play(result ? 'yes' : 'no');
        _show(
          result ? 'Dead on' : 'Clean miss',
          '$digit ${result ? 'is' : 'is not'} in spot ${pos + 1}',
          true,
        );
        grid['$digit$pos'] = result ? 'in' : 'out';
        if (result) marks[digit] = 'in';
        announce('Sniper: $digit ${result ? 'is' : 'is not'} in spot ${pos + 1}.');
      default:
        sound.play('smoke');
        field.smoke(true, true);
        _show('Smoke up', 'their next volley is blind', true);
    }
    _powerSent = false;
    _changed();
    await _wait(1);
  }

  void _speak(String line) {
    speech = line;
    _changed();
    Timer(const Duration(milliseconds: 2200), () {
      if (speech != line) return;
      speech = null;
      _changed();
    });
  }

  Future<void> _lastStand(Json m) async {
    final mine = m['by'] == 'me';
    _show('Last stand', mine ? 'they get one shot back' : 'one shot to draw level');
    sound
      ..play('siren')
      ..mood = Mood.tension;
    hint = mine ? 'You cracked it. They get one last shot.' : 'Your code is cracked. One shot to draw level.';
    await _wait(1.8);
  }

  Future<void> _timeUp(Json m) async {
    final mine = m['by'] == 'me';
    _show('Time', mine ? 'your shot closes the round' : 'their shot closes the round');
    sound.play('siren');
    hint = 'Time is up. This shot closes the round, then the closest wins.';
    await _wait(1.6);
  }

  Future<void> _over(Json r) async {
    if (verdict != null) return;
    final winner = r['winner'] as String, reason = r['reason'] as String;
    hint = '';
    sound.mood = Mood.calm;
    final cue = switch (winner) {
      'me' => 'fanfare',
      'opp' => 'taps',
      'draw' => 'horn',
      _ => null,
    };
    if (cue != null) sound.play(cue);
    final text = winner == 'draw'
        ? 'STALEMATE'
        : reason == 'time' && winner != 'none'
        ? 'TIME'
        : winner == 'me'
        ? (reason == 'cracked' ? 'CRACKED' : 'VICTORY')
        : winner == 'opp'
        ? (reason == 'cracked' ? 'OVERRUN' : 'FORFEIT')
        : 'NO MATCH';
    final codes = r['codes'] as Map?;
    await field.ending(
      winner: winner,
      reason: reason,
      theirCode: codes?['opp'] as String?,
      onVerdict: () {
        verdict = (text: text, line: verdictLine(winner, reason), winner: winner);
        sound.play('stamp');
        _buzz(HapticFeedback.heavyImpact);
        announce('$text. ${verdictLine(winner, reason)}');
        _changed();
      },
    );
    await _wait(0.8);
    if (state?.phase == 'over') told = true;
  }

  static String verdictLine(String winner, String reason) => switch ((winner, reason)) {
    ('me', 'cracked') => 'their code is yours',
    ('opp', 'cracked') => 'they have your code',
    ('draw', 'cracked') => 'both codes cracked',
    ('me', 'time') => 'you were closest',
    ('opp', 'time') => 'they were closest',
    ('draw', _) => 'nothing between you',
    ('me', 'timeout') => 'they stopped firing',
    ('opp', 'timeout') => 'you stopped firing',
    ('me', 'left') => 'they left the field',
    ('opp', 'left') => 'you left the field',
    _ => 'nobody came',
  };

  Future<void> _restart() async {
    _clear();
    field.reset();
  }

  void _coach(MatchState s) {
    if (s.phase != 'battle') {
      lesson = null;
      return;
    }
    final next = lessonFor(s.j, marks);
    if (lesson == null || lesson!.number != next.number) {
      for (final d in next.ruleOut) {
        marks[d] = 'out';
      }
      if (const bool.fromEnvironment('LOG_LESSONS')) debugPrint('lesson ${next.number}');
    }
    lesson = next;
  }

  // ---- playing

  bool get canType {
    final s = state;
    if (s == null || kind == MatchKind.replay) return false;
    if (s.phase == 'deploy') return s.me['secret'] == null && !_firing;
    return s.phase == 'battle' && !_firing;
  }

  bool get canFire {
    final s = state;
    if (s == null || kind == MatchKind.replay || input.length != 4 || _firing || paused) return false;
    if (s.phase == 'deploy') return s.me['secret'] == null;
    return s.phase == 'battle' && s.myTurn && !busy && !_powerSent;
  }

  /// The digits in the drums, with a space for each empty one.
  List<String> get drums => [for (var i = 0; i < 4; i++) i < _slots.length ? _slots[i] : ''];
  List<String> get _slots => input.padRight(4).split('').map((c) => c == ' ' ? '' : c).toList();

  bool allows(String d) {
    final want = lesson?.want;
    return switch (want) {
      WantGuess(:final guess) => input.length < 4 && guess[input.length] == d,
      WantFree(:final digits) => digits.contains(d),
      WantNothing() || WantPower() || WantMarks() => false,
      _ => true,
    };
  }

  void press(String d) {
    if (!canType || paused) return;
    if (!allows(d) || (cursor == null && (input.length >= 4 || input.contains(d)))) {
      sound.play('error', gain: 0.5);
      return;
    }
    if (cursor case final at?) {
      final had = input.indexOf(d);
      final slots = input.split('');
      if (had >= 0) slots[had] = slots[at];
      slots[at] = d;
      input = slots.join();
      cursor = null;
    } else {
      input += d;
    }
    sound.play('key$d');
    _buzz(HapticFeedback.selectionClick);
    _typed();
  }

  void back() {
    if (!canType || input.isEmpty) return;
    input = input.substring(0, input.length - 1);
    cursor = null;
    sound.play('del');
    _buzz(HapticFeedback.selectionClick);
    _typed();
  }

  void clearInput() {
    input = '';
    cursor = null;
    _typed();
  }

  void _typed() {
    if (state?.phase == 'deploy') field.setCode(input);
    if (state?.phase == 'battle' && !source.local) source.send({'t': 'aim', 'n': input.length});
    _changed();
  }

  void pickDrum(int i) {
    if (!canType || i >= input.length || lesson != null) return;
    cursor = cursor == i ? null : i;
    sound.play('click');
    _changed();
  }

  void swapDrums(int a, int b) {
    if (!canType || lesson != null || a >= input.length || b >= input.length || a == b) return;
    final s = input.split('');
    final held = s[a];
    s[a] = s[b];
    s[b] = held;
    input = s.join();
    cursor = null;
    sound.play('clack');
    _typed();
  }

  void reuse(String guess) {
    if (!canType || state?.phase != 'battle' || lesson != null) return;
    input = guess;
    cursor = null;
    sound.play('clack');
    _typed();
  }

  void randomiseCode() {
    if (state?.phase != 'deploy' || !canType) return;
    input = randomCode();
    _typed();
  }

  void fire() {
    final s = state;
    if (s == null || paused) return;
    if (!canFire) {
      if (input.length < 4) sound.play('error', gain: 0.5);
      return;
    }
    if (lesson?.want case WantGuess(:final guess) when guess != input) return sound.play('error');
    _firing = true;
    if (s.phase == 'deploy') {
      field.lockCode();
      _buzz(HapticFeedback.mediumImpact);
      source.send({'t': 'deploy', 'code': input});
      hint = 'Code hidden. Waiting for ${s.oppName}.';
    } else {
      source.send({'t': 'fire', 'guess': input});
    }
    _changed();
  }

  void pick(String hand) {
    final s = state;
    if (s == null || s.phase != 'supply' || s.me['pick'] != null || busy) return;
    sound.play('lock');
    _buzz(HapticFeedback.mediumImpact);
    source.send({'t': 'pick', 'pick': hand});
  }

  /// Why a supply cannot go out now, or null when it can.
  String? why(String power) {
    final s = state;
    if (s == null || s.phase != 'battle' || kind == MatchKind.replay) return 'Not now';
    if (!(s.orders ?? Orders.standard).allows(power)) return 'Off in these orders';
    if (lesson?.want case final w?) {
      if (w is! WantPower || w.kind != power) return 'Follow the sergeant first';
    }
    if (s.crates < 1) return 'No crates left';
    if (!s.myTurn) return 'Wait for your turn';
    if (kind != MatchKind.drill && s.me['powerUsed'] == true) return 'One supply a turn';
    if (power == 'smoke' && s.me['smoke'] == true) return 'Your smoke is already up';
    if (busy || _firing || _powerSent) return 'Stand by';
    return null;
  }

  bool usePower(String power, {String? digit, int? pos}) {
    if (why(power) != null) {
      sound.play('error');
      return false;
    }
    if (lesson?.want case WantPower(digit: final d, pos: final p)
        when (d != null && d != digit) || (p != null && p != pos)) {
      sound.play('error');
      return false;
    }
    _powerSent = true;
    sound.play('radio');
    _buzz(HapticFeedback.mediumImpact);
    source.send({'t': 'power', 'kind': power, 'digit': ?digit, 'pos': ?pos});
    _changed();
    return true;
  }

  void mark(String d) {
    final next = switch (marks[d]) {
      null => 'out',
      'out' => 'in',
      _ => null,
    };
    next == null ? marks.remove(d) : marks[d] = next;
    sound.play(next == 'in' ? 'tick_hi' : 'tick_lo');
    _buzz(HapticFeedback.selectionClick);
    if (state != null && kind == MatchKind.drill) _coach(state!);
    _changed();
  }

  void markCell(String d, int pos) {
    final k = '$d$pos';
    final next = switch (grid[k]) {
      null => 'out',
      'out' => 'in',
      _ => null,
    };
    next == null ? grid.remove(k) : grid[k] = next;
    sound.play(next == 'in' ? 'tick_hi' : 'tick_lo');
    _changed();
  }

  static const taunts = ['Salute', 'Fire in the hole!', 'Ha ha ha', 'Good game', 'Come on then', 'Boom'];

  void taunt(int id) {
    final t = now();
    if (t - _lastTaunt < 1300 || kind == MatchKind.replay) return;
    _lastTaunt = t;
    source.send({'t': 'taunt', 'id': id});
    _taunt(id, mine: true);
  }

  void _taunt(int id, {required bool mine}) {
    if (id < 0 || id >= taunts.length) return;
    sound.play('taunt$id', gain: mine ? 1 : 0.7);
    if (mine && id == 0) field.salute();
    mine ? myTaunt = taunts[id] : theirTaunt = taunts[id];
    _changed();
    Timer(const Duration(milliseconds: 2200), () {
      mine ? myTaunt = null : theirTaunt = null;
      _changed();
    });
  }

  void rematch([Orders? offer]) {
    if (state == null || state!.called) return;
    sound.play('crank');
    source.send({'t': 'rematch', if (state!.offers != null) 'orders': (offer ?? state!.offers!.me).toJson()});
    _changed();
  }

  void hurry() => field.hurry();

  void pause(bool on) {
    paused = on;
    if (source.canPause) {
      on ? source.pause() : source.resume();
      field.paused = on;
      sound.quiet = on;
    }
    _changed();
  }

  // ---- clocks

  /// Seconds left on the turn, or null when nothing is counting.
  int? get turnLeft {
    final d = state?.deadline;
    if (d == null || state!.phase == 'over') return null;
    final s = ((d - serverNow) / 1000).ceil();
    return s < 0 ? 0 : s;
  }

  int? get clockLeft {
    final c = state?.clock;
    if (c == null || state!.phase != 'battle') return null;
    final s = ((c - serverNow) / 1000).ceil();
    return s < 0 ? 0 : s;
  }

  void _clockTick() {
    if (_dead || paused || state == null) return;
    final left = turnLeft;
    if (left != _lastSecond) {
      _lastSecond = left ?? -1;
      final mine = state!.myTurn || state!.phase == 'supply' || state!.phase == 'deploy';
      if (left != null && left > 0 && left <= 10 && mine && !_firing) {
        sound.play(left <= 3 ? 'tick_hi' : 'tick_lo');
        _buzz(HapticFeedback.lightImpact);
      }
    }
    _changed();
  }
}

Lesson lessonFor(Json state, Map<String, String> marks) => lesson(state, marks);
