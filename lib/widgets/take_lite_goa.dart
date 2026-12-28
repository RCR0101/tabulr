part of 'take_lite.dart';

extension _GoaScene on _Landscape {
  void bDome() {
    const roof = Color(0xffb05445);
    const plaster = Color(0xffffd1a1);
    const glass = Color(0xff124554);
    const shade = Color(0xff98616a);
    const cream = Color(0xffffeac0);
    final moon = Offset(math.min(33 - 6 * pan, halfWidth * .20), -117);
    glow(moon, 43, _Landscape.gold);
    c.drawCircle(moon, 13, Paint()..shader = ui.Gradient.linear(
        moon - const Offset(0, 13), moon + const Offset(0, 13),
        const [Color(0xfffff4ce), Color(0xffffc585)]));
    for (final (dx, dy, r) in [(-6.0, 2.0, 3.0), (-2.0, 5.0, 1.7), (6.0, -5.0, 2.0)]) {
      oval(moon + Offset(dx, dy), r, r, const Color(0x17cc8358));
    }
    silhouette(-58, 21, 1, const Color(0xff346577));
    silhouette(-52, 15, 3, const Color(0xff17465b));
    // Pull the wings into view and leave room for the paved approach.
    final facade = (halfWidth / 141).clamp(.65, .84);
    const landing = -48.0;
    c.save();
    c.translate(0, landing);
    c.scale(facade, .73);
    c.translate(0, 38);
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, 1);
      // Gabled bays beside the portico and the upper balcony railings.
      wash(const Rect.fromLTWH(57, -70, 151, 34), plaster, shade);
      box(69, -75, 139, 6, roof);
      for (int j = 0; j < 9; j++) {
        final left = 104.0 + 12 * j;
        for (int row = 0; row < 2; row++) {
          final top = -65.0 + row * 15;
          box(left, top, 9, 9, window(11 * row + j, glass));
          for (int k = 0; k < 6; k++) {
            box(left + k * 1.6, top + 5, .52, 4, shade);
          }
          box(left, top + 5, 9, .6, shade);
        }
      }
      box(60, -54, 148, 1.6, shade);
      // Open landings connect the two gabled buildings to the portico.
      for (final y in [-64.0, -51.0]) {
        box(59, y, 12, 8, const Color(0xff583e50));
        for (int i = 0; i < 7; i++) {
          box(60 + i * 1.6, y + 5, .4, 3, shade);
        }
        box(59, y + 4.8, 12, .4, plaster);
      }
      box(70, -72, 30, 35, plaster);
      c.drawPath(Path()..moveTo(67, -70)..lineTo(85, -78)..lineTo(103, -70)..close(),
          ink..color = plaster);
      line(const Offset(67, -70), const Offset(85, -78), roof, 1.4);
      line(const Offset(85, -78), const Offset(103, -70), roof, 1.4);
      oval(const Offset(85, -64), 4, 3, glass);
      for (final x in [75.0, 82.0, 93.0]) {
        final width = x == 82 ? 7.0 : 2.0;
        box(x, -64, width, 26, glass);
        box(x, -54, width, 3, plaster);
        box(x, -47, width, .6, shade);
      }
      box(84.7, -66, .65, 28, plaster);
      for (final y in [-62.0, -58.0, -43.0]) {
        box(81, y, 8, .51, plaster);
      }
      for (final y in [-65.0, -55.0, -40.0]) {
        box(70, y, 30, .56, shade);
      }
      c.restore();
    }
    // Pale, shallow cap above two distinct bands of glazing.
    const cap = Rect.fromLTWH(-27, -94, 54, 19);
    c.drawOval(cap, Paint()..shader = ui.Gradient.linear(cap.topLeft, cap.bottomRight,
        const [cream, Color(0xffe3b288), Color(0xff955e64)], const [0, .45, 1]));
    for (int i = -4; i <= 4; i++) {
      c.drawPath(Path()..moveTo(0, -93.9)..quadraticBezierTo(i * 4, -93, i * 6, -86),
          Paint()..style = PaintingStyle.stroke..strokeWidth = .29..color = const Color(0x47fff1d4));
    }
    box(-30, -87, 60, 2, cream);
    box(-29, -85, 58, 6, plaster);
    for (int j = -9; j <= 9; j++) {
      box(3 * j - .98, -84, 1.96, 3, glass);
    }
    box(-47, -81, 94, 12, plaster);
    box(-48, -78, 96, 1, cream);
    for (int j = -7; j <= 7; j++) {
      box(j * 6 - 2, -76, 4.5, 7, glass);
    }
    wash(const Rect.fromLTWH(-60, -69, 120, 31), const Color(0xff663e55), const Color(0xffd99c81));
    box(-60, -41, 120, 3, shade);
    for (final side in [-1.0, 1.0]) {
      for (int j = 0; j < 5; j++) {
        final x = side * (25 + 6 * j);
        box(x - 2, -61, 4, 8, window(j + side.toInt(), glass));
        box(x - 2, -49, 3, 7, glass);
      }
      box(side > 0 ? 22 : -52, -53, 30, 1.5, shade);
      for (final dx in [19.0, 39.0, 59.0]) {
        final x = side * dx;
        box(x - 2.3, -39.6, 4.6, 1.6, shade);
        box(x - 1.7, -66, 3.4, 27, plaster);
        box(x - 2.1, -66, 4.2, 1.8, cream);
        box(x + 1.7, -66, .8, 28, shade);
        for (int j = 0; j < 4; j++) {
          box(x - 1.7, -65 + j * 8, 3.4, .8, shade);
        }
      }
    }
    box(-61, -69, 122, 4, plaster);
    box(-61, -69, 122, .7, cream);
    box(-18, -65, 36, 27, plaster);
    box(-16, -62, 32, 24, const Color(0xff674457));
    box(-17, -64.7, 34, .65, cream);
    wash(const Rect.fromLTWH(-15, -60, 30, 22), glass, _Landscape.teal);
    for (int j = -3; j <= 3; j++) {
      box(j * 4 - .28, -60, .56, 22, const Color(0xff6b9990));
    }
    for (int j = 1; j < 5; j++) {
      box(-15, -60 + j * 4, 30, .6, const Color(0xff6b9990));
    }
    for (final x in [-12.0, -5.5, 8.0]) {
      box(x, -59, 3.1, 2.7, window(x.toInt(), glass).withAlpha(150));
    }
    glow(const Offset(0, -43), 15, _Landscape.gold);
    box(-10, -55, 20, 17, const Color(0xff614252));
    box(-6, -50, 12, 12, _Landscape.midnight);
    box(-6, -47, 12, .44, plaster);
    for (final x in [-23.0, 23.0, -44.0, 44.0]) {
      glow(Offset(x, -40), 8.5, _Landscape.gold);
      oval(Offset(x, -38.6), 1.5, .46, cream);
    }
    box(-6, -50, 12, .8, _Landscape.gold);
    for (final x in [-6.0, 0.0, 6.0]) {
      box(x, -50, .65, 12, _Landscape.gold);
    }
    c.restore();
    scenery(Campus.goa, (view) => view._courtyard(facade, landing, plaster, shade));
    final lawnStart = -15 + extra * 22 / 47;
    _palmsAndLawn(facade, lawnStart, cream, roof);
  }

  void _courtyard(double facade, double landing, Color plaster, Color shade) {
    c.save();
    c.translate(0, landing);
    final courtDepth = 1.5 + extra / 47;
    c.scale(facade, courtDepth);
    c.translate(0, 38);
    // The Lawns panorama looks across a broad gridded forecourt. Four
    // round planters stand clear of the entrance, in front of the stairs.
    wash(Rect.fromLTWH(-edge / facade, -38, edge * 2 / facade, 39), const Color(0xff936771), _Landscape.teal);
    for (int i = -12; i <= 12; i++) {
      line(Offset(i * 15, -38), Offset(i * 33, -10), const Color(0x88774659), .89);
    }
    for (final y in [-31.0, -26.0, -19.0]) {
      box(-edge / facade, y, edge * 2 / facade, .53, const Color(0x9978495b));
    }
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, 1);
      // The two ramps turn back on themselves around a solid curved wall.
      final ramp = Path()..moveTo(50, -40)..lineTo(108, -37.3)
          ..cubicTo(130, -36, 125, -32, 77, -31)..lineTo(77, -33)
          ..lineTo(59, -34)..close();
      c.drawPath(ramp, ink..color = const Color(0xff73485a));
      c.drawPath(Path()..moveTo(50, -40)..lineTo(108, -37.3)
          ..cubicTo(130, -36, 125, -34, 77, -32.6),
          Paint()..style = PaintingStyle.stroke..strokeWidth = .35..color = plaster);
      line(const Offset(55, -39), const Offset(91, -35), shade, .7);
      c.restore();
    }
    for (int i = 0; i < 7; i++) {
      final width = 50 + i * 2.5;
      final y = -37 + i * 1.22 / courtDepth;
      line(Offset(-width, y), Offset(width, y), plaster, .63 / courtDepth);
    }
    final outside = math.min(105.0, (halfWidth - 26) / facade);
    for (final x in [-outside, -35.0, 35.0, outside]) {
      c.save();
      c.translate(x, -29);
      c.scale(1, .87 / courtDepth);
      c.translate(-x, 26);
      oval(Offset(x, -23), 11, 2, const Color(0xff493447));
      for (final dx in [-6.0, 0.0, 6.0]) {
        box(x + dx - .74, -26, 1.48, 3.6, const Color(0xffbf8d7c));
      }
      oval(Offset(x, -25), 9.7, 2.1, const Color(0xffb97b70));
      oval(Offset(x, -26), 9.7, 2.1, plaster);
      oval(Offset(x, -26.9), 8.5, 1.9, const Color(0xff357261));
      oval(Offset(x, -27.8), 7.3, 1.15, const Color(0xff59805c));
      c.restore();
    }
    c.restore();
  }

  void _palmsAndLawn(double facade, double lawnStart, Color cream, Color roof) {
    wash(Rect.fromLTWH(-edge, lawnStart, 2 * edge, extra - lawnStart + 1),
        const Color(0xff357365), _Landscape.teal);
    c.save();
    // Keep the inner pair in view even on narrow phones.
    c.translate(0, lawnStart + 16);
    final post = -10 * facade;
    oval(Offset(post, -13), 7.2, 1.45, const Color(0xff1e4a43));
    oval(Offset(post, -13.5), 5.2, 1.04, const Color(0xffc3927a));
    final finial = Offset(post, -46 - extra * .38);
    line(Offset(post, -13.5), finial, const Color(0xffd6b9ac), .49);
    oval(finial, .54, .54, cream);
    line(Offset(post, -13.5), Offset(post + 10, -12), const Color(0x88223640), .58);
    final palmInset = (115 - halfWidth).clamp(-6.0, 42.0) * .96;
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, 1);
      c.translate(115 - palmInset, -17);
      // The palms are grouped in red-edged beds with a conifer alongside.
      box(18, -73, 1.3, 73, _Landscape.midnight);
      for (int i = 0; i < 17; i++) {
        final y = -74.0 + i * 3.9;
        final w = 2 + .73 * i;
        c.drawPath(Path()..moveTo(19, y)..lineTo(19 + w, y + 9)
            ..lineTo(19, y + 7)..lineTo(19 - w, y + 9)..close(), ink..color = _Landscape.teal);
      }
      if (halfWidth + palmInset > 145) {
        box(35, 4, 34, 2, roof);
        box(36, -1, 32, 5, const Color(0xff66925d));
        for (final dx in [40.0, 51.0, 60.0]) {
          _palm(dx, 71 + 5 * math.sin(dx), .37 * math.sin(dx));
        }
      }
      box(-19, 2, 38, 2, roof);
      c.drawPath(Path()..moveTo(-19, 2)..lineTo(-14, -5)..lineTo(14, -5)
          ..lineTo(19, 2)..close(), ink..color = const Color(0xff66925d));
      box(-19, 1.8, 38, .63, const Color(0xfff0a173));
      c.restore();
    }
    for (final (x, height, bend) in [
      (-125.0, 70.0, .34), (-116.0, 85.0, .14), (-107.0, 75.0, -.24),
      (106.0, 78.0, -.14), (115.0, 72.0, -.29), (124.0, 85.0, .18),
    ]) {
      c.save();
      final dx = x - x.sign * palmInset;
      oval(Offset(dx, -17), 7, 1.16, _Landscape.teal);
      c.translate(0, -21);
      _palm(dx, height + extra * .38, bend);
      c.restore();
    }
    // Low flower beds follow the two edges of the lawn.
    final grass = extra * 25 / 47 - 1;
    for (int i = 0; i < 96; i++) {
      final x = 131 * math.sin(i * 4.1);
      final y = -14 + (grass + 13) * (i * .618 % 1);
      line(Offset(x, y), Offset(x + 1.3, y - .7), const Color(0x4578bc82), .43);
    }
    c.translate(0, grass);
    c.scale(1 + .06 * pan, 1);
    for (final side in [-1.0, 1.0]) {
      for (int i = 0; i <= 50; i++) {
        final x = side * (19 + i * 4.5);
        final y = -1 - (12 + extra * .52) * math.sin(i / 38) + .93 * math.cos(i * 8 + side);
        oval(Offset(x, y), 7, 4.6, _Landscape.teal);
        oval(Offset(x + side * 2, y + 3), 9, 4, const Color(0xff103747));
        for (int j = 0; j < 4; j++) {
          final dx = side * (2.9 + math.cos(i * 17 + j * 5));
          oval(Offset(x - dx, y + 2.6 * math.cos(i * 8 + j * 3.7)),
              .94, .72, j == 0 && i % 3 != 0 ? _Landscape.gold : const Color(0xff518960));
        }
      }
    }
    c.restore();
  }

  void _palm(double x, double height, double bend) {
    c.save();
    c.translate(x,4);
    c.scale(height/115);
    c.drawPath(Path()..moveTo(-6,0)..quadraticBezierTo(8*bend-3,-60, -18*bend-2,-114)
        ..lineTo(-18*bend+2,-114)..quadraticBezierTo(8*bend+5,-60,6,0)..close(),
        ink..color=_Landscape.midnight);
    c.translate(-18*bend,-114);
    c.rotate(.04*math.sin(phase+bend));
    for (final side in [-1.0,1.0]) {
      for (int j=0;j<4;j++) {
        c.save();
        c.scale(side,1);
        c.rotate(-.91 + j*.56 + .07*side);
        final length = j.isEven ? 36.0 : 44.0;
        final leaf = Path()..moveTo(0, 0)..quadraticBezierTo(length * .5, -30, length, 6);
        for (int i = 17; i >= 1; i--) {
          final f = i / 18;
          final arch = math.sin(math.pi * f);
          final y = 6 * f - 10 * arch;
          leaf..lineTo(length * f + 2, y + 6 * arch)..lineTo(length * f - 1, y);
        }
        c.drawPath(leaf..close(), ink..color = j.isEven ? const Color(0xff0d3641) : _Landscape.midnight);
        c.drawPath(Path()..moveTo(0, 0)..quadraticBezierTo(length * .56, -23, length, 6),
            Paint()..style = PaintingStyle.stroke..strokeWidth = .76..color = const Color(0xff1e4351));
        c.restore();
      }
    }
    c.restore();
  }
}
