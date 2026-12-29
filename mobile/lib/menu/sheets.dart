import 'package:engine/engine.dart' hide Tiles;
import 'package:flutter/widgets.dart';

import '../career/store.dart';
import '../ui/objects.dart';
import '../ui/theme.dart';
import 'hq.dart';

const gap = SizedBox(height: 10);

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.size = 25});
  final String text;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: Type.stencil.copyWith(color: Tone.ink, fontSize: size),
    ),
  );
}

class OrdersForm extends StatelessWidget {
  const OrdersForm(this.o, {super.key, required this.onChanged});
  final Orders o;
  final ValueChanged<Orders> onChanged;

  Orders _with({bool? recon, bool? sniper, bool? smoke, int? crates, int? minutes}) => Orders(
    recon: recon ?? o.recon,
    sniper: sniper ?? o.sniper,
    smoke: smoke ?? o.smoke,
    crates: crates ?? o.crates,
    minutes: minutes ?? o.minutes,
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Lever(
        label: 'Recon planes',
        on: o.recon,
        onChanged: (v) => onChanged(_with(recon: v)),
      ),
      Lever(
        label: 'Snipers',
        on: o.sniper,
        onChanged: (v) => onChanged(_with(sniper: v)),
      ),
      Lever(
        label: 'Smoke',
        on: o.smoke,
        onChanged: (v) => onChanged(_with(smoke: v)),
      ),
      if (o.anySupply)
        Choice(
          label: 'Crates for the draw\'s winner',
          values: const [1, 2, 3, 4, 5],
          value: o.crates,
          onChanged: (v) => onChanged(_with(crates: v)),
        ),
      Choice(
        label: 'Minutes',
        values: const [5, 10, 15],
        value: o.minutes,
        onChanged: (v) => onChanged(_with(minutes: v)),
      ),
    ],
  );
}

String ordersLine(Orders o) {
  final on = [if (o.recon) 'recon', if (o.sniper) 'sniper', if (o.smoke) 'smoke'];
  return '${on.isEmpty ? 'No supplies' : '${on.join(', ')}, ${o.crates} ${o.crates == 1 ? 'crate' : 'crates'}'}, ${o.minutes} min';
}

/// Sound, feel and picture. Shown in the corner and in the pause menu.
class SettingsForm extends StatelessWidget {
  const SettingsForm(this.hq, {super.key});
  final Hq hq;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: hq,
    builder: (context, _) {
      final s = hq.store;
      Widget level(String label, double v, void Function(Store, double) set) => Choice<double>(
        label: label,
        values: const [0, 0.35, 0.65, 1],
        value: const [0, 0.35, 0.65, 1].reduce((a, b) => (a - v).abs() <= (b - v).abs() ? a : b).toDouble(),
        name: (x) => switch (x) {
          0 => 'Off',
          0.35 => 'Low',
          0.65 => 'Mid',
          _ => 'Full',
        },
        onChanged: (x) => hq.settings((st) => set(st, x)),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          level('Effects', s.effects, (st, v) => st.effects = v),
          level('Music', s.music, (st, v) => st.music = v),
          level('Trench sounds', s.ambience, (st, v) => st.ambience = v),
          Lever(label: 'Vibration', on: s.haptics, onChanged: (v) => hq.settings((st) => st.haptics = v)),
          Lever(
            label: 'Less movement',
            note: 'Cuts the camera flights and shakes',
            on: hq.reduced,
            onChanged: (v) => hq.settings((st) => st.reduced = v),
          ),
          Choice(
            label: 'Picture',
            values: Quality.values,
            value: s.quality,
            name: (q) => const {Quality.auto: 'Auto', Quality.low: 'Light', Quality.high: 'Full'}[q]!,
            onChanged: (v) => hq.settings((st) => st.quality = v),
          ),
        ],
      );
    },
  );
}

class Manual extends StatelessWidget {
  const Manual({super.key});

  @override
  Widget build(BuildContext context) {
    Widget p(String head, String text, [Color color = Tone.ink]) => Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Text.rich(
        TextSpan(
          style: Type.typed,
          children: [
            TextSpan(
              text: '$head ',
              style: Type.typedBold.copyWith(color: color),
            ),
            TextSpan(text: text),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        p('Deploy.', 'Each side hides a code of four different digits.'),
        p('Fire.', 'Take turns firing a guess at the enemy\'s code.'),
        p('Dead', 'is a right digit in the right place.', Tone.deadInk),
        p(
          'Injured',
          'is a right digit in the wrong place. You learn how many, never which.',
          Tone.injuredInk,
        ),
        p(
          'Crack it.',
          'Four dead cracks the code. If the side that fired first cracks it, the other gets one last stand to draw level.',
        ),
        p(
          'The clock.',
          'When time runs out the round is finished, then the side closest to cracking wins: most dead, then most injured, then fewest shots.',
        ),
        const Heading('One volley', size: 20),
        const SizedBox(height: 6),
        Wrap(
          spacing: 18,
          runSpacing: 8,
          children: [
            for (final (t, d, m) in const [
              ('Their code', '4071', null),
              ('Your guess', '1024', ['in', 'dead', 'out', 'in']),
            ])
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('$t ', style: Type.typed),
                    Tiles(d, size: 26, marks: m),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text('1 dead (the 0) and 2 injured (the 1 and the 4).', style: Type.typed),
        gap,
        const Heading('Supplies', size: 20),
        const SizedBox(height: 6),
        p('The draw.', 'Rock, paper, scissors. The winner takes the crates, the loser fires first.'),
        p('Recon', 'tells you whether a digit is in their code: green flare for yes, red for no.'),
        p('Sniper', 'tests one digit in one spot.'),
        p('Smoke', 'hides your squad: their next volley only counts hits.'),
        const Heading('On a keyboard', size: 20),
        const SizedBox(height: 6),
        const Text(
          '0 to 9 load the drums, Backspace unloads, Enter fires. P is the pencil, S supplies, T shouts, Esc pauses. Tab moves between everything else.',
          style: Type.typed,
        ),
      ],
    );
  }
}

/// Three small medals: won, within par, and the battle's own honour.
class Stars extends StatelessWidget {
  const Stars(this.mask, {super.key, this.size = 18, this.off = const Color(0x33000000)});
  final int mask;
  final double size;
  final Color off;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '${(mask & 1) + (mask >> 1 & 1) + (mask >> 2 & 1)} of 3 medals',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Icon2(Glyph.star, size: size, color: mask >> i & 1 == 1 ? Tone.injured : off),
      ],
    ),
  );
}

class Meter extends StatelessWidget {
  const Meter(this.part, {super.key});
  final double part;
  @override
  Widget build(BuildContext context) => Container(
    height: 12,
    decoration: BoxDecoration(
      border: Border.all(color: Tone.ink, width: 1.5),
      borderRadius: BorderRadius.circular(3),
    ),
    alignment: Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: part.clamp(0.0, 1.0),
      child: const ColoredBox(color: Tone.brass, child: SizedBox.expand()),
    ),
  );
}
