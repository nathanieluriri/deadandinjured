import 'package:engine/engine.dart' hide Tiles;
import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

import '../menu/hq.dart';
import '../menu/sheets.dart';
import '../net/api.dart';
import '../ui/objects.dart';
import '../ui/theme.dart';
import 'controller.dart';
import 'notebook.dart';

/// The after-action report.
class EndScreen extends StatefulWidget {
  const EndScreen(this.hq, this.m, {super.key});
  final Hq hq;
  final MatchController m;
  @override
  State<EndScreen> createState() => _EndScreenState();
}

class _EndScreenState extends State<EndScreen> {
  bool _reporting = false;
  String? _note;

  Hq get hq => widget.hq;
  MatchController get m => widget.m;

  String _reading(MatchState s) {
    final mine = s.volleys.where((v) => v['by'] == 'me' && v['guess'] != null).toList();
    if (!m.helps || mine.isEmpty || m.kind == MatchKind.replay) return '';
    final scout = m.battle == null ? null : scoutPage(m.battle!);
    var left = [
      for (final c in allCodes)
        if (scout == null || volleyAllows(c, scout)) c,
    ];
    var best = 0.0, bestAt = 0, waste = 0;
    for (final (i, v) in mine.indexed) {
      if (!left.contains(v['guess'])) waste++;
      final next = left.where((c) => volleyAllows(c, v)).toList();
      final cut = next.isEmpty ? 0.0 : left.length / next.length;
      if (cut > best) {
        best = cut;
        bestAt = i;
      }
      left = next;
    }
    final shot = mine[bestAt]['guess'] as String;
    return 'Your best shot was $shot: it ruled out ${(100 - 100 / best).round()} in 100 of the codes left.'
        '${waste == 0 ? ' Every shot could have been the code.' : ' $waste of your shots could not have been the code.'}';
  }

  void _share(MatchState s) {
    final n = s.volleys.where((v) => v['by'] == 'me').length;
    final line = switch (s.result!['winner']) {
      'me' => 'I beat ${s.oppName} in $n shots',
      'opp' => '${s.oppName} got my code',
      _ => 'Stalemate with ${s.oppName}',
    };
    SharePlus.instance.share(ShareParams(text: 'Dead & Injured: $line. ${hq.api.base}'));
  }

  @override
  Widget build(BuildContext context) {
    final s = m.state!, v = m.verdict, r = s.result;
    if (v == null || r == null) return const SizedBox();
    final codes = r['codes'] as Map?;
    final d = hq.debrief;
    final next = m.battle == null ? null : battleAfter(m.battle!.id);
    final online = !m.source.local;
    final color = switch (v.winner) {
      'me' => Tone.won,
      'opp' => Color(0xff000000 | hq.store.inkColor),
      _ => Tone.ink,
    };
    return ColoredBox(
      color: const Color(0x66120c08),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Paper(
                clip: true,
                padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      m.battle?.name ?? 'After-action report',
                      textAlign: TextAlign.center,
                      style: Type.typed.copyWith(fontSize: 14),
                    ),
                    FittedBox(
                      child: Text(v.text, style: Type.stencil.copyWith(fontSize: 50, color: color)),
                    ),
                    Text(v.line, textAlign: TextAlign.center, style: Type.typedBold),
                    gap,
                    if (codes != null)
                      Wrap(
                        alignment: WrapAlignment.spaceEvenly,
                        spacing: 14,
                        runSpacing: 8,
                        children: [
                          for (final (label, code, theirs) in [
                            ('Your code', codes['me'], false),
                            ('Theirs', codes['opp'], true),
                          ])
                            if (code != null)
                              Column(
                                children: [
                                  Text(label, style: Type.typed.copyWith(fontSize: 14, color: Tone.faint)),
                                  Tiles(code as String, size: 34, theirs: theirs),
                                ],
                              ),
                        ],
                      ),
                    if (d?.battle case final got?) ...[
                      gap,
                      for (final (i, text) in [
                        'Won the battle',
                        'In ${m.battle!.par} shots or fewer',
                        m.battle!.honour.text,
                      ].indexed)
                        Row(
                          children: [
                            Icon2(
                              Glyph.star,
                              size: 20,
                              color: got[i] ? Tone.injured : const Color(0x33000000),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                text,
                                style: Type.typed.copyWith(
                                  fontSize: 15,
                                  color: got[i] ? Tone.ink : Tone.faint,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                    if (d != null && d.xp > 0 && m.kind != MatchKind.replay) ...[
                      gap,
                      Text('${d.xp} points', textAlign: TextAlign.center, style: Type.typedBold),
                    ],
                    if (d?.promoted case final rank?)
                      Text(
                        'Promoted to $rank',
                        textAlign: TextAlign.center,
                        style: Type.stencil.copyWith(color: Tone.won, fontSize: 21),
                      ),
                    for (final x in d?.medals ?? const <Medal>[])
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon2(Glyph.medal, size: 24, color: Tone.brass),
                          Flexible(
                            child: Text(' ${x.name}: ${x.how}', style: Type.typed.copyWith(fontSize: 14.5)),
                          ),
                        ],
                      ),
                    for (final k in d?.kit ?? const <Kit>[])
                      Text(
                        'New kit: ${k.name}',
                        textAlign: TextAlign.center,
                        style: Type.typed.copyWith(fontSize: 14.5),
                      ),
                    if (_reading(s) case final text when text.isNotEmpty) ...[
                      gap,
                      Text(text, style: Type.typed.copyWith(fontSize: 14.5)),
                    ],
                    gap,
                    for (final x in pagesOf(s, true)) VolleyRow(x.row, x.n, mine: true),
                    if (_note != null) Text(_note!, style: Type.typedBold.copyWith(color: Tone.won)),
                    gap,
                    ..._buttons(s, next, online),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buttons(MatchState s, Battle? next, bool online) {
    Widget row(Widget a, Widget b) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: a),
          const SizedBox(width: 8),
          Expanded(child: b),
        ],
      ),
    );
    final won = s.result!['winner'] == 'me';
    final main = switch (m.kind) {
      MatchKind.drill => InkButton(
        'First battle',
        solid: true,
        color: Tone.won,
        autofocus: true,
        onTap: () => hq.fight(allBattles.first),
      ),
      MatchKind.battle when won && next != null && hq.store.open(next) => InkButton(
        'Next: ${next.name}',
        solid: true,
        color: Tone.won,
        autofocus: true,
        onTap: () {
          hq.battle = next;
          hq.leave(Place.front);
        },
      ),
      MatchKind.battle => InkButton(
        'Try again',
        solid: true,
        color: Tone.won,
        autofocus: true,
        onTap: () => hq.fight(m.battle!),
      ),
      MatchKind.replay => null,
      _ => InkButton(
        s.called ? 'Waiting for ${s.oppName}' : (s.theyCalled ? 'Accept the rematch' : 'Rematch'),
        solid: true,
        color: Tone.won,
        enabled: !s.called,
        autofocus: true,
        onTap: m.rematch,
      ),
    };
    return [
      if (main != null) ...[main, const SizedBox(height: 8)],
      row(
        InkButton('Share', onTap: () => _share(s)),
        InkButton(
          m.kind == MatchKind.battle ? 'The map' : 'Leave',
          onTap: () => hq.leave(switch (m.kind) {
            MatchKind.battle => Place.map,
            MatchKind.replay => Place.tag,
            _ => Place.corner,
          }),
        ),
      ),
      if (online && !_reporting)
        InkButton(
          'Report or block ${s.oppName}',
          color: Tone.deadInk,
          onTap: () => setState(() => _reporting = true),
        ),
      if (_reporting)
        for (final (text, path, reason) in const [
          ('Block them', '/api/block', ''),
          ('Report the callsign', '/api/report', 'Offensive callsign'),
          ('Report cheating', '/api/report', 'Cheating'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: InkButton(text, color: Tone.deadInk, onTap: () => _report(path, reason, s)),
          ),
    ];
  }

  Future<void> _report(String path, String reason, MatchState s) async {
    try {
      await hq.api.call(path, {'name': s.oppName, 'room': s.code, 'reason': reason});
      _note = 'Done. You will not be matched with them again.';
    } on ApiError catch (e) {
      _note = e.message;
    }
    if (mounted) setState(() => _reporting = false);
  }
}
