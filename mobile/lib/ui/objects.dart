import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'theme.dart';

/// Anything that can be pressed: by a finger, a mouse, a key or a screen reader.
class Press extends StatefulWidget {
  const Press({
    super.key,
    required this.child,
    required this.label,
    this.onTap,
    this.onLongPress,
    this.hint,
    this.selected,
    this.enabled = true,
    this.lift = true,
    this.focusNode,
    this.autofocus = false,
  });
  final Widget child;
  final String label;
  final String? hint;
  final VoidCallback? onTap, onLongPress;
  final bool? selected;
  final bool enabled, lift, autofocus;
  final FocusNode? focusNode;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false, _over = false, _focus = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.enabled && widget.onTap != null;
    return Semantics(
      button: true,
      enabled: on,
      label: widget.label,
      hint: widget.hint,
      selected: widget.selected,
      onTap: on ? widget.onTap : null,
      onLongPress: widget.onLongPress,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: on,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        mouseCursor: on ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        onShowHoverHighlight: (v) => setState(() => _over = v),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap?.call())},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: on ? (_) => setState(() => _down = true) : null,
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) => setState(() => _down = false),
          onTap: on ? widget.onTap : null,
          onLongPress: widget.onLongPress,
          onSecondaryTap: widget.onLongPress,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 90),
            transform: Matrix4.translationValues(0, _down ? 2 : (_over && widget.lift ? -1.5 : 0), 0),
            foregroundDecoration: _focus
                ? BoxDecoration(
                    border: Border.all(color: Tone.picked, width: 2.5),
                    borderRadius: BorderRadius.circular(8),
                  )
                : null,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _WoodPainter extends CustomPainter {
  const _WoodPainter(this.color, this.seed, this.planks, this.radius, this.nails);
  final Color color;
  final int seed, planks;
  final double radius;
  final bool nails;

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    canvas
      ..drawRRect(
        box.shift(const Offset(0, 4)),
        Paint()
          ..color = const Color(0x8a000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      )
      ..save()
      ..clipRRect(box);
    final r = math.Random(seed);
    final h = size.height / planks;
    for (var i = 0; i < planks; i++) {
      final row = Rect.fromLTWH(0, i * h, size.width, h);
      final tone = Color.lerp(
        color,
        i.isEven ? Tone.woodLight : Tone.woodDark,
        0.08 + r.nextDouble() * 0.14,
      )!;
      canvas.drawRect(
        row,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(tone, const Color(0xffffe2b0), 0.13)!,
              tone,
              Color.lerp(tone, const Color(0xff000000), 0.28)!,
            ],
            stops: const [0, 0.3, 1],
          ).createShader(row),
      );
      final grain = Paint()..style = PaintingStyle.stroke;
      final lines = (h / 7).clamp(4, 40).round();
      for (var g = 0; g < lines; g++) {
        final y = row.top + r.nextDouble() * h;
        grain
          ..color = Color.fromRGBO(30, 16, 6, 0.08 + r.nextDouble() * 0.16)
          ..strokeWidth = 0.6 + r.nextDouble() * 1.2;
        canvas.drawPath(
          Path()
            ..moveTo(0, y)
            ..cubicTo(
              size.width * 0.3,
              y + r.nextDouble() * 6 - 3,
              size.width * 0.7,
              y + r.nextDouble() * 6 - 3,
              size.width,
              y + r.nextDouble() * 4 - 2,
            ),
          grain,
        );
      }
      if (i > 0) {
        canvas
          ..drawRect(Rect.fromLTWH(0, row.top - 1, size.width, 2), Paint()..color = const Color(0x99120a04))
          ..drawRect(Rect.fromLTWH(0, row.top + 1, size.width, 1), Paint()..color = const Color(0x22ffe2b0));
      }
    }
    canvas.restore();
    canvas.drawRRect(
      box.deflate(0.75),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x55ffe2b0), Color(0x66000000)],
        ).createShader(Offset.zero & size),
    );
    if (nails && size.width > 60) {
      for (final at in [
        const Offset(9, 9),
        Offset(size.width - 9, 9),
        Offset(9, size.height - 9),
        Offset(size.width - 9, size.height - 9),
      ]) {
        canvas
          ..drawCircle(at + const Offset(0, 0.8), 3, Paint()..color = const Color(0x99000000))
          ..drawCircle(
            at,
            2.6,
            Paint()
              ..shader = const RadialGradient(
                center: Alignment(-0.4, -0.5),
                colors: [Color(0xffd8d2c4), Color(0xff5d574c)],
              ).createShader(Rect.fromCircle(center: at, radius: 2.6)),
          );
      }
    }
  }

  @override
  bool shouldRepaint(_WoodPainter o) => o.color != color || o.planks != planks || o.radius != radius;
}

/// A board of nailed planks.
class Wood extends StatelessWidget {
  const Wood({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.planks = 1,
    this.color = Tone.wood,
    this.radius = 8,
    this.nails = true,
  });
  final Widget child;
  final EdgeInsets padding;
  final int planks;
  final Color color;
  final double radius;
  final bool nails;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _WoodPainter(color, planks * 31 + color.toARGB32() % 97, planks, radius, nails),
    child: Padding(padding: padding, child: child),
  );
}

class _PaperPainter extends CustomPainter {
  const _PaperPainter(this.color, this.ruled, this.torn, this.clip);
  final Color color;
  final double? ruled;
  final bool torn, clip;

  Path _edge(Size size) {
    if (!torn) return Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(3)));
    final r = math.Random(size.width.round());
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height - 3);
    for (var x = size.width; x > 0; x -= 7) {
      p.lineTo(x, size.height - r.nextDouble() * 5);
    }
    return p
      ..lineTo(0, size.height - 3)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _edge(size);
    canvas
      ..drawPath(
        path.shift(const Offset(1, 5)),
        Paint()
          ..color = const Color(0x80000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      )
      ..drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(color, const Color(0xffffffff), 0.2)!,
              color,
              color,
              Color.lerp(color, Tone.brassDark, 0.14)!,
            ],
            stops: const [0, 0.12, 0.8, 1],
          ).createShader(Offset.zero & size),
      )
      ..save()
      ..clipPath(path);
    final r = math.Random(5);
    final speck = Paint();
    for (var i = 0; i < (size.width * size.height / 900).clamp(10, 260); i++) {
      speck.color = Color.fromRGBO(96, 74, 40, 0.05 + r.nextDouble() * 0.12);
      canvas.drawCircle(
        Offset(r.nextDouble() * size.width, r.nextDouble() * size.height),
        0.4 + r.nextDouble() * 0.9,
        speck,
      );
    }
    if (ruled case final gap?) {
      final line = Paint()
        ..color = const Color(0x33507090)
        ..strokeWidth = 1;
      for (var y = gap; y < size.height; y += gap) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
      }
    }
    canvas.restore();
    if (clip) {
      final c = Rect.fromCenter(center: Offset(size.width / 2, 1), width: 74, height: 16);
      canvas.drawRRect(
        RRect.fromRectAndRadius(c, const Radius.circular(4)),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Tone.brassLight, Tone.brass, Tone.brassDark],
          ).createShader(c),
      );
    }
  }

  @override
  bool shouldRepaint(_PaperPainter o) => o.color != color || o.ruled != ruled;
}

/// A sheet of paper: typed, ruled or torn off a pad.
class Paper extends StatelessWidget {
  const Paper({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = Tone.paper,
    this.ruled,
    this.torn = false,
    this.clip = false,
    this.tilt = 0,
  });
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final double? ruled;
  final bool torn, clip;
  final double tilt;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: tilt,
    child: CustomPaint(
      painter: _PaperPainter(color, ruled, torn, clip),
      child: Padding(padding: padding, child: child),
    ),
  );
}

BoxDecoration brass({double radius = 8, bool sunk = false}) => BoxDecoration(
  borderRadius: BorderRadius.circular(radius),
  gradient: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: sunk
        ? const [Tone.brassDark, Tone.brass, Tone.brassDark]
        : const [Tone.brassLight, Tone.brass, Tone.brassDark],
  ),
  border: Border.all(color: const Color(0x66301f08)),
  boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 4, offset: Offset(0, 2))],
);

/// A plank with painted words.
class Plank extends StatelessWidget {
  const Plank({
    super.key,
    required this.text,
    this.note,
    this.onTap,
    this.glyph,
    this.size = 22,
    this.color = Tone.wood,
    this.trailing,
    this.pointed = false,
    this.enabled = true,
    this.selected,
    this.autofocus = false,
  });
  final String text;
  final String? note;
  final VoidCallback? onTap;
  final Glyph? glyph;
  final double size;
  final Color color;
  final Widget? trailing;
  final bool pointed, enabled, autofocus;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final body = Wood(
      color: enabled ? color : const Color(0xff6b655c),
      padding: EdgeInsets.fromLTRB(16, 10, pointed ? 30 : 16, 10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: Row(
          children: [
            if (glyph != null) ...[
              Icon2(glyph!, size: size * 1.25, color: Tone.cream),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    text,
                    style: Type.stencil.copyWith(fontSize: size, shadows: shade),
                  ),
                  if (note != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(note!, style: Type.small.copyWith(fontSize: 13.5, shadows: shade)),
                    ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
    return Press(
      label: note == null ? text : '$text. $note',
      onTap: onTap,
      enabled: enabled,
      selected: selected,
      autofocus: autofocus,
      child: pointed ? ClipPath(clipper: const _Arrow(), child: body) : body,
    );
  }
}

class _Arrow extends CustomClipper<Path> {
  const _Arrow();
  @override
  Path getClip(Size s) => Path()
    ..lineTo(s.width - 18, 0)
    ..lineTo(s.width, s.height / 2)
    ..lineTo(s.width - 18, s.height)
    ..lineTo(0, s.height)
    ..close();
  @override
  bool shouldReclip(_Arrow old) => false;
}

/// Words inside a double ruled ink frame, pressed like a rubber stamp.
class InkButton extends StatelessWidget {
  const InkButton(
    this.text, {
    super.key,
    this.onTap,
    this.color = Tone.ink,
    this.enabled = true,
    this.solid = false,
    this.autofocus = false,
  });
  final String text;
  final VoidCallback? onTap;
  final Color color;
  final bool enabled, solid, autofocus;

  @override
  Widget build(BuildContext context) {
    final c = enabled ? color : Tone.faint;
    return Press(
      label: text,
      onTap: onTap,
      enabled: enabled,
      autofocus: autofocus,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 64),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: solid ? c : null,
          border: Border.all(color: c, width: 2),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            text.toUpperCase(),
            textAlign: TextAlign.center,
            style: Type.stencil.copyWith(fontSize: 17, color: solid ? Tone.paper : c),
          ),
        ),
      ),
    );
  }
}

/// A brass stud with a picture on it.
class Stud extends StatelessWidget {
  const Stud(this.glyph, {super.key, required this.label, this.onTap, this.size = 44, this.selected});
  final Glyph glyph;
  final String label;
  final VoidCallback? onTap;
  final double size;
  final bool? selected;

  @override
  Widget build(BuildContext context) => Press(
    label: label,
    onTap: onTap,
    selected: selected,
    child: SizedBox.square(
      dimension: math.max(48, size),
      child: Center(
        child: Container(
          width: size,
          height: size,
          decoration: brass(radius: size),
          child: Center(
            child: Icon2(glyph, size: size * 0.55, color: Tone.woodDark),
          ),
        ),
      ),
    ),
  );
}

/// An ivory drum with a digit, as on the code strip.
class Tile extends StatelessWidget {
  const Tile(this.digit, {super.key, this.size = 30, this.theirs = false, this.mark, this.lit = false});
  final String digit;
  final double size;
  final bool theirs, lit;

  /// `dead`, `in` or `out`.
  final String? mark;

  @override
  Widget build(BuildContext context) => Container(
    width: size * 0.92,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * 0.18),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: theirs
            ? const [Color(0xffee7a58), Color(0xffc8472c)]
            : switch (mark) {
                'dead' => const [Color(0xffff8d72), Tone.dead],
                'in' => const [Color(0xffffd07f), Tone.injured],
                'out' => const [Color(0xffa39c8e), Color(0xff837b6d)],
                _ => const [Color(0xfffffaee), Color(0xffd9cfb8)],
              },
      ),
      border: lit ? Border.all(color: Tone.picked, width: 2.5) : null,
      boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 2, offset: Offset(0, 1.5))],
    ),
    child: Center(
      child: Text(
        digit,
        textScaler: TextScaler.noScaling,
        style: Type.number.copyWith(
          color: theirs ? Tone.paper : Tone.ink,
          fontSize: size * 0.62,
          height: 1,
          decoration: mark == 'out' ? TextDecoration.lineThrough : null,
        ),
      ),
    ),
  );
}

class Tiles extends StatelessWidget {
  const Tiles(this.digits, {super.key, this.size = 30, this.theirs = false, this.marks});
  final String digits;
  final double size;
  final bool theirs;
  final List<String>? marks;

  @override
  Widget build(BuildContext context) => Semantics(
    label: digits.split('').join(' '),
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, d) in digits.split('').indexed)
          Padding(
            padding: EdgeInsets.only(left: i == 0 ? 0 : size * 0.1),
            child: Tile(d, size: size, theirs: theirs, mark: marks?[i]),
          ),
      ],
    ),
  );
}

/// How many dead or injured, told by a word and a picture as well as a colour.
class Count extends StatelessWidget {
  const Count.dead(this.n, {super.key, this.size = 15})
    : word = 'dead',
      glyph = Glyph.skull,
      color = Tone.deadInk;
  const Count.injured(this.n, {super.key, this.size = 15})
    : word = 'injured',
      glyph = Glyph.bandage,
      color = Tone.injuredInk;
  const Count.hits(this.n, {super.key, this.size = 15})
    : word = 'hits',
      glyph = Glyph.smoke,
      color = Tone.faint;
  final int n;
  final String word;
  final Glyph glyph;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = n == 0 ? Tone.faint : color;
    return Semantics(
      label: '$n $word',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon2(glyph, size: size + 1, color: c),
          const SizedBox(width: 3),
          Text(
            '$n ${word == 'injured' ? 'inj' : word}',
            style: Type.typedBold.copyWith(color: c, fontSize: size, height: 1),
          ),
        ],
      ),
    );
  }
}

/// A row of small crates, one for each left.
class Crates extends StatelessWidget {
  const Crates(this.n, {super.key, this.size = 13, this.color = Tone.brassLight});
  final int n;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$n crates',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < n; i++)
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: Icon2(Glyph.crate, size: size, color: color),
          ),
      ],
    ),
  );
}

/// A brass lever switch.
class Lever extends StatelessWidget {
  const Lever({super.key, required this.label, required this.on, required this.onChanged, this.note});
  final String label;
  final String? note;
  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: on,
    child: Press(
      label: label,
      hint: on ? 'On' : 'Off',
      lift: false,
      onTap: () => onChanged(!on),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label, style: Type.typedBold),
                  if (note != null)
                    Text(note!, style: Type.typed.copyWith(fontSize: 13.5, color: Tone.faint)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              on ? 'ON' : 'OFF',
              style: Type.stencil.copyWith(fontSize: 14, color: on ? Tone.won : Tone.faint),
            ),
            const SizedBox(width: 8),
            Container(
              width: 50,
              height: 26,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: on ? const Color(0xff6b7a45) : const Color(0xff54493a),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0x88201408)),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 120),
                alignment: on ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(width: 20, height: 20, decoration: brass(radius: 12)),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// One choice out of a few, on a strip of card.
class Choice<T> extends StatelessWidget {
  const Choice({
    super.key,
    required this.label,
    required this.values,
    required this.value,
    required this.onChanged,
    this.name,
  });
  final String label;
  final List<T> values;
  final T value;
  final ValueChanged<T> onChanged;
  final String Function(T)? name;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Type.typedBold),
        const SizedBox(height: 4),
        Row(
          children: [
            for (final v in values)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Press(
                    label: '$label: ${name?.call(v) ?? v}',
                    selected: v == value,
                    lift: false,
                    onTap: () => onChanged(v),
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: v == value ? Tone.ink : const Color(0x14000000),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: Tone.ink, width: v == value ? 2 : 1),
                      ),
                      child: Center(
                        child: Text(
                          name?.call(v) ?? '$v',
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          style: Type.typedBold.copyWith(
                            color: v == value ? Tone.paper : Tone.ink,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

/// A typed line to write on.
class Field2 extends StatefulWidget {
  const Field2({
    super.key,
    required this.label,
    required this.controller,
    this.secret = false,
    this.onDone,
    this.max = 20,
    this.caps = false,
    this.autofocus = false,
    this.autofill,
  });
  final String label;
  final TextEditingController controller;
  final bool secret, caps, autofocus;
  final VoidCallback? onDone;
  final int max;
  final String? autofill;

  @override
  State<Field2> createState() => _Field2State();
}

class _Field2State extends State<Field2> {
  final _focus = FocusNode();
  final _key = GlobalKey<EditableTextState>();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    textField: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Text(widget.label, style: Type.typed.copyWith(fontSize: 14, color: Tone.faint)),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _focus.requestFocus();
            _key.currentState?.requestKeyboard();
          },
          child: Container(
            height: 48,
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: _focus.hasFocus ? Tone.deadInk : Tone.ink, width: 2)),
            ),
            child: EditableText(
              key: _key,
              controller: widget.controller,
              focusNode: _focus,
              autofocus: widget.autofocus,
              obscureText: widget.secret,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: [?widget.autofill],
              textCapitalization: widget.caps ? TextCapitalization.characters : TextCapitalization.none,
              inputFormatters: [LengthLimitingTextInputFormatter(widget.max)],
              style: Type.typedBold.copyWith(fontSize: 21),
              cursorColor: Tone.deadInk,
              backgroundCursorColor: Tone.faint,
              selectionColor: const Color(0x44b3301c),
              rendererIgnoresPointer: true,
              onSubmitted: (_) => widget.onDone?.call(),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Announces [text] to a screen reader each time it changes.
class Announcer extends StatefulWidget {
  const Announcer(this.text, {super.key, required this.child});
  final String text;
  final Widget child;
  @override
  State<Announcer> createState() => _AnnouncerState();
}

class _AnnouncerState extends State<Announcer> {
  @override
  void didUpdateWidget(Announcer old) {
    super.didUpdateWidget(old);
    if (widget.text.isNotEmpty && widget.text != old.text) {
      SemanticsService.sendAnnouncement(View.of(context), widget.text, TextDirection.ltr);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

enum Glyph {
  plane,
  scope,
  smoke,
  pencil,
  book,
  skull,
  bandage,
  crate,
  soldier,
  phone,
  signpost,
  gear,
  back,
  erase,
  flag,
  star, //
  map,
  envelope,
  radio,
  tag,
  trophy,
  film,
  share,
  rock,
  paper,
  scissors,
  bubble,
  play,
  pause,
  lock,
  medal,
  check,
  sound,
}

/// Small pictures drawn in one colour, so nothing depends on an icon font.
class Icon2 extends StatelessWidget {
  const Icon2(this.glyph, {super.key, this.size = 24, this.color = Tone.cream});
  final Glyph glyph;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _GlyphPainter(glyph, color));
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color);
  final Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final f = Paint()..color = color;
    final s = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final hole = Paint()..blendMode = BlendMode.clear;
    Path poly(List<double> p, [bool close = true]) {
      final path = Path()..moveTo(p[0], p[1]);
      for (var i = 2; i < p.length; i += 2) {
        path.lineTo(p[i], p[i + 1]);
      }
      return close ? (path..close()) : path;
    }

    void rr(double l, double t, double w, double h, double r, Paint p) =>
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), Radius.circular(r)), p);
    void dot(double x, double y, double r, Paint p) => canvas.drawCircle(Offset(x, y), r, p);
    void line(double a, double b, double c, double d, [double w = 2]) =>
        canvas.drawLine(Offset(a, b), Offset(c, d), s..strokeWidth = w);
    void cut(void Function() draw) {
      canvas.saveLayer(const Rect.fromLTWH(-1, -1, 26, 26), Paint());
      draw();
      canvas.restore();
    }

    switch (glyph) {
      case Glyph.plane:
        rr(1, 9, 22, 3.6, 1.8, f);
        rr(10.4, 3, 3.2, 17, 1.6, f);
        rr(7, 17.5, 10, 2.6, 1.3, f);
        rr(7.5, 2, 9, 1.4, 0.7, f);
      case Glyph.scope:
        canvas.drawCircle(const Offset(12, 12), 8, s);
        line(12, 1.5, 12, 8);
        line(12, 16, 12, 22.5);
        line(1.5, 12, 8, 12);
        line(16, 12, 22.5, 12);
        dot(12, 12, 1.4, f);
      case Glyph.smoke:
        dot(8, 13, 4.6, f);
        dot(14, 9.5, 5.4, f);
        dot(17.5, 14, 4, f);
        rr(5, 12.5, 15, 5.4, 2.7, f);
        rr(8, 20, 9, 2, 1, f);
      case Glyph.pencil:
        canvas.drawPath(poly([3, 21, 4.4, 15.6, 16, 4, 20, 8, 8.4, 19.6]), f);
        canvas.drawPath(poly([17, 3, 19, 1.4, 22.6, 5, 21, 7]), f);
      case Glyph.book:
        cut(() {
          rr(3, 4, 8.4, 16, 1.5, f);
          rr(12.6, 4, 8.4, 16, 1.5, f);
          for (final y in [8.0, 11.0, 14.0]) {
            canvas
              ..drawRect(Rect.fromLTWH(5, y, 4.4, 1.2), hole)
              ..drawRect(Rect.fromLTWH(14.6, y, 4.4, 1.2), hole);
          }
        });
      case Glyph.skull:
        cut(() {
          dot(12, 10, 8.5, f);
          rr(7.5, 14, 9, 7.5, 2, f);
          dot(8.6, 10.6, 2.4, hole);
          dot(15.4, 10.6, 2.4, hole);
          canvas.drawPath(poly([12, 13, 10.8, 15.6, 13.2, 15.6]), hole);
          canvas
            ..drawRect(const Rect.fromLTWH(10, 18, 1.1, 4), hole)
            ..drawRect(const Rect.fromLTWH(13, 18, 1.1, 4), hole);
        });
      case Glyph.bandage:
        cut(() {
          canvas
            ..save()
            ..translate(12, 12)
            ..rotate(-0.75);
          rr(-11, -4.6, 22, 9.2, 4.6, f);
          canvas
            ..drawRect(const Rect.fromLTWH(-4.8, -4.6, 1, 9.2), hole)
            ..drawRect(const Rect.fromLTWH(3.8, -4.6, 1, 9.2), hole);
          for (final o in const [
            Offset(-1.6, -1.6),
            Offset(1.6, -1.6),
            Offset(-1.6, 1.6),
            Offset(1.6, 1.6),
          ]) {
            canvas.drawCircle(o, 0.9, hole);
          }
          canvas.restore();
        });
      case Glyph.crate:
        cut(() {
          rr(2.5, 4, 19, 17, 1.5, f);
          s
            ..blendMode = BlendMode.clear
            ..strokeWidth = 1.6;
          canvas
            ..drawRect(const Rect.fromLTWH(5.5, 7, 13, 11), s)
            ..drawLine(const Offset(5.5, 18), const Offset(18.5, 7), s);
        });
      case Glyph.soldier:
        dot(12, 8, 4.4, f);
        canvas
          ..drawArc(const Rect.fromLTWH(5.6, 1.4, 12.8, 12), 3.14, 3.14, true, f)
          ..drawPath(
            Path()
              ..moveTo(4, 22)
              ..cubicTo(4, 15, 8, 13.6, 12, 13.6)
              ..cubicTo(16, 13.6, 20, 15, 20, 22)
              ..close(),
            f,
          );
      case Glyph.phone:
        canvas.drawPath(
          Path()
            ..moveTo(2, 8)
            ..cubicTo(6, 2, 18, 2, 22, 8)
            ..lineTo(20.5, 11.5)
            ..lineTo(16, 10)
            ..lineTo(15.4, 7.4)
            ..cubicTo(13, 6.8, 11, 6.8, 8.6, 7.4)
            ..lineTo(8, 10)
            ..lineTo(3.5, 11.5)
            ..close(),
          f,
        );
        cut(() {
          rr(5, 11.5, 14, 9.5, 2, f);
          dot(12, 16, 2.8, hole);
        });
      case Glyph.signpost:
        rr(11, 2, 2.2, 20.5, 0.8, f);
        canvas
          ..drawPath(poly([4, 4, 17, 4, 21, 7, 17, 10, 4, 10]), f)
          ..drawPath(poly([20, 11.6, 7, 11.6, 3, 14.4, 7, 17.2, 20, 17.2]), f);
      case Glyph.gear:
        cut(() {
          for (var i = 0; i < 8; i++) {
            canvas
              ..save()
              ..translate(12, 12)
              ..rotate(i * math.pi / 4);
            rr(-2, -11, 4, 6, 1, f);
            canvas.restore();
          }
          dot(12, 12, 7.6, f);
          dot(12, 12, 3.2, hole);
        });
      case Glyph.back:
        canvas.drawPath(poly([14.5, 4, 6.5, 12, 14.5, 20], false), s..strokeWidth = 3);
      case Glyph.erase:
        cut(() {
          canvas.drawPath(poly([1.5, 12, 8, 5, 22.5, 5, 22.5, 19, 8, 19]), f);
          s
            ..blendMode = BlendMode.clear
            ..strokeWidth = 2;
          canvas
            ..drawLine(const Offset(12, 9), const Offset(18, 15), s)
            ..drawLine(const Offset(18, 9), const Offset(12, 15), s);
        });
      case Glyph.flag:
        rr(4, 2, 2.2, 20.5, 0.8, f);
        canvas.drawPath(
          Path()
            ..moveTo(7, 3.6)
            ..cubicTo(12, 1.6, 15, 6, 21, 3.8)
            ..lineTo(21, 13)
            ..cubicTo(15, 15.2, 12, 10.6, 7, 12.8)
            ..close(),
          f,
        );
      case Glyph.star || Glyph.medal:
        if (glyph == Glyph.medal) {
          canvas.drawPath(
            poly([7, 1, 17, 1, 14.4, 9, 9.6, 9]),
            f..color = color.withValues(alpha: color.a * 0.65),
          );
          f.color = color;
        }
        final cy = glyph == Glyph.medal ? 15.0 : 12.6, big = glyph == Glyph.medal ? 8.0 : 11.0;
        canvas.drawPath(
          poly([
            for (var i = 0; i < 10; i++) ...[
              12 + math.sin(i * math.pi / 5) * (i.isEven ? big : big * 0.45),
              cy - math.cos(i * math.pi / 5) * (i.isEven ? big : big * 0.45),
            ],
          ]),
          f,
        );
      case Glyph.map:
        cut(() {
          canvas.drawPath(poly([2, 5, 8.6, 3, 15.4, 5.6, 22, 3.4, 22, 19, 15.4, 21, 8.6, 18.4, 2, 20.6]), f);
          s
            ..blendMode = BlendMode.clear
            ..strokeWidth = 1.4;
          canvas
            ..drawLine(const Offset(8.6, 3), const Offset(8.6, 18.4), s)
            ..drawLine(const Offset(15.4, 5.6), const Offset(15.4, 21), s);
        });
      case Glyph.envelope:
        cut(() {
          rr(2, 5, 20, 14.5, 1.5, f);
          s
            ..blendMode = BlendMode.clear
            ..strokeWidth = 1.6;
          canvas.drawPath(poly([2.6, 6, 12, 13.6, 21.4, 6], false), s);
          dot(12, 13.4, 2.6, hole);
        });
      case Glyph.radio:
        line(16, 8, 20, 1.6, 1.6);
        cut(() {
          rr(2, 7.5, 20, 13, 2, f);
          dot(8, 14, 3.6, hole);
          canvas
            ..drawRect(const Rect.fromLTWH(14, 11, 5.4, 1.6), hole)
            ..drawRect(const Rect.fromLTWH(14, 15, 5.4, 1.6), hole);
        });
      case Glyph.tag:
        cut(() {
          rr(6, 6, 12, 17, 4, f);
          dot(12, 9.4, 1.4, hole);
          canvas
            ..drawRect(const Rect.fromLTWH(8.6, 13, 6.8, 1.3), hole)
            ..drawRect(const Rect.fromLTWH(8.6, 16.4, 6.8, 1.3), hole);
        });
        canvas.drawArc(const Rect.fromLTWH(7.5, 0.5, 9, 13), 3.5, 2.4, false, s..strokeWidth = 1.2);
      case Glyph.trophy:
        canvas.drawPath(
          Path()
            ..moveTo(6, 2)
            ..lineTo(18, 2)
            ..cubicTo(18, 10, 16, 14, 12, 14)
            ..cubicTo(8, 14, 6, 10, 6, 2)
            ..close(),
          f,
        );
        rr(11, 13, 2, 5, 0, f);
        rr(7, 18, 10, 3.4, 1, f);
        canvas
          ..drawArc(const Rect.fromLTWH(2.4, 3, 7, 7), 1.6, 3.2, false, s..strokeWidth = 1.6)
          ..drawArc(const Rect.fromLTWH(14.6, 3, 7, 7), -1.6, 3.2, false, s);
      case Glyph.film:
        cut(() {
          rr(2, 4, 20, 16, 1.5, f);
          for (var x = 4.0; x < 20; x += 4) {
            canvas
              ..drawRect(Rect.fromLTWH(x, 5.4, 2, 2), hole)
              ..drawRect(Rect.fromLTWH(x, 16.6, 2, 2), hole);
          }
          canvas.drawPath(poly([10, 9, 15.4, 12, 10, 15]), hole);
        });
      case Glyph.share:
        line(12, 15, 12, 3, 2.4);
        canvas.drawPath(poly([7.4, 7.2, 12, 2.6, 16.6, 7.2], false), s..strokeWidth = 2.4);
        canvas.drawPath(poly([6, 11, 4, 11, 4, 21, 20, 21, 20, 11, 18, 11], false), s..strokeWidth = 2.2);
      case Glyph.rock:
        canvas.drawPath(poly([4, 17, 2.6, 11, 7, 5, 14, 3.6, 20, 7.4, 21.6, 14, 18, 19.6, 9, 20.6]), f);
      case Glyph.paper:
        cut(() {
          canvas.drawPath(poly([4.6, 2, 15, 2, 19.4, 6.4, 19.4, 22, 4.6, 22]), f);
          for (final y in [9.0, 12.5, 16.0]) {
            canvas.drawRect(Rect.fromLTWH(7.4, y, 9.2, 1.4), hole);
          }
        });
      case Glyph.scissors:
        line(8, 15.4, 17, 2.4, 2.4);
        line(16, 15.4, 7, 2.4, 2.4);
        canvas
          ..drawCircle(const Offset(6.6, 18.4), 3, s..strokeWidth = 2)
          ..drawCircle(const Offset(17.4, 18.4), 3, s);
      case Glyph.bubble:
        rr(2, 3, 20, 13.6, 3.5, f);
        canvas.drawPath(poly([7, 15, 7, 22, 13.6, 16]), f);
      case Glyph.play:
        canvas.drawPath(poly([6, 3, 21, 12, 6, 21]), f);
      case Glyph.pause:
        rr(5, 4, 5, 16, 1, f);
        rr(14, 4, 5, 16, 1, f);
      case Glyph.lock:
        canvas.drawArc(const Rect.fromLTWH(7.5, 2.6, 9, 13), 3.14, 3.14, false, s..strokeWidth = 2.6);
        rr(4.5, 9.6, 15, 12, 2, f);
      case Glyph.check:
        canvas.drawPath(poly([4, 12.6, 9.6, 18.4, 20.4, 5.6], false), s..strokeWidth = 3.2);
      case Glyph.sound:
        canvas
          ..drawPath(poly([2, 9, 7, 9, 13, 3.6, 13, 20.4, 7, 15, 2, 15]), f)
          ..drawArc(const Rect.fromLTWH(11, 7, 8, 10), -0.9, 1.8, false, s)
          ..drawArc(const Rect.fromLTWH(11.4, 3.6, 11, 17), -0.9, 1.8, false, s);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter o) => o.glyph != glyph || o.color != color;
}
