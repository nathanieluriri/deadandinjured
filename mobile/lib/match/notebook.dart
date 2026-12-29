import 'package:engine/engine.dart' hide Tiles;
import 'package:flutter/widgets.dart';

import '../ui/objects.dart';
import '../ui/theme.dart';
import 'controller.dart';

enum Page { yours, theirs, compare, pencil }

/// The ruled notebook. Closed it shows the last few volleys; open it holds both sides and the pencil grid.
class Notebook extends StatefulWidget {
  const Notebook(
    this.match, {
    super.key,
    required this.open,
    required this.onToggle,
    this.docked = false,
    this.page,
  });
  final MatchController match;
  final bool open, docked;
  final VoidCallback onToggle;
  final ValueNotifier<Page>? page;

  @override
  State<Notebook> createState() => _NotebookState();
}

class _NotebookState extends State<Notebook> {
  late final page = widget.page ?? ValueNotifier(Page.yours);
  final _scroll = ScrollController();
  int _seen = 0;

  @override
  void initState() {
    super.initState();
    page.addListener(_turned);
  }

  void _turned() => setState(() {});

  @override
  void dispose() {
    page.removeListener(_turned);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.match, s = m.state;
    if (s == null) return const SizedBox();
    final count = s.volleys.length + s.powers.length;
    if (count != _seen) {
      _seen = count;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }
    return GestureDetector(
      onVerticalDragEnd: widget.docked
          ? null
          : (d) {
              final v = d.primaryVelocity ?? 0;
              if (v < -80 && !widget.open || v > 80 && widget.open) widget.onToggle();
            },
      child: Paper(
        padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
        child: Column(
          children: [
            _tabs(s),
            Expanded(
              child: switch (page.value) {
                Page.yours => _Pages(m, mine: true, scroll: _scroll),
                Page.theirs => _Pages(m, mine: false, scroll: _scroll),
                Page.compare => _Compare(m),
                Page.pencil => PencilGrid(m),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabs(MatchState s) {
    int n(String by) => s.volleys.where((v) => v['by'] == by).length;
    final names = {
      Page.yours: 'Yours ${n('me')}',
      Page.theirs: 'Theirs ${n('opp')}',
      Page.compare: 'Both',
      Page.pencil: 'Pencil',
    };
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          for (final e in names.entries)
            Expanded(
              flex: e.key.index < 2 ? 5 : 4,
              child: Press(
                label: 'Notebook: ${e.value}',
                selected: page.value == e.key,
                lift: false,
                onTap: () => page.value = e.key,
                child: Container(
                  margin: const EdgeInsets.fromLTRB(2, 7, 2, 7),
                  decoration: BoxDecoration(
                    color: page.value == e.key ? Tone.ink : const Color(0x18000000),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Center(
                    child: FittedBox(
                      child: Text(
                        e.value,
                        style: Type.typedBold.copyWith(
                          fontSize: 15,
                          color: page.value == e.key ? Tone.paper : Tone.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          if (!widget.docked)
            Press(
              label: widget.open ? 'Close the notebook' : 'Open the notebook',
              onTap: widget.onToggle,
              child: SizedBox(
                width: 44,
                height: 44,
                child: Center(
                  child: RotatedBox(
                    quarterTurns: widget.open ? 3 : 1,
                    child: const Icon2(Glyph.back, size: 22, color: Tone.ink),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Volleys and supply reports in the order they happened.
List<({int? n, Json row})> pagesOf(MatchState s, bool mine) {
  final by = mine ? 'me' : 'opp';
  final volleys = [for (final (i, v) in s.volleys.indexed) (v, i)].where((e) => e.$1['by'] == by).toList();
  final powers = [...(mine ? s.powers : s.oppPowers)];
  final rows = <({int? n, Json row})>[];
  for (final (i, (v, at)) in volleys.indexed) {
    while (powers.isNotEmpty && (powers.first['at'] as int) <= at) {
      rows.add((n: null, row: powers.removeAt(0)));
    }
    rows.add((n: i + 1, row: v));
  }
  return [...rows, for (final p in powers) (n: null, row: p)];
}

String report(Json p, {required bool mine}) {
  final a = p['args'] as Map?;
  return switch (p['kind']) {
    'recon' when mine => '${a?['digit']} ${p['result'] == true ? 'is in' : 'is out'}',
    'sniper' when mine =>
      '${a?['digit']} ${p['result'] == true ? 'is' : 'is not'} in spot ${(a?['pos'] as int) + 1}',
    'recon' => 'Recon plane',
    'sniper' => 'Sniper',
    _ => 'Smoke screen',
  };
}

Glyph supplyGlyph(Object? kind) => switch (kind) {
  'recon' => Glyph.plane,
  'sniper' => Glyph.scope,
  _ => Glyph.smoke,
};

class VolleyRow extends StatelessWidget {
  const VolleyRow(
    this.v,
    this.n, {
    super.key,
    required this.mine,
    this.onTap,
    this.secret,
    this.small = false,
  });
  final Json v;
  final int? n;
  final bool mine, small;
  final VoidCallback? onTap;
  final String? secret;

  @override
  Widget build(BuildContext context) {
    final size = small ? 13.0 : 15.0;
    Widget row(List<Widget> c, String label) => Press(
      label: label,
      hint: onTap == null ? null : 'Tap to fire it again',
      onTap: onTap,
      lift: false,
      child: SizedBox(
        height: small ? 34 : 36,
        child: Row(
          children: [
            SizedBox(
              width: small ? 20 : 26,
              child: n == null
                  ? null
                  : Text('$n', style: Type.pencil.copyWith(fontSize: 20, color: Tone.faint)),
            ),
            ...c,
          ],
        ),
      ),
    );
    if (v['kind'] case final kind?) {
      final text = report(v, mine: mine);
      return row([
        Icon2(supplyGlyph(kind), size: 18, color: Tone.faint),
        const SizedBox(width: 7),
        Flexible(
          child: Text(text, maxLines: 1, style: Type.pencil.copyWith(fontSize: small ? 19 : 22)),
        ),
      ], text);
    }
    if (v['miss'] == true) {
      return row([
        Text(
          'Misfire, out of time',
          style: Type.pencil.copyWith(color: Tone.faint, fontSize: small ? 18 : 22),
        ),
      ], 'Misfire');
    }
    final guess = v['guess'] as String;
    final hits = v['hits'] as int?;
    final dead = v['dead'] as int? ?? 0, injured = v['injured'] as int? ?? 0;
    final marks = !mine && secret != null && secret!.length == 4
        ? [
            for (var i = 0; i < 4; i++)
              secret![i] == guess[i] ? 'dead' : (secret!.contains(guess[i]) ? 'in' : ''),
          ]
        : null;
    return row(
      [
        Tiles(guess, size: small ? 23 : 28, theirs: !mine && marks == null, marks: marks),
        const SizedBox(width: 4),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: hits != null
                ? Count.hits(hits, size: size)
                : dead + injured == 0
                ? Text(
                    small ? 'miss' : 'all miss',
                    style: Type.typed.copyWith(fontSize: size, color: Tone.faint),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Count.dead(dead, size: size),
                      SizedBox(width: small ? 5 : 10),
                      Count.injured(injured, size: size),
                    ],
                  ),
          ),
        ),
      ],
      '${n == null ? 'Scout' : 'Volley $n'}: ${guess.split('').join(' ')}, '
      '${hits != null ? '$hits hits' : '$dead dead, $injured injured'}',
    );
  }
}

class _Pages extends StatelessWidget {
  const _Pages(this.m, {required this.mine, required this.scroll});
  final MatchController m;
  final bool mine;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final s = m.state!;
    final rows = pagesOf(s, mine);
    final scout = mine && m.battle != null ? scoutPage(m.battle!) : null;
    if (rows.isEmpty && scout == null) {
      return Center(
        child: Text(
          mine ? 'Your volleys are written here.' : 'Their volleys are written here.',
          textAlign: TextAlign.center,
          style: Type.pencil.copyWith(color: Tone.faint),
        ),
      );
    }
    return ListView(
      controller: scroll,
      padding: EdgeInsets.zero,
      children: [
        if (scout != null) ...[
          Text('The scout\'s page', style: Type.pencil.copyWith(fontSize: 18, color: Tone.faint)),
          VolleyRow(scout, null, mine: true, onTap: () => m.reuse(scout['guess'] as String)),
        ],
        for (final r in rows)
          VolleyRow(
            r.row,
            r.n,
            mine: mine,
            secret: s.me['secret'] as String?,
            onTap: mine && r.row['guess'] != null ? () => m.reuse(r.row['guess'] as String) : null,
          ),
      ],
    );
  }
}

class _Compare extends StatelessWidget {
  const _Compare(this.m);
  final MatchController m;
  @override
  Widget build(BuildContext context) {
    final s = m.state!;
    Widget side(bool mine) => Expanded(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Text(
            mine ? 'You' : s.oppName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Type.pencil.copyWith(fontSize: 18, color: Tone.faint),
          ),
          for (final r in pagesOf(s, mine))
            if (r.row['kind'] == null)
              VolleyRow(r.row, r.n, mine: mine, small: true, secret: s.me['secret'] as String?),
        ],
      ),
    );
    return Row(children: [side(true), const SizedBox(width: 10), side(false)]);
  }
}

/// Ten digits by four spots. Recon and sniper reports fill it in; the rest is up to you.
class PencilGrid extends StatelessWidget {
  const PencilGrid(this.m, {super.key});
  final MatchController m;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final h = (box.maxHeight / 5).clamp(28.0, 48.0);
      Widget cell(Widget child, {VoidCallback? tap, String label = ''}) => Expanded(
        child: tap == null
            ? SizedBox(
                height: h,
                child: Center(child: child),
              )
            : Press(
                label: label,
                lift: false,
                onTap: tap,
                child: Container(
                  height: h,
                  decoration: BoxDecoration(border: Border.all(color: const Color(0x332b241d), width: 0.5)),
                  child: Center(child: child),
                ),
              ),
      );
      return SingleChildScrollView(
        child: Column(
          children: [
            Row(
              children: [
                SizedBox(width: 26, height: h),
                for (var d = 0; d < 10; d++)
                  cell(
                    Text(
                      '$d',
                      style: Type.typedBold.copyWith(
                        fontSize: 18,
                        color: switch (m.marks['$d']) {
                          'out' => Tone.faint,
                          'in' => Tone.deadInk,
                          _ => Tone.ink,
                        },
                        decoration: m.marks['$d'] == 'out' ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    tap: () => m.mark('$d'),
                    label: 'Digit $d, ${m.marks['$d'] == null ? 'not marked' : 'marked ${m.marks['$d']}'}',
                  ),
              ],
            ),
            for (var p = 0; p < 4; p++)
              Row(
                children: [
                  SizedBox(
                    width: 26,
                    child: Text('${p + 1}', style: Type.pencil.copyWith(color: Tone.faint)),
                  ),
                  for (var d = 0; d < 10; d++)
                    cell(
                      _mark(m.grid['$d$p'] ?? (m.marks['$d'] == 'out' ? 'faint' : null)),
                      tap: () => m.markCell('$d', p),
                      label: 'Digit $d in spot ${p + 1}, ${m.grid['$d$p'] ?? 'not marked'}',
                    ),
                ],
              ),
          ],
        ),
      );
    },
  );

  Widget _mark(String? v) => Text(
    switch (v) {
      'out' || 'faint' => '×',
      'in' => '○',
      _ => '',
    },
    style: Type.pencil.copyWith(
      fontSize: 24,
      height: 1,
      color: v == 'in' ? Tone.deadInk : (v == 'faint' ? const Color(0x556d604d) : Tone.ink),
    ),
  );
}

/// How many codes still fit everything you have been told. Only ever shown on this phone's own matches.
int codesLeft(MatchState s, Battle? battle) {
  final volleys = [
    for (final v in s.volleys)
      if (v['by'] == 'me') v,
    ?(battle == null ? null : scoutPage(battle)),
  ];
  final given = battle == null ? const <String?>[] : intel(battle);
  return allCodes.where((c) {
    for (final (i, d) in given.indexed) {
      if (d != null && c[i] != d) return false;
    }
    return s.powers.every((p) => powerAllows(c, p)) && volleys.every((v) => volleyAllows(c, v));
  }).length;
}

bool volleyAllows(String code, Json v) {
  if (v['miss'] == true) return true;
  final r = score(v['guess'] as String, code);
  if (v['hits'] case final int n) return r.dead + r.injured == n;
  return r.dead == v['dead'] && r.injured == v['injured'];
}

bool powerAllows(String code, Json p) {
  final a = p['args'] as Map?;
  return switch (p['kind']) {
    'recon' => code.contains(a!['digit'] as String) == (p['result'] == true),
    'sniper' => (code[a!['pos'] as int] == a['digit']) == (p['result'] == true),
    _ => true,
  };
}

/// Says why a guess cannot be their code, or null when it still could be.
String? contradiction(MatchState s, String guess, Battle? battle) {
  if (guess.length != 4) return null;
  var n = 0;
  for (final v in s.volleys) {
    if (v['by'] != 'me') continue;
    n++;
    if (!volleyAllows(guess, v)) return 'This contradicts your volley $n';
  }
  if (battle != null) {
    if (scoutPage(battle) case final v? when !volleyAllows(guess, v)) {
      return 'This contradicts the scout\'s page';
    }
    for (final (i, d) in intel(battle).indexed) {
      if (d != null && guess[i] != d) return 'The prisoner said spot ${i + 1} is $d';
    }
  }
  for (final p in s.powers) {
    if (!powerAllows(guess, p)) return 'This contradicts your ${p['kind']} report';
  }
  return null;
}
