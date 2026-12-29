import 'dart:math' as math;

import 'package:engine/engine.dart' hide Tiles;
import 'package:engine/engine.dart' as drill show Tiles;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Page;

import '../ui/objects.dart';
import '../ui/theme.dart';
import 'console.dart';
import 'controller.dart';
import 'notebook.dart';

/// The match: the field above, the console below on a phone, or a console column beside it on a wide window.
class MatchScreen extends StatefulWidget {
  const MatchScreen(
    this.match, {
    super.key,
    required this.onLeave,
    this.onCover,
    this.menu,
    this.end,
    this.names,
  });
  final MatchController match;
  final VoidCallback onLeave;

  /// How many pixels at the bottom and the right are covered by the console.
  final void Function(double bottom, double right)? onCover;

  /// What to show in the pause menu under the standard rows.
  final Widget Function(VoidCallback close)? menu;
  final Widget Function(MatchController)? end;

  /// Where a side's name should hang over the field, from the 3D world.
  final ({double x, double y})? Function(bool mine, Size size)? names;

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  bool _open = false, _pencil = false, _supplies = false, _taunts = false, _menu = false;
  final _focus = FocusNode(debugLabel: 'match');
  final _page = ValueNotifier(Page.yours);
  (double, double)? _cover;

  MatchController get m => widget.match;

  @override
  void dispose() {
    _focus.dispose();
    _page.dispose();
    super.dispose();
  }

  void _pause(bool on) {
    final waiting = !m.source.local && (m.state == null || m.state!.phase == 'lobby');
    if (on && (waiting || m.told)) return;
    setState(() => _menu = on);
    m.pause(on);
    if (!on) _focus.requestFocus();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      if (e is KeyRepeatEvent) return KeyEventResult.handled;
      if (_supplies || _taunts) {
        setState(() => _supplies = _taunts = false);
      } else {
        _pause(!_menu);
      }
      return KeyEventResult.handled;
    }
    if (_menu || m.told || e is KeyRepeatEvent) return KeyEventResult.ignored;
    final ch = e.character;
    if (ch != null && RegExp(r'^\d$').hasMatch(ch)) {
      _pencil ? m.mark(ch) : m.press(ch);
    } else if (e.logicalKey == LogicalKeyboardKey.backspace) {
      m.back();
    } else if ((e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) &&
        m.input.length == 4) {
      m.fire();
    } else if (ch == 'p' || ch == 'P') {
      setState(() => _pencil = !_pencil);
    } else if (ch == 's' || ch == 'S') {
      setState(() => _supplies = !_supplies);
    } else if (ch == 't' || ch == 'T') {
      setState(() => _taunts = !_taunts);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (_, _) => _pause(!_menu),
    child: Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _key,
      child: ListenableBuilder(
        listenable: m,
        builder: (context, _) =>
            Announcer(m.announcement, child: LayoutBuilder(builder: (context, box) => _lay(context, box))),
      ),
    ),
  );

  Widget _lay(BuildContext context, BoxConstraints box) {
    final s = m.state;
    final pad = MediaQuery.paddingOf(context);
    final wide = box.wide;
    final over = s?.phase == 'over';
    final column = wide ? math.min(420.0, box.maxWidth * 0.42) : box.maxWidth;
    final tall = box.maxHeight;
    // The console is about 256 tall; a short phone gives up notebook before it gives up keys.
    final peek = (tall * 0.21).clamp(118.0, 178.0);
    final fits = tall - pad.vertical - 262 - 150;
    final open = _supplies ? math.min(fits, 330.0) : math.min(fits, tall * 0.44);
    final page = _open || _supplies ? math.max(open, peek) : math.min(peek, math.max(fits, 90.0));
    final showConsole = s != null && !over && m.kind != MatchKind.replay;
    final bottom = wide
        ? 0.0
        : over || s == null
        ? 0.0
        : m.kind == MatchKind.replay
        ? page + pad.bottom
        : s.phase == 'battle'
        ? page + 262 + pad.bottom
        : 262 + pad.bottom;
    final cover = (bottom, wide && !over && s != null ? column : 0.0);
    if (cover != _cover) {
      _cover = cover;
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onCover?.call(cover.$1, cover.$2));
    }
    final right = cover.$2;
    final book = s == null || s.phase == 'supply' || s.phase == 'deploy' && !wide
        ? null
        : _supplies && s.phase == 'battle'
        ? SupplySheet(m, onDone: () => setState(() => _supplies = false))
        : Notebook(m, open: _open, docked: wide, page: _page, onToggle: () => setState(() => _open = !_open));
    final console = !showConsole
        ? null
        : Console(
            m,
            pencil: _pencil,
            supplies: _supplies,
            onPencil: () => setState(() => _pencil = !_pencil),
            onSupplies: () => setState(() => _supplies = !_supplies),
            onTaunt: () => setState(() => _taunts = !_taunts),
          );
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            excludeFromSemantics: true,
            behavior: HitTestBehavior.translucent,
            onTap: () {
              setState(() => _taunts = false);
              if (m.busy) m.hurry();
            },
            onLongPress: s?.phase == 'battle' ? () => setState(() => _taunts = true) : null,
          ),
        ),
        if (m.scope) Positioned(left: 0, top: 0, right: right, bottom: bottom, child: _Scope(m.scopeKick)),
        Positioned(
          left: 8 + pad.left,
          right: 8 + right + (wide ? 0 : pad.right),
          top: pad.top + 4,
          child: _bar(s),
        ),
        if (s != null && !over)
          Positioned(
            left: 16,
            right: 16 + right,
            top: pad.top + 58,
            child: IgnorePointer(child: _middle(s)),
          ),
        if (!wide && !over && s != null)
          Positioned(
            left: 8,
            right: 8,
            bottom: pad.bottom + 6,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Hint(m, onPage: () => setState(() => _page.value = Page.pencil)),
                if (book != null)
                  AnimatedContainer(
                    duration: Duration(milliseconds: m.reduced ? 0 : 200),
                    curve: Curves.easeOutCubic,
                    height: page,
                    child: ClipRect(
                      child: OverflowBox(minHeight: page, maxHeight: page, child: book),
                    ),
                  ),
                if (book != null) const SizedBox(height: 6),
                ?console,
              ],
            ),
          ),
        if (wide && !over && s != null)
          Positioned(
            right: 8 + pad.right,
            top: pad.top + 8,
            bottom: pad.bottom + 8,
            width: column - 12,
            child: Column(
              children: [
                Expanded(child: book ?? const SizedBox()),
                _Hint(m, onPage: () => setState(() => _page.value = Page.pencil)),
                const SizedBox(height: 6),
                ?console,
              ],
            ),
          ),
        if (_taunts && !over)
          Positioned(
            right: 12 + (wide ? column : 0),
            bottom: wide ? 24 : bottom - 40,
            child: _Shouts(m, onDone: () => setState(() => _taunts = false)),
          ),
        if (m.toast != null)
          Positioned(
            left: 24,
            right: 24 + right,
            top: pad.top + 62,
            child: Center(
              child: Paper(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                torn: true,
                child: Text(
                  m.toast!,
                  textAlign: TextAlign.center,
                  style: Type.typedBold.copyWith(fontSize: 15),
                ),
              ),
            ),
          ),
        if (over && m.verdict != null && !m.told)
          Positioned.fill(
            right: right,
            child: Center(child: _Verdict(m)),
          ),
        if (over && m.told && widget.end != null) Positioned.fill(child: widget.end!(m)),
        if (_menu)
          Positioned.fill(
            child: _PauseMenu(m, onClose: () => _pause(false), onLeave: _leave, extra: widget.menu),
          ),
      ],
    );
  }

  void _leave() {
    m.pause(false);
    widget.onLeave();
  }

  Widget _bar(MatchState? s) {
    final left = m.turnLeft, clock = m.clockLeft;
    String time(int v) => '${v ~/ 60}:${(v % 60).toString().padLeft(2, '0')}';
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Stud(Glyph.pause, label: 'Pause and settings', size: 40, onTap: () => _pause(true)),
          const SizedBox(width: 6),
          if (s != null && s.phase != 'over')
            Expanded(
              child: Wood(
                nails: false,
                radius: 6,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                child: Row(
                  children: [
                    Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        color: m.online ? Tone.theirs : Tone.faint,
                        shape: BoxShape.circle,
                        border: Border.all(color: Tone.cream),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Row(
                          children: [
                            Text(s.oppName, style: Type.stencil.copyWith(fontSize: 18, shadows: shade)),
                            const SizedBox(width: 8),
                            Crates(s.opp?['supplies'] as int? ?? 0, size: 14),
                          ],
                        ),
                      ),
                    ),
                    if (clock != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Semantics(
                          label: 'Match clock ${time(clock)}',
                          excludeSemantics: true,
                          child: Text(
                            time(clock),
                            style: Type.number.copyWith(
                              color: clock < 60 ? Tone.injured : Tone.cream,
                              shadows: shade,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            )
          else
            const Spacer(),
          if (left != null)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: _Watch(left, (left * 1000 / s!.turnMs).clamp(0, 1).toDouble()),
            ),
        ],
      ),
    );
  }

  Widget _middle(MatchState s) => Column(
    children: [
      if (m.theirTaunt case final t?) _Bubble(t, mine: false),
      if (m.myTaunt case final t?) _Bubble(t, mine: true),
      if (m.speech case final t?) _Bubble(t, mine: false),
      AnimatedSwitcher(
        duration: Duration(milliseconds: m.reduced ? 0 : 180),
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: a.drive(Tween(begin: 1.35, end: 1)), child: child),
        ),
        child: m.stamp == null ? const SizedBox() : _StampView(m.stamp!, key: ValueKey(m.stamp!.id)),
      ),
      if (m.lineCut) _Bubble('The line is down. Reconnecting.', mine: false),
    ],
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.m, {required this.onPage});
  final MatchController m;
  final VoidCallback onPage;

  @override
  Widget build(BuildContext context) {
    final s = m.state!;
    if (m.lesson case final l? when s.phase == 'battle') {
      final done = switch (l.want) {
        WantMarks(:final digits) => digits.where((d) => m.marks[d] == 'in').length,
        _ => 0,
      };
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Paper(
          padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Lesson ${l.number + 1} of ${lessons.length}: ${l.name}${l.want is WantMarks ? ' ($done marked)' : ''}',
                style: Type.typed.copyWith(fontSize: 13, color: Tone.faint),
              ),
              if (l.said.isNotEmpty) _slip(l.said),
              _slip(l.text),
              if (l.want case WantPower(:final kind))
                Text(
                  'Open Supplies and send ${kind == 'smoke' ? 'smoke' : 'the $kind'}.',
                  style: Type.typedBold.copyWith(fontSize: 14),
                ),
            ],
          ),
        ),
      );
    }
    final clash = m.helps && s.phase == 'battle' ? contradiction(s, m.input, m.battle) : null;
    final told =
        s.volleys.any((v) => v['by'] == 'me') || s.powers.isNotEmpty || m.battle?.twist.scout != null;
    final help = m.helps && s.phase == 'battle' && told ? codesLeft(s, m.battle) : null;
    final aim = s.phase == 'battle' && !s.myTurn && m.theirAim > 0
        ? '${s.oppName} has loaded ${m.theirAim} of 4.'
        : null;
    final text =
        clash ?? aim ?? (m.hint.isNotEmpty ? m.hint : (s.phase == 'battle' && s.myTurn ? 'Your shot.' : ''));
    if (text.isEmpty && help == null) return const SizedBox(height: 4);
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Container(
        constraints: const BoxConstraints(minHeight: 30),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(color: const Color(0xd917120e), borderRadius: BorderRadius.circular(6)),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: Type.small.copyWith(color: clash == null ? Tone.cream : Tone.injured, height: 1.2),
              ),
            ),
            if (help != null)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Text(
                  help == 1 ? '1 code fits' : '$help codes fit',
                  style: Type.small.copyWith(color: Tone.brassLight, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Widget _slip(List<Bit> bits) {
  final style = Type.typed.copyWith(fontSize: 15, height: 1.3);
  InlineSpan span(Bit b) => switch (b) {
    Words(:final text) => TextSpan(text: text),
    drill.Tiles(:final digits, :final marks) => WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Tiles(digits, size: 22, marks: marks),
    ),
    Pill(:final kind, :final text) => TextSpan(
      text: text,
      style: Type.typedBold.copyWith(
        fontSize: 15,
        color: kind == 'd' ? Tone.deadInk : (kind == 'i' ? Tone.injuredInk : Tone.faint),
      ),
    ),
    Line(:final bits) => TextSpan(
      children: [
        const TextSpan(text: '\n'),
        for (final x in bits) span(x),
      ],
    ),
    Flare() => const TextSpan(text: 'flare'),
  };
  return Text.rich(TextSpan(style: style, children: [for (final b in bits) span(b)]));
}

class _StampView extends StatelessWidget {
  const _StampView(this.s, {super.key});
  final Stamp s;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: FittedBox(
      child: s.plain
          ? Column(
              children: [
                Text(s.big, style: Type.stencil.copyWith(fontSize: 40, shadows: shade)),
                if (s.small.isNotEmpty)
                  Text(
                    s.small,
                    style: Type.small.copyWith(fontSize: 17, fontWeight: FontWeight.w700, shadows: shade),
                  ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  s.big,
                  style: Type.stencil.copyWith(fontSize: 44, color: const Color(0xffff7a5c), shadows: shade),
                ),
                if (s.small.isNotEmpty) ...[
                  const SizedBox(width: 14),
                  Text(
                    s.small,
                    style: Type.stencil.copyWith(
                      fontSize: s.small.endsWith('injured') ? 44 : 22,
                      color: s.small.endsWith('injured') ? Tone.injured : Tone.cream,
                      shadows: shade,
                    ),
                  ),
                ],
              ],
            ),
    ),
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.text, {required this.mine});
  final String text;
  final bool mine;
  @override
  Widget build(BuildContext context) => Align(
    alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
    child: Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Tone.paper,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: mine ? Tone.ink : Tone.theirs, width: 2),
      ),
      child: Text(text, style: Type.pencil.copyWith(fontSize: 21, height: 1)),
    ),
  );
}

class _Shouts extends StatelessWidget {
  const _Shouts(this.m, {required this.onDone});
  final MatchController m;
  final VoidCallback onDone;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 220,
    child: Paper(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, t) in MatchController.taunts.indexed)
            Press(
              label: t,
              onTap: () {
                m.taunt(i);
                onDone();
              },
              child: SizedBox(
                height: 48,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('  $t', style: Type.pencil),
                ),
              ),
            ),
          if (!m.source.local)
            Press(
              label: m.muted ? 'Hear their shouts' : 'Mute their shouts',
              onTap: () {
                m.muted = !m.muted;
                onDone();
              },
              child: SizedBox(
                height: 48,
                child: Center(
                  child: Text(m.muted ? 'Hear their shouts' : 'Mute their shouts', style: Type.typedBold),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// The brass turn watch.
class _Watch extends StatelessWidget {
  const _Watch(this.seconds, this.part);
  final int seconds;
  final double part;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$seconds seconds left',
    excludeSemantics: true,
    child: CustomPaint(
      size: const Size.square(46),
      painter: _WatchPainter(part, seconds <= 10),
      child: SizedBox.square(
        dimension: 46,
        child: Center(
          child: Text(
            '$seconds',
            textScaler: TextScaler.noScaling,
            style: Type.number.copyWith(color: seconds <= 10 ? Tone.deadInk : Tone.ink, fontSize: 17),
          ),
        ),
      ),
    ),
  );
}

class _WatchPainter extends CustomPainter {
  const _WatchPainter(this.part, this.hot);
  final double part;
  final bool hot;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2;
    canvas
      ..drawCircle(c + const Offset(0, 2), r, Paint()..color = const Color(0x77000000))
      ..drawCircle(
        c,
        r,
        Paint()
          ..shader = const LinearGradient(
            colors: [Tone.brassLight, Tone.brass, Tone.brassDark],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(Offset.zero & size),
      )
      ..drawCircle(c, r - 4, Paint()..color = Tone.paper)
      ..drawArc(
        Rect.fromCircle(center: c, radius: r - 6),
        -math.pi / 2,
        part * 2 * math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = hot ? Tone.dead : const Color(0xff8a9a55),
      );
  }

  @override
  bool shouldRepaint(_WatchPainter o) => o.part != part || o.hot != hot;
}

class _Scope extends StatelessWidget {
  const _Scope(this.kick);
  final bool kick;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: TweenAnimationBuilder(
      key: ValueKey(kick),
      tween: Tween(begin: kick ? -26.0 : 0.0, end: 0.0),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (_, y, _) => CustomPaint(size: Size.infinite, painter: _ScopePainter(y)),
    ),
  );
}

class _ScopePainter extends CustomPainter {
  const _ScopePainter(this.y);
  final double y;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset(0, y)), r = math.min(size.width * 0.44, size.height * 0.36);
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addOval(Rect.fromCircle(center: c, radius: r)),
      Paint()..color = const Color(0xff080605),
    );
    final p = Paint()
      ..color = const Color(0xcc0c0a08)
      ..strokeWidth = 2;
    canvas
      ..drawLine(c - Offset(r, 0), c - Offset(r * 0.12, 0), p)
      ..drawLine(c + Offset(r, 0), c + Offset(r * 0.12, 0), p)
      ..drawLine(c - Offset(0, r), c - Offset(0, r * 0.12), p)
      ..drawLine(c + Offset(0, r), c + Offset(0, r * 0.12), p)
      ..drawCircle(c, 2, Paint()..color = Tone.dead)
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addOval(Rect.fromCircle(center: c, radius: r + 4))
          ..addOval(Rect.fromCircle(center: c, radius: r - 3)),
        Paint()..color = const Color(0xff2a2521),
      );
  }

  @override
  bool shouldRepaint(_ScopePainter o) => o.y != y;
}

class _Verdict extends StatelessWidget {
  const _Verdict(this.m);
  final MatchController m;
  @override
  Widget build(BuildContext context) {
    final v = m.verdict!;
    final color = switch (v.winner) {
      'me' => Tone.won,
      'opp' => Tone.deadInk,
      _ => Tone.ink,
    };
    return TweenAnimationBuilder(
      tween: Tween(begin: 1.6, end: 1.0),
      duration: Duration(milliseconds: m.reduced ? 0 : 260),
      curve: Curves.easeInCubic,
      builder: (_, k, child) => Transform.scale(scale: k, child: child),
      child: Paper(
        tilt: -0.05,
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(v.text, style: Type.stencil.copyWith(fontSize: 46, color: color)),
            Text(v.line, style: Type.typedBold),
          ],
        ),
      ),
    );
  }
}

class _PauseMenu extends StatefulWidget {
  const _PauseMenu(this.m, {required this.onClose, required this.onLeave, this.extra});
  final MatchController m;
  final VoidCallback onClose, onLeave;
  final Widget Function(VoidCallback close)? extra;
  @override
  State<_PauseMenu> createState() => _PauseMenuState();
}

class _PauseMenuState extends State<_PauseMenu> {
  bool _sure = false;
  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final live = !m.source.local && m.state?.phase != 'over';
    return ColoredBox(
      color: const Color(0xb3120c08),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Paper(
                clip: true,
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      live ? 'The match goes on' : 'Cease fire',
                      textAlign: TextAlign.center,
                      style: Type.stencil.copyWith(color: Tone.ink, fontSize: 28),
                    ),
                    Text(
                      live
                          ? 'A live match cannot be paused. Your clock is still running.'
                          : 'The battle waits for you.',
                      textAlign: TextAlign.center,
                      style: Type.typed.copyWith(fontSize: 14.5),
                    ),
                    const SizedBox(height: 14),
                    ?widget.extra?.call(widget.onClose),
                    const SizedBox(height: 14),
                    InkButton(
                      'Back to the field',
                      solid: true,
                      color: Tone.won,
                      autofocus: true,
                      onTap: widget.onClose,
                    ),
                    const SizedBox(height: 8),
                    if (_sure)
                      Text(
                        live ? 'Leaving gives them the match.' : 'This battle will be lost.',
                        textAlign: TextAlign.center,
                        style: Type.typedBold.copyWith(color: Tone.deadInk),
                      ),
                    InkButton(
                      _sure ? 'Yes, leave' : 'Leave the field',
                      color: Tone.deadInk,
                      onTap: () {
                        if (_sure ||
                            m.state == null ||
                            m.state!.phase == 'over' ||
                            m.kind == MatchKind.replay) {
                          return widget.onLeave();
                        }
                        setState(() => _sure = true);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
