import 'campaign.dart';

const ranks = [
  'Private',
  'Lance Corporal',
  'Corporal',
  'Sergeant',
  'Staff Sergeant',
  'Warrant Officer',
  'Second Lieutenant', //
  'Lieutenant', 'Captain', 'Major', 'Lieutenant Colonel', 'Colonel', 'Brigadier', 'Major General',
  'Lieutenant General', 'General', 'Field Marshal',
];

/// Experience needed to reach a rank.
int rankAt(int index) => 60 * index * (index + 1);
int rankOf(int xp) {
  var i = 0;
  while (i < ranks.length - 1 && xp >= rankAt(i + 1)) {
    i++;
  }
  return i;
}

/// Running totals kept on the phone.
class Totals {
  Totals([Map? j])
    : played = j?['played'] as int? ?? 0,
      won = j?['won'] as int? ?? 0,
      drawn = j?['drawn'] as int? ?? 0,
      cracked = j?['cracked'] as int? ?? 0,
      streak = j?['streak'] as int? ?? 0,
      bestStreak = j?['bestStreak'] as int? ?? 0,
      crates = j?['crates'] as int? ?? 0,
      live = j?['live'] as int? ?? 0,
      liveWon = j?['liveWon'] as int? ?? 0,
      generals = j?['generals'] as int? ?? 0,
      dailies = j?['dailies'] as int? ?? 0,
      dailyStreak = j?['dailyStreak'] as int? ?? 0;

  int played, won, drawn, cracked, streak, bestStreak, crates, live, liveWon, generals, dailies, dailyStreak;

  Map<String, Object> toJson() => {
    'played': played,
    'won': won,
    'drawn': drawn,
    'cracked': cracked,
    'streak': streak,
    'bestStreak': bestStreak, //
    'crates': crates, 'live': live, 'liveWon': liveWon, 'generals': generals, 'dailies': dailies,
    'dailyStreak': dailyStreak,
  };
}

typedef MedalTest = bool Function(Totals t, Record? r, Map<String, int> battles);

class Medal {
  const Medal(this.id, this.name, this.how, this.test);
  final String id, name, how;
  final MedalTest test;
}

int _stars(Map<String, int> b) => b.values.fold(0, (a, m) => a + (m & 1) + (m >> 1 & 1) + (m >> 2 & 1));
bool _front(Map<String, int> b, int i) => fronts[i].battles.every((x) => (b[x.id] ?? 0) & 1 == 1);

final medals = <Medal>[
  Medal('blood', 'First Blood', 'Win a match', (t, r, b) => t.won >= 1),
  Medal('ten', 'Ten Down', 'Win ten matches', (t, r, b) => t.won >= 10),
  Medal('fifty', 'Old Campaigner', 'Win fifty matches', (t, r, b) => t.won >= 50),
  Medal('hundred', 'Centurion', 'Win a hundred matches', (t, r, b) => t.won >= 100),
  Medal(
    'five',
    'Five Shots',
    'Crack a code in five shots or fewer',
    (t, r, b) => r != null && r.cracked && r.shots <= 5,
  ),
  Medal(
    'four',
    'Four Shots',
    'Crack a code in four shots or fewer',
    (t, r, b) => r != null && r.cracked && r.shots <= 4,
  ),
  Medal(
    'three',
    'Three Shots',
    'Crack a code in three shots or fewer',
    (t, r, b) => r != null && r.cracked && r.shots <= 3,
  ),
  Medal(
    'stand',
    'Last Stand',
    'Draw level on a last stand',
    (t, r, b) => r != null && r.outcome == 'draw' && r.lastStand,
  ),
  Medal('bare', 'Bare Hands', 'Win without a crate', (t, r, b) => r != null && r.won && r.cratesUsed == 0),
  Medal(
    'spent',
    'Nothing Left',
    'Win with every crate spent',
    (t, r, b) => r != null && r.won && r.cratesUsed >= 3 && r.cratesLeft == 0,
  ),
  Medal(
    'clean',
    'Clean Sheet',
    'Win before they score a dead',
    (t, r, b) => r != null && r.won && r.theirBest == 0,
  ),
  Medal(
    'close',
    'By a Whisker',
    'Win after they hit three dead',
    (t, r, b) => r != null && r.won && r.theirBest == 3,
  ),
  Medal(
    'swap',
    'All Four, All Wrong',
    'Score four injured in one volley',
    (t, r, b) => r != null && r.bestInjured == 4,
  ),
  Medal(
    'blind',
    'Through the Smoke',
    'Win after firing into smoke',
    (t, r, b) => r != null && r.won && r.smoked,
  ),
  Medal('clock', 'On the Bell', 'Win on the clock', (t, r, b) => r != null && r.won && r.reason == 'time'),
  Medal('general', 'Outranked', 'Beat the General', (t, r, b) => t.generals >= 1),
  Medal('general5', 'Court Martial', 'Beat the General five times', (t, r, b) => t.generals >= 5),
  Medal('streak3', 'Three in a Row', 'Win three in a row', (t, r, b) => t.bestStreak >= 3),
  Medal('streak7', 'Unbroken', 'Win seven in a row', (t, r, b) => t.bestStreak >= 7),
  Medal('crates', 'Quartermaster', 'Spend fifty crates', (t, r, b) => t.crates >= 50),
  Medal('live', 'Over the Wire', 'Play a match against a person', (t, r, b) => t.live >= 1),
  Medal('live10', 'Known to the Enemy', 'Win ten matches against people', (t, r, b) => t.liveWon >= 10),
  Medal('trench', 'The Trench', 'Take the Trench', (t, r, b) => _front(b, 0)),
  Medal('airfield', 'The Airfield', 'Take the Airfield', (t, r, b) => _front(b, 1)),
  Medal('marsh', 'The Marsh', 'Take the Marsh', (t, r, b) => _front(b, 2)),
  Medal('capital', 'The Capital', 'Take the Capital', (t, r, b) => _front(b, 3)),
  Medal('stars36', 'Half the Chest', 'Earn 36 campaign medals', (t, r, b) => _stars(b) >= 36),
  Medal('stars72', 'The Whole Chest', 'Earn all 72 campaign medals', (t, r, b) => _stars(b) >= 72),
  Medal('daily', 'Morning Post', 'Crack a daily code', (t, r, b) => t.dailies >= 1),
  Medal(
    'daily7',
    'Seven Mornings',
    'Crack the daily code seven days running',
    (t, r, b) => t.dailyStreak >= 7,
  ),
];

/// Something to wear. [need] says what earns it: a rank, or a number of medals.
class Kit {
  const Kit(this.id, this.name, this.color, {this.rank = 0, this.medals = 0});
  final String id, name;
  final int color, rank, medals;
  String get need => medals > 0 ? '$medals medals' : ranks[rank];
  bool open(int xp, int count) => rankOf(xp) >= rank && count >= medals;
}

const uniforms = [
  Kit('cream', 'Issue cream', 0xffffff),
  Kit('olive', 'Olive drab', 0xa9b07a, rank: 2),
  Kit('sand', 'Desert sand', 0xe8c890, rank: 4),
  Kit('sky', 'Flying corps', 0x9fc0dc, medals: 6),
  Kit('moss', 'Marsh green', 0x7fa585, medals: 10),
  Kit('plum', 'Mess dress', 0xb58aa8, rank: 8),
  Kit('gold', 'Field Marshal', 0xffcf5c, rank: 16),
];
const inks = [
  Kit('red', 'Orderly room red', 0xb3301c),
  Kit('blue', 'Censor blue', 0x2f4f8a, rank: 1),
  Kit('green', 'Quartermaster green', 0x2f6b3c, medals: 4),
  Kit('violet', 'Indelible violet', 0x5b3a7c, rank: 6),
  Kit('black', 'Staff black', 0x26211c, medals: 15),
];
