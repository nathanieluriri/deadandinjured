import 'package:engine/engine.dart' hide Tiles;
import 'package:flutter/widgets.dart';

import '../ui/objects.dart';
import '../ui/theme.dart';
import 'controller.dart';
import 'notebook.dart';

/// Everything under the player's thumbs: the drums, the trigger, the keys and the tools.
class Console extends StatelessWidget {
  const Console(
    this.m, {
    super.key,
    required this.pencil,
    required this.supplies,
    required this.onPencil,
    required this.onSupplies,
    required this.onTaunt,
  });
  final MatchController m;
  final bool pencil, supplies;
  final VoidCallback onPencil, onSupplies, onTaunt;

  @override
  Widget build(BuildContext context) {
    final s = m.state!;
    return Wood(
      planks: 3,
      color: Tone.woodDark,
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: s.phase == 'supply'
            ? [_Draw(m)]
            : [
                _strip(s),
                const SizedBox(height: 8),
                for (final row in const ['12345', '67890']) ...[_keys(row), const SizedBox(height: 6)],
                _tools(s),
              ],
      ),
    );
  }

  Widget _strip(MatchState s) {
    final live = m.canType;
    return SizedBox(
      height: 58,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 5,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: brass(radius: 9, sunk: true),
              child: Row(
                children: [
                  for (var i = 0; i < 4; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: _drum(i, live),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Trigger(
              s.phase == 'deploy' ? 'HIDE' : 'FIRE',
              lit: m.canFire,
              armed: m.input.length == 4,
              onTap: m.fire,
            ),
          ),
        ],
      ),
    );
  }

  Widget _drum(int i, bool live) {
    final d = i < m.input.length ? m.input[i] : '';
    final face = AnimatedSwitcher(
      duration: Duration(milliseconds: m.reduced ? 0 : 160),
      transitionBuilder: (child, a) => ClipRect(
        child: SlideTransition(
          position: a.drive(Tween(begin: const Offset(0, -1), end: Offset.zero)),
          child: child,
        ),
      ),
      child: Text(
        d.isEmpty ? '·' : d,
        key: ValueKey('$i$d'),
        textScaler: TextScaler.noScaling,
        style: Type.number.copyWith(fontSize: 32, height: 1.1, color: d.isEmpty ? Tone.faint : Tone.ink),
      ),
    );
    final box = Container(
      constraints: const BoxConstraints.expand(),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xffa79d86), Color(0xfffffaec), Color(0xfff6eed9), Color(0xff94896f)],
          stops: [0, 0.3, 0.68, 1],
        ),
        border: Border.all(
          color: m.cursor == i ? Tone.picked : const Color(0x88201408),
          width: m.cursor == i ? 3 : 1,
        ),
      ),
      child: Center(child: face),
    );
    final button = Press(
      label: 'Drum ${i + 1}, ${d.isEmpty ? 'empty' : d}',
      hint: d.isEmpty ? null : 'Tap to change it',
      selected: m.cursor == i,
      lift: false,
      onTap: live && d.isNotEmpty ? () => m.pickDrum(i) : null,
      child: box,
    );
    if (!live || d.isEmpty) return button;
    return DragTarget<int>(
      onAcceptWithDetails: (e) => m.swapDrums(e.data, i),
      builder: (_, _, _) => Draggable<int>(
        data: i,
        axis: Axis.horizontal,
        feedback: Tile(d, size: 52, lit: true),
        childWhenDragging: Opacity(opacity: 0.35, child: box),
        child: button,
      ),
    );
  }

  Widget _keys(String row) => SizedBox(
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
                mark: m.marks[d],
                used: m.input.contains(d) && m.cursor == null,
                enabled: pencil || (m.canType && m.allows(d)),
                pencil: pencil,
                onTap: () => pencil ? m.mark(d) : m.press(d),
                onMark: () => m.mark(d),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _tools(MatchState s) {
    final deploy = s.phase == 'deploy';
    final anySupply = (s.orders ?? Orders.standard).anySupply;
    Widget tool(String label, Glyph g, VoidCallback? tap, {bool on = false, Widget? extra, int flex = 2}) =>
        Expanded(
          flex: flex,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Press(
              label: label,
              selected: on,
              enabled: tap != null,
              onTap: tap,
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: on
                        ? const [Tone.picked, Tone.brass]
                        : tap == null
                        ? const [Color(0xff5b4f3f), Color(0xff43392c)]
                        : const [Color(0xff8a653f), Color(0xff5e4025)],
                  ),
                  border: Border.all(color: const Color(0x99170d05)),
                ),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon2(
                          g,
                          size: 21,
                          color: on ? Tone.ink : (tap == null ? const Color(0xffa89c88) : Tone.cream),
                        ),
                        if (extra != null) ...[const SizedBox(width: 6), extra],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
    return Row(
      children: [
        tool('Delete a digit', Glyph.erase, m.canType && m.input.isNotEmpty ? m.back : null),
        if (deploy)
          tool(
            'Pick a code for me',
            Glyph.crate,
            m.canType ? m.randomiseCode : null,
            flex: 5,
            extra: Text('Any code', style: Type.stencil.copyWith(fontSize: 16)),
          )
        else ...[
          tool(pencil ? 'Put the pencil down' : 'Mark digits in or out', Glyph.pencil, onPencil, on: pencil),
          if (anySupply)
            tool(
              'Supplies, ${s.crates} crates',
              Glyph.crate,
              onSupplies,
              on: supplies,
              flex: 4,
              extra: Text(
                'Supplies ${s.crates}',
                style: Type.stencil.copyWith(fontSize: 16, color: supplies ? Tone.ink : Tone.cream),
              ),
            ),
        ],
        tool('Shout across the wire', Glyph.bubble, onTaunt),
      ],
    );
  }
}

/// A round Bakelite key with a white digit. A cross or a ring in grease pencil shows its mark.
class DigitKey extends StatelessWidget {
  const DigitKey(
    this.digit, {
    super.key,
    this.mark,
    this.used = false,
    this.enabled = true,
    this.pencil = false,
    required this.onTap,
    required this.onMark,
  });
  final String digit;
  final String? mark;
  final bool used, enabled, pencil;
  final VoidCallback onTap, onMark;

  @override
  Widget build(BuildContext context) {
    final dim = used || !enabled;
    return Press(
      label:
          '$digit${switch (mark) {
            'out' => ', marked out',
            'in' => ', marked in',
            _ => '',
          }}${used ? ', loaded' : ''}',
      hint: 'Hold to mark',
      enabled: enabled,
      lift: false,
      onTap: onTap,
      onLongPress: onMark,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: RadialGradient(
            center: const Alignment(-0.3, -0.6),
            radius: 1.2,
            colors: dim
                ? const [Color(0xff4b4640), Color(0xff2c2824)]
                : const [Color(0xff4a4440), Color(0xff14110f)],
          ),
          border: Border.all(
            color: pencil ? Tone.picked : (mark == 'in' ? Tone.injured : const Color(0xff8f7a4e)),
            width: 2,
          ),
          boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 3, offset: Offset(0, 2))],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Text(
              digit,
              textScaler: TextScaler.noScaling,
              style: Type.number.copyWith(
                fontSize: 25,
                height: 1.05,
                color: mark == 'out'
                    ? const Color(0xff9b9184)
                    : (used ? const Color(0xffb9ad99) : Tone.cream),
              ),
            ),
            if (mark != null) Positioned.fill(child: CustomPaint(painter: _Grease(mark!))),
          ],
        ),
      ),
    );
  }
}

class _Grease extends CustomPainter {
  const _Grease(this.mark);
  final String mark;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final c = size.center(Offset.zero);
    if (mark == 'in') {
      canvas.drawOval(Rect.fromCenter(center: c, width: 34, height: 36), p..color = Tone.injured);
    } else {
      canvas
        ..drawLine(c + const Offset(-14, -12), c + const Offset(14, 13), p..color = const Color(0xeeff7a5c))
        ..drawLine(c + const Offset(14, -13), c + const Offset(-13, 12), p);
    }
  }

  @override
  bool shouldRepaint(_Grease o) => o.mark != mark;
}

/// The iron trigger. Red when it will fire.
class Trigger extends StatelessWidget {
  const Trigger(this.word, {super.key, required this.lit, required this.armed, this.onTap});
  final String word;
  final bool lit, armed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Press(
    label: word == 'FIRE' ? 'Fire' : 'Hide the code',
    enabled: lit,
    lift: false,
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints.expand(),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: lit
              ? const [Color(0xffe2553a), Color(0xffa52b18), Color(0xff6f1709)]
              : const [Color(0xff6b6762), Color(0xff47433f), Color(0xff2b2826)],
        ),
        border: Border.all(color: lit ? const Color(0xffffb59f) : const Color(0xff17120e), width: 2),
        boxShadow: const [BoxShadow(color: Color(0xaa000000), blurRadius: 5, offset: Offset(0, 3))],
      ),
      child: Center(
        child: FittedBox(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              word,
              textScaler: TextScaler.noScaling,
              style: Type.stencil.copyWith(
                fontSize: 26,
                color: lit ? Tone.cream : const Color(0xffb9b2a7),
                shadows: shade,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The supply draw: three hand signs to pick from.
class _Draw extends StatelessWidget {
  const _Draw(this.m);
  final MatchController m;

  @override
  Widget build(BuildContext context) {
    final s = m.state!;
    final picked = s.me['pick'] as String?;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          m.beat >= 0
              ? const ['Rock', 'Paper', 'Scissors', 'Shoot!'][m.beat]
              : picked == null
              ? 'Draw for supplies'
              : 'Hand in. Waiting for ${s.oppName}',
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Type.stencil.copyWith(fontSize: 21, shadows: shade),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final (h, g) in const [
              ('rock', Glyph.rock),
              ('paper', Glyph.paper),
              ('scissors', Glyph.scissors),
            ])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Press(
                    label: h,
                    selected: picked == h,
                    enabled: picked == null && !m.busy,
                    onTap: () => m.pick(h),
                    child: Paper(
                      color: picked == h ? Tone.picked : Tone.paper,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Column(
                        children: [
                          Icon2(g, size: 46, color: Tone.ink),
                          const SizedBox(height: 8),
                          FittedBox(
                            child: Text(
                              '${h[0].toUpperCase()}${h.substring(1)}',
                              style: Type.stencil.copyWith(color: Tone.ink, fontSize: 18),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// The supply requisition, written on the notebook's page.
class SupplySheet extends StatefulWidget {
  const SupplySheet(this.m, {super.key, required this.onDone});
  final MatchController m;
  final VoidCallback onDone;
  @override
  State<SupplySheet> createState() => _SupplySheetState();
}

class _SupplySheetState extends State<SupplySheet> {
  late String kind = switch (widget.m.lesson?.want) {
    WantPower(:final kind) => kind,
    _ => [
      'recon',
      'sniper',
      'smoke',
    ].firstWhere((k) => (widget.m.state?.orders ?? Orders.standard).allows(k), orElse: () => 'recon'),
  };
  String? digit;
  int? pos;

  static const what = {
    'recon': 'A plane looks for one digit anywhere in their code.',
    'sniper': 'A marksman tests one digit in one spot.',
    'smoke': 'Hides dead and injured from their next volley. They only count hits.',
  };

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final orders = m.state?.orders ?? Orders.standard;
    final why = m.why(kind);
    final ready = why == null && (kind == 'smoke' || digit != null) && (kind != 'sniper' || pos != null);
    return Paper(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        children: [
          Row(
            children: [
              for (final k in const ['recon', 'sniper', 'smoke'])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Press(
                      label: k,
                      selected: k == kind,
                      enabled: orders.allows(k),
                      lift: false,
                      onTap: () => setState(() => kind = k),
                      child: Container(
                        height: 48,
                        decoration: BoxDecoration(
                          color: k == kind ? Tone.ink : const Color(0x14000000),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Center(
                          child: FittedBox(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon2(
                                  supplyGlyph(k),
                                  size: 20,
                                  color: k == kind ? Tone.paper : (orders.allows(k) ? Tone.ink : Tone.faint),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${k[0].toUpperCase()}${k.substring(1)}',
                                  style: Type.typedBold.copyWith(
                                    color: k == kind
                                        ? Tone.paper
                                        : (orders.allows(k) ? Tone.ink : Tone.faint),
                                    decoration: orders.allows(k) ? null : TextDecoration.lineThrough,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Text(
                      what[kind]!,
                      textAlign: TextAlign.center,
                      style: Type.typed.copyWith(fontSize: 14.5),
                    ),
                  ),
                  if (kind != 'smoke')
                    for (final row in const ['01234', '56789'])
                      Row(
                        children: [
                          for (final d in row.split(''))
                            Expanded(
                              child: Press(
                                label: 'Digit $d',
                                selected: digit == d,
                                lift: false,
                                onTap: () => setState(() => digit = d),
                                child: SizedBox(
                                  height: 48,
                                  child: Center(
                                    child: Tile(d, size: 38, mark: m.marks[d], lit: digit == d),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                  if (kind == 'sniper')
                    Row(
                      children: [
                        Text('Spot', style: Type.typedBold),
                        for (var i = 0; i < 4; i++)
                          Expanded(
                            child: Press(
                              label: 'Spot ${i + 1}',
                              selected: pos == i,
                              lift: false,
                              onTap: () => setState(() => pos = i),
                              child: SizedBox(
                                height: 50,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon2(Glyph.soldier, size: 26, color: pos == i ? Tone.deadInk : Tone.ink),
                                    Text(
                                      '${i + 1}',
                                      style: Type.typedBold.copyWith(
                                        fontSize: 14,
                                        height: 1.1,
                                        color: pos == i ? Tone.deadInk : Tone.ink,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              InkButton('Back', onTap: widget.onDone),
              const SizedBox(width: 8),
              Expanded(
                child: InkButton(
                  why ?? (ready ? 'Send it, 1 crate' : (digit == null ? 'Pick a digit' : 'Pick a spot')),
                  color: Tone.deadInk,
                  enabled: ready,
                  solid: true,
                  onTap: () {
                    if (m.usePower(
                      kind,
                      digit: kind == 'smoke' ? null : digit,
                      pos: kind == 'sniper' ? pos : null,
                    )) {
                      widget.onDone();
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
