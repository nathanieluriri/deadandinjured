import 'package:flutter/widgets.dart';

abstract final class Tone {
  static const dead = Color(0xffff5a3c), deadInk = Color(0xffb3301c);
  static const injured = Color(0xffffb547), injuredInk = Color(0xff9a5c10);
  static const mine = Color(0xffe8e0d2), theirs = Color(0xffe0583a);
  static const paper = Color(0xffefe8d6),
      paperDark = Color(0xffd9cba8),
      ink = Color(0xff2b241d),
      faint = Color(0xff6d604d);
  static const brassLight = Color(0xffe7c97f), brass = Color(0xffb58d3c), brassDark = Color(0xff6d4f1c);
  static const picked = Color(0xffffc15a);
  static const wood = Color(0xff7a5431),
      woodLight = Color(0xff946b43),
      woodDark = Color(0xff4a321e),
      pitch = Color(0xff17120e);
  static const cream = Color(0xfff4ead2), oxblood = Color(0xff6e2a20), oxbloodDark = Color(0xff3c140f);
  static const dusk = Color(0xff3d2138), ember = Color(0xffe07a48), won = Color(0xff2f6b3c);
}

abstract final class Type {
  static const stencil = TextStyle(
    fontFamily: 'Stardos Stencil',
    fontWeight: FontWeight.w700,
    color: Tone.cream,
    height: 1.05,
  );
  static const typed = TextStyle(fontFamily: 'Courier Prime', color: Tone.ink, fontSize: 16, height: 1.3);
  static const typedBold = TextStyle(
    fontFamily: 'Courier Prime',
    fontWeight: FontWeight.w700,
    color: Tone.ink,
    fontSize: 16,
    height: 1.3,
  );
  static const pencil = TextStyle(
    fontFamily: 'Caveat',
    fontWeight: FontWeight.w700,
    color: Tone.ink,
    fontSize: 22,
    height: 1.1,
  );
  static const small = TextStyle(
    fontFamily: 'Archivo',
    fontWeight: FontWeight.w500,
    color: Tone.cream,
    fontSize: 14,
  );
  static const number = TextStyle(
    fontFamily: 'Archivo',
    fontWeight: FontWeight.w700,
    color: Tone.cream,
    fontSize: 16,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

const shade = [Shadow(color: Color(0xcc000000), blurRadius: 6, offset: Offset(0, 1.5))];

/// Which way round the screen is laid out.
extension Shape on BoxConstraints {
  bool get wide => maxWidth >= 720 && maxWidth > maxHeight * 0.95;
}
