import 'package:engine/engine.dart' hide Tiles;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

import '../match/console.dart' show DigitKey;
import '../match/controller.dart';
import '../match/notebook.dart' show VolleyRow;
import '../net/api.dart';
import '../platform/updater.dart' show appVersion;
import '../ui/objects.dart';
import '../ui/theme.dart';
import 'account.dart';
import 'hq.dart';
import 'sheets.dart';

/// The menu for wherever the camera stands. The world behind it is the picture; this is what you can press.
class Places extends StatelessWidget {
  const Places(this.hq, {super.key});
  final Hq hq;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.wide, corner = hq.place == Place.corner;
      final body = switch (hq.place) {
        Place.corner => _Corner(hq),
        Place.war => _War(hq),
        Place.map => _Map(hq),
        Place.front => _Front(hq),
        Place.signals => _Signals(hq),
        Place.radio => _Radio(hq),
        Place.board => _Board(hq),
        Place.manual => const _Sheet(title: 'Field manual', child: Manual()),
        Place.tag => _Tag(hq),
        Place.daily => _Daily(hq),
        Place.settings => _Sheet(
          title: 'Settings',
          child: Column(children: [SettingsForm(hq), _About(hq)]),
        ),
      };
      final back = switch (hq.place) {
        Place.front => Place.map,
        _ => Place.corner,
      };
      return PopScope(
        canPop: corner,
        onPopInvokedWithResult: (did, _) => did ? null : hq.go(back),
        child: CallbackShortcuts(
          bindings: {if (!corner) const SingleActivator(LogicalKeyboardKey.escape): () => hq.go(back)},
          child: FocusScope(
            autofocus: true,
            child: Stack(
              children: [
                if (corner)
                  Positioned.fill(
                    child: GestureDetector(
                      excludeFromSemantics: true,
                      onTapUp: (d) => hq.touch(d.localPosition, box.biggest),
                    ),
                  ),
                SafeArea(
                  child: Stack(
                    children: [
                      Align(
                        alignment: wide ? Alignment.centerRight : Alignment.bottomCenter,
                        child: SizedBox(
                          width: wide ? 430 : 560,
                          child: SingleChildScrollView(
                            reverse: !wide && corner,
                            padding: EdgeInsets.fromLTRB(
                              12,
                              wide ? 24 : box.maxHeight * (corner ? 0.3 : 0.2),
                              12,
                              14,
                            ),
                            child: body,
                          ),
                        ),
                      ),
                      if (!corner)
                        Positioned(
                          left: 10,
                          top: 6,
                          child: Stud(Glyph.back, label: 'Back', onTap: () => hq.go(back)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Paper(
    clip: true,
    padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Heading(title), gap, child]),
  );
}

class _Title extends StatelessWidget {
  const _Title();
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Dead and Injured',
    header: true,
    excludeSemantics: true,
    child: FittedBox(
      child: Text.rich(
        TextSpan(
          style: Type.stencil.copyWith(fontSize: 48, shadows: shade),
          children: const [
            TextSpan(
              text: 'DEAD',
              style: TextStyle(color: Tone.dead),
            ),
            TextSpan(text: ' & '),
            TextSpan(
              text: 'INJURED',
              style: TextStyle(color: Tone.injured),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Corner extends StatelessWidget {
  const _Corner(this.hq);
  final Hq hq;

  @override
  Widget build(BuildContext context) {
    final s = hq.store;
    final next = allBattles.where((b) => !s.taken(b.id) && s.open(b)).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hq.world == null) ...[const _Title(), gap],
        if (hq.api.notice.isNotEmpty) ...[
          Paper(torn: true, child: Text(hq.api.notice, style: Type.typed)),
          gap,
        ],
        if (!s.trained && s.totals.played == 0) ...[
          Plank(
            text: 'Boot camp',
            note: 'New here? Two minutes with the sergeant',
            glyph: Glyph.star,
            color: const Color(0xff5f6b35),
            pointed: true,
            autofocus: true,
            onTap: hq.drill,
          ),
          gap,
        ],
        Plank(
          text: 'Campaign',
          note: next == null ? 'Every battle won' : 'Next: ${next.name}',
          glyph: Glyph.map,
          pointed: true,
          trailing: Text(
            '${s.battles.values.where((m) => m & 1 == 1).length}/24',
            style: Type.stencil.copyWith(fontSize: 18, shadows: shade),
          ),
          onTap: () => hq.go(Place.map),
        ),
        gap,
        Row(
          children: [
            Expanded(
              child: Plank(text: 'Skirmish', note: 'The computer', size: 19, onTap: () => hq.go(Place.war)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Plank(text: 'Friends', note: 'Open a room', size: 19, onTap: () => hq.go(Place.signals)),
            ),
          ],
        ),
        gap,
        Row(
          children: [
            Expanded(
              child: Plank(
                text: 'Quick match',
                note: 'Anyone out there',
                size: 19,
                onTap: () => hq.go(Place.radio),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Plank(
                text: 'Daily code',
                note: s.dailyDone ? (s.dailyWon ? 'Cracked today' : 'Back tomorrow') : 'Seven shots',
                size: 19,
                color: s.dailyDone ? Tone.woodDark : const Color(0xff8a4a2b),
                onTap: () => hq.go(Place.daily),
              ),
            ),
          ],
        ),
        gap,
        Wood(
          color: Tone.woodDark,
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Stud(Glyph.tag, label: 'Your dog tag, medals and account', onTap: () => hq.go(Place.tag)),
              Stud(Glyph.trophy, label: 'Leaderboard', onTap: () => hq.go(Place.board)),
              Stud(Glyph.book, label: 'Field manual', onTap: () => hq.go(Place.manual)),
              Stud(Glyph.gear, label: 'Settings', onTap: () => hq.go(Place.settings)),
            ],
          ),
        ),
      ],
    );
  }
}

class _War extends StatefulWidget {
  const _War(this.hq);
  final Hq hq;
  @override
  State<_War> createState() => _WarState();
}

class _WarState extends State<_War> {
  bool _orders = false;
  @override
  Widget build(BuildContext context) {
    final hq = widget.hq;
    if (_orders) {
      return _Sheet(
        title: 'Your orders',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OrdersForm(hq.store.orders, onChanged: (o) => hq.settings((s) => s.orders = o)),
            gap,
            InkButton('Done', solid: true, color: Tone.won, onTap: () => setState(() => _orders = false)),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, l) in Level.values.indexed) ...[
          Plank(
            text: l.title,
            note: l.note,
            glyph: const [Glyph.soldier, Glyph.medal, Glyph.star][i],
            autofocus: i == 0,
            onTap: () => hq.solo(l),
          ),
          gap,
        ],
        Plank(
          text: 'Orders',
          note: ordersLine(hq.store.orders),
          color: Tone.woodDark,
          size: 18,
          glyph: Glyph.crate,
          onTap: () => setState(() => _orders = true),
        ),
        gap,
        Plank(
          text: 'Boot camp',
          note: 'Learn to read a volley',
          color: Tone.woodDark,
          size: 18,
          onTap: hq.drill,
        ),
      ],
    );
  }
}

class _Map extends StatelessWidget {
  const _Map(this.hq);
  final Hq hq;

  @override
  Widget build(BuildContext context) {
    final s = hq.store, f = fronts[hq.front];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (final (i, x) in fronts.indexed)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Press(
                    label: x.name,
                    selected: hq.front == i,
                    onTap: () {
                      hq.front = i;
                      hq.settings((_) {});
                    },
                    child: Wood(
                      nails: false,
                      color: hq.front == i ? Tone.woodLight : Tone.woodDark,
                      padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 3),
                      child: Center(
                        child: FittedBox(
                          child: Text(
                            x.name.replaceFirst('The ', ''),
                            style: Type.stencil.copyWith(
                              fontSize: 17,
                              color: hq.front == i ? Tone.picked : Tone.cream,
                              shadows: shade,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        gap,
        Paper(
          color: const Color(0xffe6d7b0),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(f.name),
              Text(f.line, style: Type.typed.copyWith(fontSize: 15)),
              const SizedBox(height: 6),
              for (final (i, b) in f.battles.indexed)
                Press(
                  label: '${b.name}, ${b.level.title}${s.open(b) ? '' : ', locked'}',
                  enabled: s.open(b),
                  lift: false,
                  onTap: () {
                    hq.battle = b;
                    hq.go(Place.front);
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 52),
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: Color(0x44503a1c))),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 30,
                          child: s.open(b)
                              ? Text('${i + 1}', style: Type.pencil.copyWith(fontSize: 26))
                              : const Icon2(Glyph.lock, size: 19, color: Tone.faint),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                b.name,
                                style: Type.typedBold.copyWith(
                                  color: s.open(b) ? Tone.ink : Tone.faint,
                                  height: 1.15,
                                ),
                              ),
                              Text(
                                b.level.title,
                                style: Type.typed.copyWith(fontSize: 13.5, color: Tone.faint),
                              ),
                            ],
                          ),
                        ),
                        Stars(s.battles[b.id] ?? 0, size: 20),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (hq.front > 0 && !s.open(f.battles.first))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Win four battles of ${fronts[hq.front - 1].name} to open this front.',
              textAlign: TextAlign.center,
              style: Type.small.copyWith(shadows: shade),
            ),
          ),
      ],
    );
  }
}

class _Front extends StatelessWidget {
  const _Front(this.hq);
  final Hq hq;
  @override
  Widget build(BuildContext context) {
    final b = hq.battle!, t = b.twist, mask = hq.store.battles[b.id] ?? 0;
    final notes = [
      ordersLine(b.orders),
      if (t.youFirst != null) t.youFirst! ? 'You fire first' : 'They fire first',
      if (b.orders.anySupply)
        'You have ${t.crates ?? b.orders.crates} crates, they have ${t.theirCrates ?? b.orders.crates}',
      if (t.haze == 1) 'Smoke on every volley',
      if (t.haze > 1) 'Smoke every ${t.haze == 2 ? 'second' : 'third'} volley',
      for (final i in t.known) 'Spot ${i + 1} of their code is ${b.theirCode[i]}',
      if (t.scout != null) 'The scout fired ${t.scout} for you',
    ];
    Widget medal(int i, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon2(Glyph.star, size: 18, color: mask >> i & 1 == 1 ? Tone.injured : const Color(0x33000000)),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: Type.typed.copyWith(fontSize: 15))),
        ],
      ),
    );
    return _Sheet(
      title: b.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Against the ${b.level.title}', style: Type.typedBold),
          Text(b.brief, style: Type.typed),
          gap,
          for (final n in notes) Text('· $n', style: Type.typed.copyWith(fontSize: 14.5, color: Tone.faint)),
          gap,
          medal(0, 'Win the battle'),
          medal(1, 'Win in ${b.par} shots or fewer'),
          medal(2, b.honour.text),
          gap,
          InkButton('To battle', solid: true, color: Tone.won, autofocus: true, onTap: () => hq.fight(b)),
        ],
      ),
    );
  }
}

class _Signals extends StatefulWidget {
  const _Signals(this.hq);
  final Hq hq;
  @override
  State<_Signals> createState() => _SignalsState();
}

class _SignalsState extends State<_Signals> {
  late final _code = TextEditingController(text: widget.hq.invited ?? '');
  String? _error;
  bool _busy = false;
  Map? _room;

  @override
  void initState() {
    super.initState();
    if (_code.text.isNotEmpty) _look();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    final code = _code.text.trim().toUpperCase();
    if (!roomRe.hasMatch(code)) return setState(() => _error = 'A room code is five letters and digits.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = (await widget.hq.api.call('/api/rooms/$code'))['room'] as Map?;
      if (!mounted) return;
      widget.hq.sound.play(r == null ? 'error' : 'ring');
      _room = r;
      if (r == null) _error = 'Nobody answers at $code.';
    } on ApiError catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  void _join() {
    widget.hq.invited = null;
    widget.hq.room(_code.text.trim().toUpperCase(), MatchKind.room);
  }

  Future<void> _open() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await widget.hq.api.call('/api/rooms', {'orders': widget.hq.store.orders.toJson()});
      final code = r['code'] as String;
      widget.hq
        ..hosting = code
        ..room(code, MatchKind.room);
    } on ApiError catch (e) {
      _error = e.message;
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hq = widget.hq;
    if (hq.api.player == null) {
      return Paper(
        clip: true,
        padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
        child: AccountForm(
          hq,
          why: hq.invited == null
              ? 'Your friend needs a name to look for. Pick a callsign first.'
              : 'You are invited to room ${hq.invited}. Pick a callsign and go in.',
          onIn: () => setState(() {}),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Sheet(
          title: 'Dial a room',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) Text(_error!, style: Type.typedBold.copyWith(color: Tone.deadInk)),
              Field2(label: 'Room code', controller: _code, max: 5, caps: true, onDone: _look),
              gap,
              if (_room case final r?) ...[
                Text(
                  r['open'] == true
                      ? '${r['host']} is waiting. Orders: ${ordersLine(Orders.clean(r['orders']))}.'
                      : 'That room is full. If you were playing there, go back in.',
                  style: Type.typed,
                ),
                gap,
                InkButton(
                  r['open'] == true ? 'Join them' : 'Go back in',
                  solid: true,
                  color: Tone.won,
                  onTap: _join,
                ),
              ] else
                InkButton('Dial', enabled: !_busy, onTap: _look),
            ],
          ),
        ),
        gap,
        _Sheet(
          title: 'Open a room',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OrdersForm(hq.store.orders, onChanged: (o) => hq.settings((s) => s.orders = o)),
              gap,
              InkButton('Open it and invite', solid: true, color: Tone.won, enabled: !_busy, onTap: _open),
            ],
          ),
        ),
      ],
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio(this.hq);
  final Hq hq;
  @override
  Widget build(BuildContext context) {
    if (hq.api.player == null) {
      return Paper(
        clip: true,
        padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
        child: AccountForm(hq, why: 'Pick a callsign before you go on the air.', onIn: hq.seek),
      );
    }
    return _Sheet(
      title: hq.search == null ? 'Quick match' : 'Searching',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            hq.search == null
                ? 'Find anyone who is searching now. The draw decides whose orders stand.'
                : 'Stay on the air. The match starts by itself.',
            style: Type.typed,
          ),
          if (hq.radio.isNotEmpty) Text(hq.radio, style: Type.typedBold),
          gap,
          if (hq.search == null) ...[
            OrdersForm(hq.store.orders, onChanged: (o) => hq.settings((s) => s.orders = o)),
            gap,
            InkButton('Search the airwaves', solid: true, color: Tone.won, onTap: hq.seek),
          ] else ...[
            InkButton('Stop searching', color: Tone.deadInk, onTap: () => hq.go(Place.corner)),
            const SizedBox(height: 8),
            InkButton('Fight the computer instead', onTap: () => hq.go(Place.war)),
          ],
        ],
      ),
    );
  }
}

class _Board extends StatefulWidget {
  const _Board(this.hq);
  final Hq hq;
  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  late Future<List> _rows = _load();
  Future<List> _load() async => (await widget.hq.api.call('/api/leaderboard'))['players'] as List;
  @override
  Widget build(BuildContext context) => _Sheet(
    title: 'The board',
    child: FutureBuilder(
      future: _rows,
      builder: (context, snap) {
        if (snap.hasError) {
          return Column(
            children: [
              Text('${snap.error}', style: Type.typed),
              gap,
              InkButton('Try again', onTap: () => setState(() => _rows = _load())),
            ],
          );
        }
        if (!snap.hasData) return const Text('Waiting for the runner.', style: Type.typed);
        final rows = snap.data!.cast<Map>();
        if (rows.isEmpty) {
          return const Text('Nobody has won a match yet. It could be you.', style: Type.typed);
        }
        final me = widget.hq.api.player?.name;
        return Column(
          children: [
            for (final (i, r) in rows.indexed)
              Container(
                constraints: const BoxConstraints(minHeight: 40),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                color: r['name'] == me ? const Color(0x55ffc15a) : null,
                child: Row(
                  children: [
                    SizedBox(
                      width: 34,
                      child: Text('${i + 1}', style: Type.pencil.copyWith(color: Tone.faint)),
                    ),
                    Expanded(child: Text(r['name'] as String, style: Type.typedBold)),
                    Text(
                      '${r['wins']} won${r['best'] == null ? '' : ', best ${r['best']}'}',
                      style: Type.typed.copyWith(fontSize: 14),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.hq);
  final Hq hq;
  @override
  Widget build(BuildContext context) {
    final s = hq.store, r = s.rank, top = r == ranks.length - 1;
    final from = rankAt(r), to = top ? from + 1 : rankAt(r + 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Sheet(
          title: ranks[r],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Meter((s.xp - from) / (to - from)),
              const SizedBox(height: 4),
              Text(
                top
                    ? '${s.xp} points. No rank is higher.'
                    : '${s.xp} points, ${to - s.xp} to ${ranks[r + 1]}',
                style: Type.typed.copyWith(fontSize: 14),
              ),
              gap,
              Text(
                '${s.totals.won} won of ${s.totals.played}. ${s.totals.cracked} codes cracked. Best run ${s.totals.bestStreak}.',
                style: Type.typed.copyWith(fontSize: 15),
              ),
            ],
          ),
        ),
        gap,
        _Sheet(
          title: 'Medals ${s.medalIds.length} of ${medals.length}',
          child: Column(
            children: [
              for (final m in medals)
                Semantics(
                  label: '${m.name}, ${m.how}, ${s.medalIds.contains(m.id) ? 'earned' : 'not earned'}',
                  excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon2(
                          Glyph.medal,
                          size: 28,
                          color: s.medalIds.contains(m.id) ? Tone.brass : const Color(0x33000000),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.name, style: Type.typedBold.copyWith(height: 1.1)),
                              Text(m.how, style: Type.typed.copyWith(fontSize: 13.5, color: Tone.faint)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        gap,
        _Sheet(
          title: 'Kit',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Uniform', style: Type.typedBold),
              _kit(uniforms, s.uniform, (k) {
                hq.settings((st) => st.uniform = k.id);
                hq.world?.uniform = k.color;
              }),
              Text('Stamp ink', style: Type.typedBold),
              _kit(inks, s.ink, (k) => hq.settings((st) => st.ink = k.id)),
            ],
          ),
        ),
        gap,
        if (s.replays.isNotEmpty) ...[
          _Sheet(
            title: 'Replays',
            child: Column(
              children: [
                for (final r in s.replays)
                  Press(
                    label: 'Replay against ${r.title}',
                    lift: false,
                    onTap: () {
                      if (s.replay(r.at) case final j?) hq.watch(j);
                    },
                    child: SizedBox(
                      height: 48,
                      child: Row(
                        children: [
                          const Icon2(Glyph.film, size: 22, color: Tone.ink),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(r.title, style: Type.typedBold, overflow: TextOverflow.ellipsis),
                          ),
                          Text(
                            const {'me': 'won', 'opp': 'lost', 'draw': 'drew'}[r.verdict] ?? '',
                            style: Type.typed.copyWith(color: r.verdict == 'me' ? Tone.won : Tone.faint),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          gap,
        ],
        Paper(clip: true, padding: const EdgeInsets.fromLTRB(18, 24, 18, 18), child: AccountForm(hq)),
      ],
    );
  }

  Widget _kit(List<Kit> kit, String worn, void Function(Kit) wear) => Wrap(
    children: [
      for (final k in kit)
        Builder(
          builder: (context) {
            final open = k.open(hq.store.xp, hq.store.medalIds.length);
            return Press(
              label: '${k.name}${open ? '' : ', locked until ${k.need}'}',
              selected: worn == k.id,
              enabled: open,
              onTap: () => wear(k),
              child: SizedBox(
                width: 88,
                height: 88,
                child: Column(
                  children: [
                    const SizedBox(height: 5),
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Color(0xff000000 | k.color).withValues(alpha: open ? 1 : 0.35),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: worn == k.id ? Tone.deadInk : Tone.ink,
                          width: worn == k.id ? 4 : 1,
                        ),
                      ),
                      child: open ? null : const Center(child: Icon2(Glyph.lock, size: 18, color: Tone.ink)),
                    ),
                    const SizedBox(height: 3),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: 84,
                          child: Text(
                            open ? k.name : k.need,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Type.typed.copyWith(fontSize: 12, height: 1.1),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
    ],
  );
}

class _Daily extends StatefulWidget {
  const _Daily(this.hq);
  final Hq hq;
  @override
  State<_Daily> createState() => _DailyState();
}

class _DailyState extends State<_Daily> {
  String _input = '';
  String? _note;

  void _press(String d) {
    if (_input.length >= 4 || _input.contains(d) || widget.hq.store.dailyDone) return;
    widget.hq.sound.play('key$d');
    setState(() => _input += d);
  }

  void _fire() {
    if (_input.length < 4) return;
    final hq = widget.hq;
    hq.sound.play('boom', gain: 0.6);
    final d = hq.store.fireDaily(_input);
    if (d != null) {
      hq.sound.play(hq.store.dailyWon ? 'fanfare' : 'taps');
      _note =
          '${d.xp} points${d.medals.isEmpty ? '' : ', and a medal: ${d.medals.map((m) => m.name).join(', ')}'}.';
    }
    setState(() => _input = '');
  }

  void _share() {
    final s = widget.hq.store, code = dailyCode(s.dailyGuesses.isEmpty ? '' : _today);
    final lines = [
      for (final g in s.dailyGuesses)
        () {
          final r = score(g, code);
          return '💀' * r.dead + '🩹' * r.injured + '▫️' * (4 - r.dead - r.injured);
        }(),
    ];
    SharePlus.instance.share(
      ShareParams(
        text:
            'Dead & Injured, daily code $_today: ${s.dailyWon ? '${lines.length}/$dailyShots' : 'X/$dailyShots'}\n${lines.join('\n')}',
      ),
    );
  }

  String get _today => DateTime.now().toUtc().toIso8601String().substring(0, 10);

  @override
  Widget build(BuildContext context) {
    final s = widget.hq.store, done = s.dailyDone, code = dailyCode(_today);
    return Focus(
      autofocus: true,
      onKeyEvent: (_, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        if (e.character != null && RegExp(r'^\d$').hasMatch(e.character!)) {
          _press(e.character!);
        } else if (e.logicalKey == LogicalKeyboardKey.backspace && _input.isNotEmpty) {
          setState(() => _input = _input.substring(0, _input.length - 1));
        } else if (e.logicalKey == LogicalKeyboardKey.enter && _input.length == 4) {
          _fire();
        } else {
          return KeyEventResult.ignored;
        }
        return KeyEventResult.handled;
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Sheet(
            title: 'Daily code',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  done
                      ? (s.dailyWon
                            ? 'Cracked in ${s.dailyGuesses.length}. A new code comes tomorrow.'
                            : 'Out of shots. The code was:')
                      : 'One code for everyone today. ${dailyShots - s.dailyGuesses.length} shots left.',
                  style: Type.typed,
                ),
                if (done && !s.dailyWon)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Center(child: Tiles(code, size: 36, theirs: true)),
                  ),
                for (final (i, g) in s.dailyGuesses.indexed)
                  VolleyRow(
                    {'guess': g, 'dead': score(g, code).dead, 'injured': score(g, code).injured},
                    i + 1,
                    mine: true,
                  ),
                if (_note != null) Text(_note!, style: Type.typedBold.copyWith(color: Tone.won)),
                if (s.totals.dailyStreak > 1)
                  Text('${s.totals.dailyStreak} days running.', style: Type.typedBold),
                if (done) ...[gap, InkButton('Share the result', onTap: _share)],
                if (!done) ...[
                  gap,
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < 4; i++)
                        Padding(
                          padding: const EdgeInsets.all(3),
                          child: Tile(i < _input.length ? _input[i] : ' ', size: 46),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (!done) ...[
            gap,
            Wood(
              color: Tone.woodDark,
              child: Column(
                children: [
                  for (final row in const ['12345', '67890'])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: SizedBox(
                        height: 52,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final d in row.split(''))
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 3),
                                  child: DigitKey(
                                    d,
                                    used: _input.contains(d),
                                    onTap: () => _press(d),
                                    onMark: () {},
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: Plank(
                          text: 'Clear',
                          size: 18,
                          enabled: _input.isNotEmpty,
                          onTap: () => setState(() => _input = ''),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: Plank(
                          text: 'Fire',
                          size: 20,
                          color: const Color(0xffa52b18),
                          enabled: _input.length == 4,
                          onTap: _fire,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _About extends StatelessWidget {
  const _About(this.hq);
  final Hq hq;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: ListenableBuilder(
      listenable: hq.updater,
      builder: (context, _) => Text(
        [
          'Version $appVersion',
          if (hq.updater.patch != null) 'patch ${hq.updater.patch}',
          if (hq.updater.ready) 'a new patch starts with the next launch',
        ].join(', '),
        style: Type.typed.copyWith(fontSize: 13.5, color: Tone.faint),
      ),
    ),
  );
}
