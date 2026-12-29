import 'rules.dart';

const drillCode = '5019';
const lessons = ['Fire', 'Injured', 'Dead', 'Missed', 'Recon', 'Smoke', 'Marking', 'Sniper', 'Crack it'];

/// A piece of the sergeant's slip, for the screen to draw.
sealed class Bit {
  const Bit();
}

class Words extends Bit {
  const Words(this.text);
  final String text;
}

/// Digits drawn as tiles. [marks] styles single tiles: `dead`, `in`, `out` or empty.
class Tiles extends Bit {
  const Tiles(this.digits, {this.want = false, this.marks});
  final String digits;
  final bool want;
  final List<String>? marks;
}

/// A result tag: `d` for dead, `i` for injured, `n` for neither.
class Pill extends Bit {
  const Pill(this.kind, this.text);
  final String kind, text;
}

/// A second line inside the slip.
class Line extends Bit {
  const Line(this.bits);
  final List<Bit> bits;
}

class Flare extends Bit {
  const Flare();
}

/// The one move the drill takes next.
sealed class Want {
  const Want();
}

class WantGuess extends Want {
  const WantGuess(this.guess);
  final String guess;
}

class WantPower extends Want {
  const WantPower(this.kind, {this.digit, this.pos});
  final String kind;
  final String? digit;
  final int? pos;
}

class WantMarks extends Want {
  const WantMarks(this.digits);
  final List<String> digits;
}

class WantFree extends Want {
  const WantFree(this.digits);
  final List<String> digits;
}

class WantNothing extends Want {
  const WantNothing();
}

/// What is known of their code so far.
class Tray {
  const Tray([this.slots = const ['?', '?', '?', '?'], this.pool = const [], this.swap = false]);
  final List<String> slots, pool;
  final bool swap;
}

class Lesson {
  const Lesson(
    this.number, {
    required this.text,
    required this.want,
    this.said = const [],
    this.legend,
    this.tray = const Tray(),
    this.ruleOut = const [],
    this.closePencil = false,
  });
  final int number;
  final List<Bit> said, text;
  final String? legend;
  final Tray tray;
  final Want want;

  /// Digits to mark out on the keypad as the lesson opens.
  final List<String> ruleOut;
  final bool closePencil;
  String get name => lessons[number];
}

Tiles _want(String s) => Tiles(s, want: true);

List<Bit> _result(Json v) {
  final guess = Tiles(v['guess'] as String);
  if (v['hits'] case final int hits) return [guess, const Words(' '), Pill('n', '$hits hits')];
  final dead = v['dead'] as int, injured = v['injured'] as int;
  if (dead == 0 && injured == 0) return [guess, const Words(' '), const Pill('n', 'nothing hit')];
  return [
    guess,
    if (dead > 0) ...[const Words(' '), Pill('d', '$dead dead')],
    if (injured > 0) ...[const Words(' '), Pill('i', '$injured injured')],
  ];
}

/// The lesson for a match state and the marks on the keypad (`in` or `out` by digit).
Lesson lesson(Json state, Map<String, String> marks) {
  final mine = (state['volleys'] as List).cast<Json>().where((v) => v['by'] == 'me').toList();
  final n = mine.length;
  final used = {for (final p in state['powers'] as List) p['kind']};
  final theirs = {for (final p in state['oppPowers'] as List) p['kind']};
  const five = Tray(['5', '?', '?', '?']);
  const fiveNine = Tray(['5', '?', '?', '?'], ['9']);

  if (n == 0) {
    return Lesson(
      0,
      said: const [Words('The drill squad hides four different digits and never fires back.')],
      text: [const Words('Fire '), _want('1234'), const Words('.')],
      want: const WantGuess('1234'),
    );
  }
  final said = _result(mine.last);
  if (n == 1) {
    return Lesson(
      1,
      said: said,
      legend: 'injured',
      text: [
        const Words('One of them is in their code, in another spot. Fire '),
        _want('5678'),
        const Words('.'),
      ],
      want: const WantGuess('5678'),
    );
  }
  if (n == 2) {
    return Lesson(
      2,
      said: said,
      legend: 'dead',
      text: [
        const Words('One of them is in their code, in the same spot. Fire '),
        _want('6782'),
        const Words('.'),
      ],
      want: const WantGuess('6782'),
    );
  }
  if (!used.contains('recon')) {
    return Lesson(
      3,
      said: [
        ...said,
        const Line([
          Tiles('5678', marks: ['dead', 'out', 'out', 'out']),
          Words(' so the dead one was 5: spot 1.'),
        ]),
      ],
      legend: 'miss',
      ruleOut: const ['6', '7', '8', '2'],
      tray: five,
      text: [
        const Words('Recon asks if one digit is in their code. Send the plane for '),
        _want('9'),
        const Words('.'),
      ],
      want: const WantPower('recon', digit: '9'),
    );
  }
  if (!theirs.contains('smoke')) {
    return const Lesson(
      4,
      said: [Flare(), Words('Green flare: 9 is in their code.')],
      tray: fiveNine,
      text: [Words('Stand by.')],
      want: WantNothing(),
    );
  }
  if (!used.contains('smoke')) {
    return const Lesson(
      5,
      said: [Words('They popped smoke. Your next volley only counts hits.')],
      tray: fiveNine,
      text: [Words('You have smoke too. Pop it.')],
      want: WantPower('smoke'),
    );
  }
  if (n == 3) {
    return Lesson(
      5,
      said: const [Words('Smoke up. In a real match, their next volley would only see hits.')],
      tray: fiveNine,
      text: [const Words('Fire '), _want('5901'), const Words(' into the smoke.')],
      want: const WantGuess('5901'),
    );
  }
  if (n == 4 && !const ['5', '0', '1'].every((d) => marks[d] == 'in')) {
    return Lesson(
      6,
      said: [
        ...said,
        const Line([Words('All four are in their code. The smoke hid the spots.')]),
      ],
      tray: fiveNine,
      text: [
        const Words('Mark them in: tap the pencil, then '),
        _want('501'),
        const Words(' twice each ('),
        const Tiles('5', marks: ['out']),
        const Words(' then '),
        const Tiles('5', marks: ['in']),
        const Words(').'),
      ],
      want: const WantMarks(['5', '0', '1']),
    );
  }
  if (!used.contains('sniper')) {
    return Lesson(
      7,
      said: const [Words('All four marked.')],
      tray: const Tray(['5', '?', '?', '?'], ['9', '0', '1']),
      closePencil: true,
      text: [
        const Words('The sniper checks one digit in one spot. Pick '),
        _want('0'),
        const Words(' and the soldier in spot 2.'),
      ],
      want: const WantPower('sniper', digit: '0', pos: 1),
    );
  }
  if (n == 4) {
    return Lesson(
      8,
      said: const [Words('Hit: 0 is in spot 2.')],
      tray: const Tray(['5', '0', '?', '?'], ['9', '1']),
      text: [const Words('Fire '), _want('5091'), const Words('.')],
      want: const WantGuess('5091'),
    );
  }
  const swap = Tray(['5', '0', '9', '1'], [], true);
  if (n == 5) {
    return Lesson(
      8,
      said: [
        ...said,
        const Line([Words('5 and 0 are right. 9 and 1 are in, but swapped.')]),
      ],
      tray: swap,
      text: const [Words('Crack it: fire their code.')],
      want: const WantFree(['5', '0', '1', '9']),
    );
  }
  return Lesson(
    8,
    said: [
      ...said,
      const Line([Words('Not yet.')]),
    ],
    tray: swap,
    text: [const Words('Swap them: fire '), _want('5019'), const Words('.')],
    want: const WantGuess('5019'),
  );
}
