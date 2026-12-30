part of 'take_lite.dart';

/// Measured from the campus tour's Rotunda panorama and long-lens photos: see
/// docs/take-lite-landmarks.md. One unit is about a 34th of the shaft's width.
extension _PilaniScene on _Landscape {
  static const _cream = Color(0xfff6dcae), _lit = Color(0xffffeec6);
  static const _shade = Color(0xffa98a90), _maroon = Color(0xff96434a);
  static const _dark = Color(0xff292545);

  void clockTower() {
    silhouette(-42, 30, .4, const Color(0xff484783));
    silhouette(-35, 26, 2, const Color(0xff272f61));
    c.save();
    c.translate(0, -23);
    c.scale(.87, .87);
    _wings();
    _tower();
    _porch();
    c.restore();
    scenery(Campus.pilani, (view) => view._rotunda());
  }

  /// A cream band with the maroon coping every ledge has.
  void _ledge(double x, double y, double w) {
    box(x, y, w, 1.5, _lit);
    box(x, y, w, .7, _maroon);
  }

  void _wings() {
    // One big feathery tree on the left, low crowns far off on the right.
    _canopy(-104, -62, 13, const Color(0xff283054), const Color(0xff66706f));
    _canopy(-93, -55, 10, const Color(0xff283054), const Color(0xff66706f));
    _canopy(-116, -54, 10, const Color(0xff283054), const Color(0xff66706f));
    _canopy(132, -57, 9, const Color(0xff273451), const Color(0xff64516f));
    _canopy(146, -55, 7, const Color(0xff273451), const Color(0xff64516f));
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, 1);
      // Long low wing with its upper colonnade.
      wash(const Rect.fromLTWH(60, -54, 190, 24), _cream, _shade);
      _ledge(60, -54, 190);
      box(80, -48.4, 170, 6.8, _dark);
      for (int i = 0; i < 21; i++) {
        final x = 80 + i * 8.0;
        box(x + 2.2, -47.8, 4.4, 5.2, window(i * 3 + side.toInt(), _dark).withAlpha(210));
        for (final dx in [-.7, .7]) {
          box(x + dx, -48.4, .8, 6.8, _lit);
        }
      }
      box(60, -41.6, 190, .8, _lit);
      // Two-storey block: three windows, three vents, and a slab between.
      wash(const Rect.fromLTWH(27, -68, 35.5, 34), _cream, _shade);
      _ledge(26.5, -68, 36.5);
      box(26, -57, 40.5, 1.3, _lit);
      box(26, -55.7, 40, .8, _shade);
      _ledge(27, -47.6, 36);
      for (final x in [35.7, 42.8, 49.6]) {
        box(x + 1.3, -61, 2.4, 2.4, _shade);
        box(x + 1.9, -60.4, 1.2, 1.2, _dark);
        box(x + 1.5, -42, 2.1, 2.1, _shade);
        box(x, -55, 5.2, 7, _dark);
        box(x + .3, -54.7, 4.6, 6.4, window(x.round() + side.toInt(), _dark));
        for (int i = 1; i < 3; i++) {
          box(x + i * 1.73 - .15, -55, .3, 7, _dark);
          box(x, -55 + i * 2.3, 5.2, .3, _dark);
        }
      }
      // Slim pylon with five slots.
      wash(const Rect.fromLTWH(15, -72.4, 13, 24), _lit, _cream);
      _ledge(14.6, -72.4, 14);
      for (int j = 0; j < 5; j++) {
        box(20.7, -68.3 + j * 3, 3, 2.1, _dark);
      }
      c.restore();
    }
    // Narrow conifers in front of the left wing.
    for (final (x, h) in [(-178.0, 17.0), (-141.0, 12.0), (-126.0, 15.0), (-109.0, 13.0), (-82.0, 11.0)]) {
      c.drawPath(Path()..moveTo(x, -34 - h)..quadraticBezierTo(x + 4.2, -38, x + 2.6, -33)
          ..lineTo(x - 2.6, -33)..quadraticBezierTo(x - 4.2, -38, x, -34 - h)..close(),
          ink..color = const Color(0xff2b4a47));
      for (int i = 0; i < 6; i++) {
        oval(Offset(x - 1 + math.sin(i * 5.0), -35 - i * h * .13), 1.1, .7, const Color(0xff57775c));
      }
    }
  }

  void _tower() {
    // Floodlit from below, so it brightens towards the foot.
    c.drawPath(Path()..addPolygon(const [Offset(-14.9, -129), Offset(14.9, -129), Offset(17.2, -59), Offset(-17.2, -59)], true),
        Paint()..shader = ui.Gradient.linear(const Offset(0, -129), const Offset(0, -59),
            const [Color(0xffe9c89d), _lit]));
    line(const Offset(14.2, -129), const Offset(16.5, -59), const Color(0x66a98a90), 1.2);
    // The tall window strip. Only its two inner bars rise past the top.
    box(-4.3, -122.4, 8.6, 48, _maroon);
    for (final (top, height, glazed) in [
      (-121.9, 11.4, true), (-110.0, 6.0, false), (-103.6, 10.6, true),
      (-92.6, 6.0, false), (-86.2, 11.4, true),
    ]) {
      for (final x in [-3.7, -1.1, 1.5]) {
        box(x, top, 2.2, height, glazed ? _dark : const Color(0xfff1cf97));
        if (glazed) {
          for (int i = 1; i < 5; i++) {
            box(x, top + i * height / 5, 2.2, .35, _maroon);
          }
        }
      }
    }
    for (final x in [-1.5, 1.1]) {
      box(x, -124.6, .5, 50, _maroon);
    }
    box(-7.9, -74.6, 15.8, .7, _maroon);
    box(-7.9, -73.9, 15.8, 1.2, _lit);
    box(-6.9, -72.7, 13.8, .9, _shade);
    for (int i = -3; i <= 3; i++) {
      box(i * 1.9 - .5, -71.8, 1, .8, _shade);
    }
    // Five lights in one frame, a cream panel beneath.
    box(-5.9, -69, 11.8, 7.4, _maroon);
    for (int i = -2; i <= 2; i++) {
      box(i * 2.2 - .8, -68.4, 1.6, 6.2, _dark);
    }
    box(-5.9, -61.6, 11.8, 2, _lit);

    // Clock stage: a step on each side, joints only beside the dial.
    box(-13.7, -140.4, 27.4, 11.6, const Color(0xffdcb790));
    wash(const Rect.fromLTWH(-11.8, -147.6, 23.6, 19), _lit, _cream);
    for (int i = 0; i < 9; i++) {
      for (final x in [-11.8, 7.8]) {
        box(x, -145 + i * 1.75, 4, .25, const Color(0x77a98a90));
      }
    }
    box(-7.6, -145.4, 15.2, 17, const Color(0xfffff0cf));
    box(7.6, -145.4, .4, 17, _shade);
    for (final x in [-15.4, 4.9]) {
      box(x, -129.5, 10.5, 1.3, _lit);
      box(x, -129.5, 10.5, .75, _maroon);
    }
    box(-5.6, -127, 11.2, .8, _maroon);

    // Belfry: a scalloped opening under a drooping eave.
    wash(const Rect.fromLTWH(-6.7, -160, 13.4, 12.6), _lit, _cream);
    box(-6.9, -150.1, 13.8, .6, _maroon);
    c.drawPath(Path()..moveTo(-5.4, -160)..lineTo(-5.4, -163.4)..quadraticBezierTo(-4.6, -165.4, 0, -166)
        ..quadraticBezierTo(4.6, -165.4, 5.4, -163.4)..lineTo(5.4, -160)..close(), ink..color = _cream);
    final eave = Path()..moveTo(-8.7, -154.6)..quadraticBezierTo(-8.6, -161.6, 0, -162.8)
        ..quadraticBezierTo(8.6, -161.6, 8.7, -154.6)..quadraticBezierTo(6.4, -160, 0, -160.7)
        ..quadraticBezierTo(-6.4, -160, -8.7, -154.6)..close();
    c.drawPath(eave, ink..color = const Color(0xffe6c49b));
    c.drawPath(eave, Paint()..style = PaintingStyle.stroke..strokeWidth = .5..color = _maroon);
    _scallop(0, -154.6, 2.6, 4.2, _dark);
    for (final x in [-1.3, 0.0, 1.3]) {
      box(x - .12, -157.4, .24, 6.8, _shade);
    }
    for (final y in [-154.6, -152.6]) {
      box(-2.6, y, 5.2, .24, _shade);
    }
    c.drawPath(Path()..moveTo(-1.3, -165.8)..quadraticBezierTo(-.3, -167, 0, -171.6)
        ..quadraticBezierTo(.3, -167, 1.3, -165.8)..close(), ink..color = _maroon);
    line(const Offset(-1.5, -171.4), const Offset(1.3, -171.4), _shade, .3);
    line(const Offset(-1.5, -171.4), const Offset(-1.7, -173), _shade, .5);

    const dial = Offset(0, -137);
    glow(dial, 20, _Landscape.gold);
    oval(dial, 6.6, 6.6, _maroon);
    oval(dial, 5.5, 5.5, const Color(0xff5e2937));
    c.drawCircle(dial, 5.3, Paint()..shader = ui.Gradient.radial(
        dial, 5.3, const [Color(0xfffff4cd), Color(0xffffd98d)]));
    // Leaded petals inside the ring of hours.
    for (int i = 0; i < 12; i++) {
      final a = math.pi * i / 6;
      final tip = dial + Offset.fromDirection(a, 3.5);
      for (final turn in [-.26, .26]) {
        line(dial + Offset.fromDirection(a + turn, 1.8), tip, const Color(0x99744a45), .16);
        line(dial, dial + Offset.fromDirection(a + turn, 1.8), const Color(0x99744a45), .16);
      }
      line(dial + Offset.fromDirection(a, 4), dial + Offset.fromDirection(a, 5.1), _dark, i % 3 == 0 ? .75 : .5);
    }
    c.drawCircle(dial, 3.7, Paint()..style = PaintingStyle.stroke..strokeWidth = .2..color = const Color(0xaa744a45));
    for (final hand in [true, false]) {
      final turns = (1 - settle) * 2 + minute;
      final angle = -.5 * math.pi + math.pi * 2 * (hand ? turns : (8 + turns) / 12);
      line(dial, dial + Offset.fromDirection(angle, hand ? 4.4 : 3), _Landscape.midnight, .8);
    }
    oval(dial, .7, .7, _Landscape.midnight);
  }

  void _porch() {
    box(-17.6, -59.4, 35.2, 8, _cream);
    _ledge(-17.6, -59.4, 35.2);
    wash(const Rect.fromLTWH(-31, -47, 62, 14), _cream, _shade);
    _ledge(-31, -47, 62);
    wash(const Rect.fromLTWH(-26, -53.6, 52, 20), _lit, _cream);
    _ledge(-26.5, -53.6, 53);
    box(-14.5, -44, 29, 11, _maroon);
    box(-13.8, -43.4, 27.6, 10.4, _dark);
    for (final x in [-9.0, -3.0, 3.0]) {
      box(x, -41, 5.4, 8, window(x.round() + 9, _dark));
    }
    // Bougainvillea climbs both sides of the opening, pinker on the left.
    for (final (x, tint) in [(-18.0, Color(0xffc9587f)), (18.0, Color(0xff6f8a55))]) {
      _canopy(x, -40, 5.2, const Color(0xff33483f), tint);
      _canopy(x - x.sign, -46.5, 4.2, const Color(0xff33483f), tint);
      _canopy(x + x.sign * 2.4, -36, 3.8, const Color(0xff33483f), const Color(0xffa5527f));
    }
    // White floodlights on the outer corners and above the porch.
    for (final (x, y) in [(-62.0, -70.0), (62.0, -70.0), (-20.0, -55.0), (20.0, -55.0)]) {
      glow(Offset(x, y), 7, const Color(0xfffff6e0));
      oval(Offset(x, y), .8, .8, Colors.white);
    }
  }

  /// A cusped arch: [half] wide each way, [height] from its spring to the foot.
  void _scallop(double x, double spring, double half, double height, Color color) {
    for (int k = 0; k < 7; k++) {
      final a = math.pi * k / 6;
      oval(Offset(x + half * .78 * math.cos(a), spring - half * .8 * math.sin(a)), half * .3, half * .3, color);
    }
    oval(Offset(x, spring), half * .85, half * .92, color);
    box(x - half, spring, 2 * half, height, color);
  }

  void _rotunda() {
    const frame = Color(0xfff1dcb8), wall = Color(0xffbd8750), foot = Color(0xff81564f);
    wash(Rect.fromLTWH(-edge, -34, edge * 2, 35 + extra), const Color(0xff9b6063), const Color(0xff392b49));
    // Nine niches, a passage and three more on each side. Each bay is a little
    // closer, so the coping rises and the feet drop away from the centre.
    double at(double bay) => 14.2 * bay + .33 * bay * bay;
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, 1);
      for (int j = 0; j < 15; j++) {
        final x = at(j.toDouble()), width = at(j + 1.0) - x;
        if (x > halfWidth + 4) break;
        final top = -54 - j * j * .1, height = 24 + j * j * .19;
        final slope = Path()..moveTo(x - .3, top)..lineTo(x + width + .3, -54 - (j + 1) * (j + 1) * .1)
            ..lineTo(x + width + .3, top + height + (2 * j + 1) * .09)..lineTo(x - .3, top + height)..close();
        c.drawPath(slope, Paint()..shader = ui.Gradient.linear(Offset(0, top), Offset(0, top + height), const [wall, foot]));
        line(Offset(x - .3, top + .5), Offset(x + width + .3, -53.5 - (j + 1) * (j + 1) * .1), frame, 1);
        for (final f in [.44, .64]) {
          box(x, top + height * f, width, .35, const Color(0x40ffeec6));
        }
        // Square openings under the coping, none above the crest.
        for (int k = 0; j > 0 && k < 5; k++) {
          box(x + (k + .2) * width / 5, top + 1.6 - k * .04, 1.5, 1.3, const Color(0xff5b4250));
        }
        // White railing.
        final rail = Path()..moveTo(x + 1, top)..lineTo(x + 1, top - 2.2)..lineTo(x + width - 1, top - 2.2)..lineTo(x + width - 1, top);
        c.drawPath(rail, Paint()..style = PaintingStyle.stroke..strokeWidth = .45..color = const Color(0xffcfc3c4));
      }
      for (int j = 0; j < 13; j++) {
        final bay = j + 1.55, x = at(bay), width = at(bay + .5) - at(bay - .5);
        if (x > halfWidth + 14) break;
        final top = -54 - bay * bay * .1 + 5, foot = -30 + bay * bay * .09;
        final half = width * (j == 9 ? .52 : .3);
        box(x - half, top, 2 * half, foot - top, frame);
        if (j == 9) {
          wash(Rect.fromLTWH(x - half * .78, top + 2, half * 1.56, foot - top - 2), const Color(0xffa87448), const Color(0xff5f4148));
          continue;
        }
        // Each is lit from inside, amber but for the odd white lamp.
        final white = side > 0 && (j == 0 || j == 3);
        final glowing = white ? const Color(0xffe9e6ee) : const Color(0xffffc476);
        final arch = half * .62, spring = top + 3.2 + arch;
        _scallop(x, spring, arch, foot - spring, Color.lerp(glowing, const Color(0xff8a5a3c), white ? .3 : .42)!);
        wash(Rect.fromLTWH(x - arch, spring + 2, 2 * arch, foot - spring - 2), glowing.withAlpha(0), glowing);
        glow(Offset(x, foot - 1), 8, glowing);
      }
      // Full clumps on the left hide some niches. On the right, young shrubs
      // stand in a low strip.
      for (int k = 0; k < 74; k++) {
        final bay = 1 + k * .15, x = at(bay), y = -29.6 + bay * bay * .09;
        if (x > halfWidth + 4) break;
        final gap = side < 0 && (k % 17 < 3);
        final tall = side < 0 ? (gap ? 1.2 : 5.2 + 1.4 * math.sin(k * 1.3)) : (k % 9 < 3 ? 4.0 + math.sin(k * 5) : 1.3);
        oval(Offset(x, y - tall * .42), 2.2, tall * .62, const Color(0xff27443f));
        oval(Offset(x - .4, y - tall * .8), 1.5, tall * .22 + .2, const Color(0xff4d7350));
        if (tall > 3) oval(Offset(x + .9, y - tall * .45), .9, .6, const Color(0xff3c6049));
      }
      c.restore();
    }
    _crest();
    _rotundaFloor();
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.translate(0, extra * .86);
      for (int i = 0; i < 21; i++) {
        final x = side * (43 + i * 4);
        final y = 5 - i * .36 + math.sin(i * 1.8);
        oval(Offset(x, y), 6, 5, _Landscape.midnight);
        for (int j = 0; j < 4; j++) {
          oval(Offset(x + 2.7 * math.cos(j * 7 + i), y + 3 * math.sin(i * 4 + j)),
              .85, .76, j.isEven ? const Color(0xff57775c) : const Color(0xff35565a));
        }
      }
      c.restore();
    }
  }

  /// The institute's crest in relief: a gear and a V under a lettered arc.
  void _crest() {
    const at = Offset(0, -42.4);
    const relief = Color(0xffffe2a6), cut = Color(0xffb27a45);
    Paint stroke(double width, Color color) => Paint()..style = PaintingStyle.stroke..strokeWidth = width..color = color;
    glow(at, 19, const Color(0xffffc476));
    c.drawArc(Rect.fromCircle(center: at, radius: 7.2), math.pi, math.pi, false, stroke(2.2, relief));
    for (int i = 1; i < 22; i++) {
      final a = math.pi + i * math.pi / 22;
      line(at + Offset.fromDirection(a, 6.7), at + Offset.fromDirection(a, 7.7), cut, .28);
    }
    c.drawArc(Rect.fromCircle(center: at, radius: 8), .36 * math.pi, .28 * math.pi, false, stroke(2, relief));
    oval(at, 6, 6, relief);
    for (int i = 0; i < 18; i++) {
      line(at + Offset.fromDirection(i * math.pi / 9, 4.7), at + Offset.fromDirection(i * math.pi / 9, 5.4), cut, .75);
    }
    c.drawCircle(at, 4.7, stroke(.4, cut));
    oval(at, 4.3, 4.3, const Color(0xfff0c98a));
    for (final x in [-1.0, 1.0]) {
      line(at + Offset(x * 1.9, -3.7), at + const Offset(0, 3.7), relief, 1);
      line(at + Offset(x * 1.35, -3.6), at + const Offset(0, 2.2), cut, .25);
      for (int i = 0; i < 3; i++) {
        line(at + Offset(x * 1.7, 1.6 - i * 1.2), at + Offset(x * (3.4 - i * .1), .4 - i * 1.2), cut, .3);
      }
    }
  }

  void _rotundaFloor() {
    const rose = Color(0xffb87370), sand = Color(0xffe3c09c), slate = Color(0xff43517a), pale = Color(0xffcdb6b0);
    c.save();
    c.translate(0, -29);
    c.scale(1 + .12 * pan, 1 + extra / 29);
    // From above the paving resolves into two concentric stars.
    c.translate(0, 17);
    c.scale(1, .131);
    oval(Offset.zero, 129, 129, sand);
    oval(Offset.zero, 124, 124, rose);
    final band = Paint()..style = PaintingStyle.stroke..color = slate;
    void star(double radius, double valley, double width, [Color colour = slate]) {
      final corners = List<Offset>.generate(24, (i) => Offset.fromDirection(
          i * math.pi / 12, i.isEven ? radius : valley));
      c.drawPath(Path()..addPolygon(corners, true), band..strokeWidth = width..color = colour);
    }
    // Sand lozenges between the slate zigzags, rose ones outside them.
    for (int i = 0; i < 12; i++) {
      final a = (i + .5) * math.pi / 6;
      c.drawPath(Path()..addPolygon([Offset.fromDirection(a, 93), Offset.fromDirection(a + math.pi / 12, 91),
          Offset.fromDirection(a, 71), Offset.fromDirection(a - math.pi / 12, 91)], true), ink..color = sand);
    }
    star(118, 93, 5.5, pale);
    star(91, 71, 8, sand);
    star(91, 71, 4);
    for (int i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      line(Offset.fromDirection(a, 91), Offset.fromDirection(a + math.pi / 12, 93), pale, 3.5);
      line(Offset.fromDirection(a, 91), Offset.fromDirection(a - math.pi / 12, 93), pale, 3.5);
    }
    // The stage is a low step up: four arcs of hedge, stairs on the diagonals.
    oval(Offset.zero, 68, 68, pale);
    for (int i = 0; i < 4; i++) {
      final middle = i * math.pi / 2;
      for (final (radius, width, colour) in [
        (64.0, 7.0, Color(0xff254638)), (62.5, 3.0, Color(0xff688049)),
      ]) {
        c.drawArc(Rect.fromCircle(center: Offset.zero, radius: radius), middle - .56, 1.12, false,
            band..strokeWidth = width..color = colour);
      }
      for (int j = 0; j < 4; j++) {
        c.drawArc(Rect.fromCircle(center: Offset.zero, radius: 60 + j * 2.2), middle + math.pi / 4 - .2, .4, false,
            band..strokeWidth = .9..color = slate);
      }
    }
    band.color = slate;
    oval(Offset.zero, 59, 59, sand);
    oval(Offset.zero, 56, 56, rose);
    star(52, 39, 1.9);
    for (int i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      c.drawPath(Path()..addPolygon([Offset.fromDirection(a, 51),
          Offset.fromDirection(a + math.pi / 12, 39), Offset.fromDirection(a, 26),
          Offset.fromDirection(a - math.pi / 12, 39)], true), ink..color = sand);
    }
    for (int i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      c.drawPath(Path()..addPolygon([Offset.zero, Offset.fromDirection(a, 28),
          Offset.fromDirection(a + math.pi / 12, 41), Offset.fromDirection(a + math.pi / 6, 28)], true),
          ink..color = i.isEven ? const Color(0xffa95c5e) : const Color(0xff33426c));
    }
    oval(Offset.zero, 5, 5, sand);
    c.restore();
  }
}
