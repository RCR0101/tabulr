part of 'take_lite.dart';

/// The B-Dome from the half-moon lawn in front of it, facing the entrance.
/// Proportions were measured from photos: see docs/take-lite-landmarks.md.
extension _GoaScene on _Landscape {
  static const _plaster = Color(0xffffd7a6), _sunny = Color(0xffffe9c3);
  static const _recess = Color(0xffb98068), _band = Color(0xff5d3a40);
  static const _roof = Color(0xffa9513f), _glass = Color(0xff1d5458);
  static const _granite1 = Color(0xff7d4a48);

  void bDome() {
    final moon = Offset(math.min(33 - 6 * pan, halfWidth * .20), -117);
    glow(moon, 43, _Landscape.gold);
    c.drawCircle(moon, 13, Paint()..shader = ui.Gradient.linear(
        moon - const Offset(0, 13), moon + const Offset(0, 13),
        const [Color(0xfffff4ce), Color(0xffffc585)]));
    for (final (dx, dy, r) in [(-6.0, 2.0, 3.0), (-2.0, 5.0, 1.7), (6.0, -5.0, 2.0)]) {
      oval(moon + Offset(dx, dy), r, r, const Color(0x17cc8358));
    }
    silhouette(-56, 17, 1, const Color(0xff4b5f7d));
    silhouette(-51, 13, 3, const Color(0xff2b4a62));
    // Pull the wings into view on a narrow screen.
    final size = (halfWidth / 141).clamp(.65, .84);
    const landing = -46.0;
    c.save();
    c.translate(0, landing);
    c.scale(size, size);
    _wing(-1);
    _wing(1);
    _hall();
    c.restore();
    final lawn = -27 + extra * .12;
    scenery(Campus.goa, (view) => view._forecourt(size, landing, lawn));
    _lawnAndPalms(lawn);
  }

  /// One side of the building, with y measured up from the portico floor. The
  /// wing turns towards the lawn, so it grows as it goes.
  void _wing(double side) {
    c.save();
    c.scale(side, 1);
    // An open landing joins the hall to the first gable.
    box(58, -26, 14, 26, const Color(0xffa98983));
    for (final y in [-23.0, -11.5]) {
      box(60, y, 11, 8, const Color(0xff583e50));
      _railing(60, y + 5, 11);
    }
    double grow(double x) => 1 + math.max(0, x - 105) * .0042;
    Path strip(double from, double to, double top, double foot) => Path()..addPolygon([
      Offset(from, top * grow(from)), Offset(to, top * grow(to)),
      Offset(to, foot * grow(to) + (to - 105) * .02), Offset(from, foot * grow(from) + (from - 105) * .02),
    ], true);
    c.drawPath(strip(104, 236, -29, 0), Paint()..shader = ui.Gradient.linear(
        const Offset(0, -34), Offset.zero, const [_plaster, Color(0xffc08a72)]));
    c.drawPath(strip(102, 238, -34, -28.6), ink..color = _roof);
    c.drawPath(strip(102, 238, -29.4, -28.4), ink..color = const Color(0xff7c3a35));
    for (int j = 0; j < 11; j++) {
      final x = 107 + j * 12.0, g = grow(x);
      for (final (row, top) in [(0, -25.5), (1, -12.5)]) {
        box(x, top * g, 9, 9.6 * g, window(11 * row + j, _glass));
        box(x + 4.3, top * g, .4, 9.6 * g, _band);
        _railing(x - .5, (top + 6.2) * g, 10);
      }
      box(x - 2.6, -28.4 * g, 2, 28.4 * g, _sunny);
      for (final y in [-22.0, -9.0]) {
        box(x - 2.6, y * g, 2, 1, _band);
      }
    }
    _gable(88, 34, 1);
    _gable(232, 40, 1.34);
    c.restore();
  }

  void _railing(double x, double y, double w) {
    for (double at = x; at < x + w; at += 1.4) {
      box(at, y, .45, 3.4, _recess);
    }
    box(x, y, w, .6, _sunny);
  }

  void _gable(double x, double w, double g) {
    final half = w / 2;
    wash(Rect.fromLTWH(x - half, -28 * g, w, 28 * g + 1), _sunny, _plaster);
    c.drawPath(Path()..moveTo(x - half - 1.5, -27.6 * g)..lineTo(x, -36.5 * g)
        ..lineTo(x + half + 1.5, -27.6 * g)..close(), ink..color = _sunny);
    for (final end in [-1.0, 1.0]) {
      line(Offset(x + end * (half + 1.5), -27.4 * g), Offset(x, -36.4 * g), const Color(0xffc7826a), .9);
    }
    // An arched window over a tall one, between slim ones.
    oval(Offset(x, -25 * g), 4, 3 * g, _glass);
    for (final (dx, wide) in [(-11.0, 2.4), (-4.0, 8.0), (8.6, 2.4)]) {
      box(x + dx, -25 * g, wide, 9 * g, _glass);
      box(x + dx, -12 * g, wide, 11 * g, _glass);
    }
    for (final y in [-25.0, -21.0, -9.0, -5.0]) {
      box(x - 4, y * g, 8, .5, _sunny);
    }
    box(x - .3, -28 * g, .6, 27 * g, _sunny);
    for (final y in [-26.5, -14.2, -1.6]) {
      box(x - half, y * g, 4.2, 1.1, _band);
      box(x + half - 4.2, y * g, 4.2, 1.1, _band);
    }
  }

  void _hall() {
    // A smooth, shallow dome on a wide rim, only just clear of the roof.
    const cap = Rect.fromLTWH(-26, -51.5, 52, 21);
    c.drawOval(cap, Paint()..shader = ui.Gradient.linear(cap.topLeft, cap.bottomRight,
        const [Color(0xffd6a283), Color(0xffa8705a), Color(0xff6d4249)], const [0, .5, 1]));
    box(-.2, -53.4, .4, 2.2, _band);
    box(-26, -41, 52, 4, _recess);
    for (int i = -3; i <= 2; i++) {
      box(i * 8.2 + .9, -40.6, 6.2, 2.4, _glass);
    }
    c.drawRRect(RRect.fromLTRBR(-28.6, -43.2, 28.6, -40.8, const Radius.circular(1.1)), ink..color = _sunny);
    // The storey under it steps forward twice towards the middle.
    for (final (half, top, colour) in [
      (45.0, -37.4, Color(0xffe0ae86)), (37.0, -38.8, Color(0xffefc296)), (19.5, -40.4, _plaster),
    ]) {
      box(-half, top, 2 * half, 9.6, colour);
      box(-half - 1.4, top, 2 * half + 2.8, 1.5, _sunny);
      box(-half - 1, top + 1.5, 2 * half + 2, .5, _recess);
    }
    for (int j = -7; j <= 6; j++) {
      final x = j * 6.1 + .6;
      box(x, -36.6, 4.9, 5.4, const Color(0xff2f6f6a));
      box(x, -36.6, 4.9, 1.2, _glass);
    }

    // Behind the columns: upper rooms project over a plain ground floor.
    wash(const Rect.fromLTWH(-60, -30, 120, 30), const Color(0xff9a6458), const Color(0xffd79a78));
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, 1);
      box(22, -26, 27, 11.6, const Color(0xffe3ac84));
      box(22, -14.4, 27, 1.1, const Color(0xff8a5850));
      for (final (j, x) in [(0, 24.4), (1, 28.6), (2, 33.4), (3, 44.6)]) {
        box(x, -24, 3.2, 7.4, _sunny);
        box(x + .5, -23.5, 2.2, 6.4, window(j + side.toInt(), _glass));
      }
      for (final x in [25.0, 33.0, 46.0, 54.0]) {
        box(x, -9.6, 2.2, 6, _sunny);
        box(x + .4, -9.2, 1.4, 5.2, _glass);
      }
      // Three square columns with four dark bands each.
      for (final x in [20.6, 39.0, 57.6]) {
        box(x + 1.9, -29, 1, 29, const Color(0xff8a5850));
        wash(Rect.fromLTWH(x - 1.9, -30, 3.8, 30), _sunny, _plaster);
        for (final y in [-26.0, -18.6, -11.2, -3.2]) {
          box(x - 1.9, y, 3.8, 1.1, _band);
        }
      }
      c.restore();
    }
    wash(const Rect.fromLTWH(-60, -31.4, 120, 5), _sunny, _plaster);
    box(-60.8, -31.4, 121.6, .8, const Color(0xfffff3d8));

    // The entrance: a cream frame, a glass wall and a granite door case.
    box(-18.4, -27.6, 36.8, 27.6, _plaster);
    box(-18.4, -27.6, 36.8, .6, _sunny);
    box(-15.6, -24.6, 31.2, 24.6, const Color(0xff7c4f4b));
    wash(const Rect.fromLTWH(-13.4, -23, 26.8, 23), _glass, const Color(0xff0b2f3d));
    for (int j = -4; j <= 4; j++) {
      box(j * 3.1 - .2, -23, .4, 23, const Color(0xff8fa98f));
    }
    for (int j = 1; j < 7; j++) {
      box(-13.4, -23 + j * 3.3, 26.8, .35, const Color(0xff8fa98f));
    }
    for (final x in [-11.6, -5.4, 7.2]) {
      box(x, -22.4, 2.6, 2.6, window(x.toInt(), _glass).withAlpha(160));
    }
    glow(const Offset(0, -6), 16, _Landscape.gold);
    box(-8.4, -16.6, 16.8, 16.6, const Color(0xff5c3330));
    box(-6.2, -12.8, 12.4, 12.8, _sunny);
    for (int j = 0; j < 5; j++) {
      for (int k = 0; k < 5; k++) {
        box(-5.8 + j * 2.4, -12.4 + k * 2.5, 2, 2.1, j == 0 || j == 4 || k == 0 ? const Color(0xff7ea08f) : _Landscape.midnight);
      }
    }
    for (final x in [-10.6, 10.6]) {
      box(x - .9, -2, 1.8, 2, const Color(0xffa4553f));
      _cycad(x, -1.6, 4.6);
    }
    for (final x in [-29.0, 29.0, -48.0, 48.0]) {
      glow(Offset(x, -1), 9, _Landscape.gold);
    }
  }

  void _forecourt(double size, double landing, double lawn) {
    // Rough grey stone in a wide grid, a dark strip leading to the door.
    wash(Rect.fromLTWH(-edge, landing, 2 * edge, lawn - landing + 2), const Color(0xff8b7c80), const Color(0xff5f5a68));
    final depth = lawn - landing;
    for (int i = 1; i < 7; i++) {
      final y = landing + depth * i * i / 40;
      box(-edge, y, 2 * edge, .3, const Color(0x664c4654));
    }
    for (int i = -16; i <= 16; i++) {
      line(Offset(i * 12, landing), Offset(i * 19, lawn), const Color(0x554c4654), .35);
    }
    c.drawPath(Path()..addPolygon([Offset(-2, landing), Offset(2, landing), Offset(3.4, lawn), Offset(-3.4, lawn)], true),
        ink..color = const Color(0x99643f44));
    // Low granite walls run out from the steps, with bushes where they meet.
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.translate(0, landing);
      c.scale(side * size, size);
      c.drawPath(Path()..addPolygon(const [Offset(60, -4.4), Offset(124, .6), Offset(124, 6), Offset(60, 3)], true), ink..color = _granite1);
      line(const Offset(60, -4.4), const Offset(124, .6), const Color(0xffb27a6c), .9);
      c.drawPath(Path()..addPolygon(const [Offset(60, 1.2), Offset(108, 6.4), Offset(108, 9.6), Offset(60, 7.4)], true), ink..color = const Color(0xff66403f));
      line(const Offset(60, 1.2), const Offset(108, 6.4), const Color(0xffa06b61), .8);
      for (final (x, y, r) in [(66.0, 1.0, 5.0), (72.0, 3.4, 4.0), (61.0, 3.6, 3.4)]) {
        _canopy(x, y, r, const Color(0xff24493f), const Color(0xff7d9a52));
      }
      c.restore();
    }
    // Nine shallow steps bow out towards the lawn.
    for (int i = 8; i >= 0; i--) {
      final half = (57 + i * .9) * size, y = landing + (i + 1) * .82 * size;
      final step = Path()..moveTo(-half, y - .9)..lineTo(-half, y)
          ..quadraticBezierTo(0, y + (2 + i * .5) * size, half, y)..lineTo(half, y - .9)..close();
      c.drawPath(step, ink..color = Color.lerp(const Color(0xffb98476), const Color(0xff875a57), i / 8)!);
      c.drawPath(Path()..moveTo(-half, y - .25)..quadraticBezierTo(0, y - .25 + (2 + i * .5) * size, half, y - .25),
          Paint()..style = PaintingStyle.stroke..strokeWidth = .28..color = const Color(0xffe8bfa4));
    }
    // Four stone tables of clipped green.
    final spread = (halfWidth / 118).clamp(.56, 1.0);
    for (final x in [-96.0, -30.0, 38.0, 104.0]) {
      final at = Offset(x * spread, landing + depth * .66);
      oval(at + const Offset(0, 2.6), 8, 1.2, const Color(0x66332c3a));
      for (final dx in [-4.4, -.8, 2.8]) {
        box(at.dx + dx, at.dy, 1.6, 2.8, const Color(0xffc48f69));
      }
      c.drawPath(Path()..moveTo(at.dx - 8, at.dy - 1.8)..lineTo(at.dx + 8, at.dy - 1.8)
          ..lineTo(at.dx + 5.6, at.dy + .8)..lineTo(at.dx - 5.6, at.dy + .8)..close(), ink..color = const Color(0xffe2b48a));
      oval(at - const Offset(0, 1.8), 8, 1.1, _sunny);
      oval(at - const Offset(0, 2.2), 7, .95, const Color(0xff4e7b4c));
    }
  }

  void _lawnAndPalms(double lawn) {
    // The near side is a half-moon of grass, darker towards the viewer.
    wash(Rect.fromLTWH(-edge, lawn, 2 * edge, extra - lawn + 1), const Color(0xff5f9150), const Color(0xff153f3c));
    box(-edge, lawn, 2 * edge, .5, const Color(0xff9dbb6b));
    final deep = extra - lawn;
    for (int i = 0; i < 6; i++) {
      final y = lawn + deep * (.12 + i * .15);
      oval(Offset(60 * math.sin(i * 2.3), y), 78, 1.1 + i * .5, i.isEven ? const Color(0x1fd9e58a) : const Color(0x24123a38));
    }
    for (int i = 0; i < 170; i++) {
      final f = i * .618 % 1, x = halfWidth * 1.1 * math.sin(i * 4.1);
      final y = lawn + 1.5 + (deep - 2) * f, tall = .6 + 1.5 * f;
      line(Offset(x, y), Offset(x + .5 + .3 * math.sin(phase + i), y - tall), i % 3 == 0 ? const Color(0x88a9c86f) : const Color(0x66295c46), .28 + .2 * f);
      if (i % 9 == 0) oval(Offset(x, y - tall), .35 + .3 * f, .3 + .2 * f, const Color(0xffffe9a8));
    }
    // The pole stands at the far edge of the grass, as high as the dome's rim.
    final post = Offset(-7, lawn + .8);
    oval(post, 3.6, .8, const Color(0xff3f6a45));
    line(post, Offset(-7, -84 - extra * .02), const Color(0xffe4d3c8), .5);
    oval(Offset(-7, -84 - extra * .02), .55, .55, _sunny);

    // Royal palms in low brick beds, a conifer beside each group.
    final inset = (115 - halfWidth).clamp(-6.0, 42.0) * .96;
    for (final side in [-1.0, 1.0]) {
      final x = side * (112 - inset);
      c.drawPath(Path()..addPolygon([
        Offset(x - 17, lawn + 1), Offset(x + 17, lawn + 1), Offset(x + 19, lawn + 4), Offset(x - 19, lawn + 4),
      ], true), ink..color = const Color(0xff3e6b41));
      box(x - 19, lawn + 4, 38, 2.4, const Color(0xff9c5140));
      box(x - 19, lawn + 4, 38, .6, const Color(0xffd08a69));
      _conifer(x + side * -21, lawn + 2, 33);
      for (final (dx, height, bend) in [(-9.0, 78.0, .16), (1.0, 88.0, -.08), (10.0, 74.0, -.2)]) {
        _palm(x + dx * side, lawn, height + extra * .2, bend * side);
      }
    }
  }

  /// Layered like a Norfolk pine, with daylight between the tiers.
  void _conifer(double x, double y, double height) {
    box(x - .5, y - height, 1, height, const Color(0xff4b3a3f));
    for (int i = 0; i < 9; i++) {
      final f = i / 9, at = y - height + 2 + f * (height - 5), half = 1.2 + f * 7.2;
      for (final end in [-1.0, 1.0]) {
        c.drawPath(Path()..moveTo(x, at - 1)..quadraticBezierTo(x + end * half * .6, at + .2, x + end * half, at - .8)
            ..quadraticBezierTo(x + end * half * .5, at + 2, x, at + 1.4)..close(),
            ink..color = i.isEven ? const Color(0xff24504a) : const Color(0xff35675a));
      }
    }
  }

  void _palm(double x, double foot, double height, double bend) {
    c.save();
    c.translate(x, foot + 2);
    c.scale(height / 115);
    final lean = -18 * bend;
    // A slim, ringed trunk under a smooth green shaft.
    c.drawPath(Path()..moveTo(-3.4, 0)..cubicTo(-4.2, -30, lean * .4 - 2.4, -70, lean - 1.9, -98)
        ..lineTo(lean + 1.9, -98)..cubicTo(lean * .4 + 2.6, -70, 4.2, -30, 3.4, 0)..close(),
        Paint()..shader = ui.Gradient.linear(const Offset(-4, 0), const Offset(5, 0),
            const [Color(0xff9c8480), Color(0xff43394c)]));
    c.drawPath(Path()..moveTo(lean - 2, -97)..quadraticBezierTo(lean - 2.4, -106, lean - 1, -114)
        ..lineTo(lean + 1, -114)..quadraticBezierTo(lean + 2.4, -106, lean + 2, -97)..close(),
        ink..color = const Color(0xff5c8450));
    c.translate(lean, -113);
    c.rotate(.04 * math.sin(phase + bend));
    for (final side in [-1.0, 1.0]) {
      for (int j = 0; j < 5; j++) {
        c.save();
        c.scale(side, 1);
        c.rotate(-1.14 + j * .47 + .06 * side);
        final length = j.isEven ? 35.0 : 41.0;
        final leaf = Path()..moveTo(0, 0)..quadraticBezierTo(length * .5, -26, length, 7);
        for (int i = 17; i >= 1; i--) {
          final f = i / 18;
          final arch = math.sin(math.pi * f);
          final y = 7 * f - 9 * arch;
          leaf..lineTo(length * f + 2, y + 6.4 * arch)..lineTo(length * f - 1, y);
        }
        c.drawPath(leaf..close(), ink..color = const [Color(0xff24564c), Color(0xff143b42), Color(0xff3a6d4f)][j % 3]);
        c.drawPath(Path()..moveTo(0, 0)..quadraticBezierTo(length * .56, -20, length, 7),
            Paint()..style = PaintingStyle.stroke..strokeWidth = .7..color = const Color(0xff6b9060));
        c.restore();
      }
    }
    c.restore();
  }
}
