part of 'take_lite.dart';

extension _PilaniScene on _Landscape {
  void clockTower() {
    const face = Color(0xfff4cf99);
    const shade = Color(0xff987892);
    const recess = Color(0xff292545);
    const trim = Color(0xffffe6af);
    silhouette(-42, 30, .4, const Color(0xff484783));
    silhouette(-35, 26, 2, const Color(0xff272f61));
    for (final side in [-1.0, 1.0]) {
      _canopy(side * 79, -60, 18, const Color(0xff283054), const Color(0xff775576));
      _canopy(side * 126, -58, 13, const Color(0xff273451), const Color(0xff64516f));
    }
    // Lift the tower above the Rotunda and keep the original dial proportions.
    c.save();
    c.translate(0, -19);
    c.scale(.87, .87);
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, 1);
      for (final (x, y, width) in [(0.0, -56.0, 60.0), (60.0, -48.0, 82.0)]) {
        wash(Rect.fromLTWH(x, y, width, 36), face, shade);
        box(x, y, width + 1, 1.4, trim);
        box(x, y + 9, width, 2, shade);
        for (int i = 0; i < width / 5 - 1; i++) {
          final left = x + i * 5 + 2;
          box(left, y + 11, 3.8, 7, window(i + side.toInt(), recess));
          box(left, y + 13, 3.8, .6, recess);
        }
        box(x, y + 8, width + 2, 1.2, trim);
      }
      // Stepped wings with square vents and a projecting window hood.
      box(26, -57, 31, 9, face);
      box(26, -57, 32, 1, trim);
      for (int j = 0; j < 3; j++) {
        box(35 + j * 5, -52, 1.8, 1.8, shade);
      }
      box(27, -48, 32, 1.2, trim);
      box(27, -46.8, 30, .8, shade);
      box(14, -60, 13, 31, face);
      box(14, -60, 14, 1, trim);
      for (int j = 0; j < 5; j++) {
        box(20, -57 + j * 3, 3, 2, recess);
      }
      c.restore();
    }

    // Recessed triplet of windows below the dial, with a stepped belfry above.
    wash(const Rect.fromLTWH(-16, -117, 32, 83), face, const Color(0xffb89294));
    box(13, -117, 3, 83, shade);
    for (final x in [-4.6, 4.1]) {
      box(x, -109, .56, 44, const Color(0xff90475a));
    }
    box(-16, -117, 1.5, 83, trim);
    for (final x in [-3.0, 0.0, 3.0]) {
      for (int j = 0; j < 3; j++) {
        box(x - 1, -109 + j * 15, 2, 13, recess);
      }
    }
    box(-8, -66, 16, 3, shade);
    box(-8, -66, 16, 1.2, trim);
    for (int j = -2; j <= 2; j++) {
      box(j * 3 - 1, -61, 2, 7, recess);
    }
    // Shallow joints in the sandstone and a highlight on the window reveal.
    for (int i = 0; i < 13; i++) {
      final y = -112 + i * 4.65;
      for (final x in [-14.0, 5.0]) {
        box(x, y, 8.3, .23, const Color(0x45986f64));
      }
    }
    box(-5.1, -109, .48, 43, trim);
    for (final x in [-4.8, -1.8, 1.2, 4.2]) {
      box(x, -111, .6, 45, const Color(0xff8f4755));
    }
    for (final y in [-101.0, -85.0]) {
      for (final x in [-3.0, 0.0, 3.0]) {
        box(x - 1, y, 2, 5, face);
      }
    }
    box(-16, -131, 32, 16, face);
    box(-13, -135, 26, 6, face);
    box(-17, -116, 34, 2, shade);
    box(-14, -135, 28, 1, trim);
    oval(const Offset(0, -144), 7.4, 5, face);
    box(-8, -144, 16, 9, face);
    c.drawPath(Path()..moveTo(-9, -143)..lineTo(0, -147)..lineTo(9, -143)
        ..lineTo(9, -141)..lineTo(0, -145)..lineTo(-9, -141)..close(), ink..color = shade);
    oval(const Offset(0, -142), 3, 3, recess);
    box(-3, -142, 6, 7, recess);
    for (final x in [-1.2, 1.2]) {
      box(x, -144, .42, 8.5, shade);
    }
    box(-3, -140.6, 6, .4, shade);
    box(-3, -137.8, 6, .4, shade);
    box(-.38, -152, .76, 5, trim);
    glow(const Offset(0, -151), 7, _Landscape.gold);
    oval(const Offset(0, -151), 1, 1, _Landscape.gold);
    const dial = Offset(0, -124);
    glow(dial, 24, _Landscape.gold);
    oval(dial, 9.2, 9.2, shade);
    oval(dial, 8.8, 8.8, trim);
    oval(dial, 8.3, 8.3, const Color(0xff803649));
    c.drawCircle(dial, 7.4, Paint()..shader = ui.Gradient.radial(
        dial, 7.4, const [Color(0xfffff8de), trim, Color(0xffd79972)], const [0, .84, 1]));
    for (int i = 0; i < 60; i++) {
      if (i % 5 == 0) continue;
      final a = math.pi * i / 30;
      line(dial + Offset.fromDirection(a, 6.62), dial + Offset.fromDirection(a, 7), recess, .21);
    }
    for (int i = 0; i < 12; i++) {
      final a = math.pi * i / 6;
      line(dial + Offset.fromDirection(a, 5.6), dial + Offset.fromDirection(a, 7), recess, .7);
    }
    for (final hand in [true, false]) {
      final turns = (1 - settle) * 2 + minute;
      final angle = -.5 * math.pi + math.pi * 2 * (hand ? turns : (8 + turns) / 12);
      line(dial, dial + Offset.fromDirection(angle, hand ? 5.5 : 4), _Landscape.midnight, 1.1);
    }
    oval(dial, 1, 1, _Landscape.midnight);
    oval(dial, .45, .45, _Landscape.gold);
    for (final x in [-4.0, -1.0, 2.0]) {
      for (final y in [-107.0, -104.0, -92.0, -89.0, -77.0, -74.0, -71.0]) {
        box(x, y, 2, .32, shade);
      }
    }
    box(-23, -48, 46, 16, face);
    box(-24, -49, 48, 1.5, trim);
    box(-14, -43, 28, 10, recess);
    for (int i = -2; i <= 2; i++) {
      box(i * 5.0 - 2, -42, 4, 7, window(i + 4, recess));
    }
    for (final x in [-17.0, 17.0]) {
      _canopy(x, -38, 4.5, const Color(0xff4c3e4b), const Color(0xffaa5d66));
    }
    c.restore();
    scenery(Campus.pilani, (view) => view._rotunda());
  }

  void _rotunda() {
    const trim = Color(0xffffe6af);
    const arch = Color(0xff392b49);
    const stone = Color(0xffce895e);
    const paving = Color(0xff9b6063);
    const border = Color(0xffedb68b);
    const floor = Color(0xff735267);
    wash(Rect.fromLTWH(-edge, -34, edge * 2, 35 + extra), paving, arch);
    // Each successive bay is a little closer. The cornice rises and the
    // feet of the arches drop away from the centre of the far wall.
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, 1);
      for (int j = 0; j < 13; j++) {
        final x = j * 11.0 + j * j * .27;
        final width = 11.27 + j * .54;
        final top = -50 - j * j * .085;
        final height = 20 + j * j * .16;
        wash(Rect.fromLTWH(x - .4, top, width + .8, height), stone, border);
        box(x - .4, top, width + .8, 1.1, trim);
        for (int k = 0; k < 4; k++) {
          box(x + k * width / 4, top + 1, 1.8, 1.4, floor);
        }
        if (j == 0) continue;
        final centre = x + width * .5;
        box(centre - width * .3, top + 4, width * .6, height - 4, trim);
        if (j == 9) {
          wash(Rect.fromLTWH(centre - width * .24, top + 5.2, width * .48, height - 5.2),
              const Color(0xffa86450), floor);
          continue;
        }
        // Scalloped niches around the Rotunda, seen from the stage.
        for (int k = 0; k < 7; k++) {
          final a = math.pi * k / 6;
          oval(Offset(centre + width * .144 * math.cos(a), top + 9.5 - 2.5 * math.sin(a)),
              width * .053, 1.12, arch);
        }
        oval(Offset(centre, top + 9.5), width * .16, 2.95, arch);
        box(centre - width * .195, top + 9.5, width * .39, height - 9.5, arch);
        box(centre - width * .18, top + 10, 1, height - 10, floor);
        glow(Offset(centre, top + height - 2.5), 5, const Color(0xffed995d));
        final hedge = top + height;
        for (int k = 0; k < 6; k++) {
          oval(Offset(centre - width / 2 + k * width / 5, hedge),
              width * .16, 1.9 + 1.25 * math.sin(j * 4 + k + side), const Color(0xff2c4049));
        }
      }
      // Bougainvillea rises behind the outer entrances.
      _canopy(151, -45, 13, const Color(0xff40304d), const Color(0xffed7790));
      _canopy(165, -33, 17, const Color(0xff26324b), const Color(0xffb55371));
      for (int j = 0; 202 + j * 29 < halfWidth + 32; j++) {
        final x = 207.0 + j * 29;
        _canopy(x, -43 + 18 * math.sin(j * 4 + side), 31 + 7 * math.cos(j*4), const Color(0xff1a284d), floor);
        _canopy(x + 12, -13, 26, _Landscape.midnight, const Color(0xff334066));
      }
      c.restore();
    }
    const centre = Offset(0, -40);
    // Pale carved relief, with a projecting half-ring above the rosette.
    oval(centre + const Offset(.4, .58), 7.1, 7.1, const Color(0xffa65e54));
    c.drawArc(Rect.fromCircle(center: centre, radius: 7.3), math.pi, math.pi, false,
        Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = trim);
    oval(centre, 6.8, 6.8, trim);
    oval(centre, 6.1, 6.1, stone);
    for (int i = 0; i < 12; i++) {
      final at = centre + Offset.fromDirection(i * math.pi / 6, 4.5);
      oval(at, 1.35, 1.35, trim);
    }
    oval(centre, 4.6, 4.6, border);
    for (int i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final tip = centre + Offset.fromDirection(a, 4.2);
      final l = centre + Offset.fromDirection(a - .63, 2.5);
      final r = centre + Offset.fromDirection(a + .63, 2.5);
      c.drawPath(Path()..moveTo(centre.dx, centre.dy)..quadraticBezierTo(l.dx, l.dy, tip.dx, tip.dy)
          ..quadraticBezierTo(r.dx, r.dy, centre.dx, centre.dy), ink..color = trim);
    }
    oval(centre, 1.1, 1.1, stone);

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
              .85, .76, j.isEven ? const Color(0xffe37092) : const Color(0xff8a4a79));
        }
      }
      c.restore();
    }
  }

  void _rotundaFloor() {
    const rose = Color(0xffac6b6a), sand = Color(0xffe1ad88), slate = Color(0xff524764);
    c.save();
    c.translate(0, -29);
    c.scale(1 + .12 * pan, 1 + extra / 29);
    // From the tower the paving resolves into two concentric stars, with
    // a narrow planted ring and three short flights up to the inner one.
    c.translate(0, 17);
    c.scale(1, .131);
    oval(Offset.zero, 129, 129, sand);
    oval(Offset.zero, 124, 124, rose);
    final band = Paint()..style = PaintingStyle.stroke..color = slate;
    void star(double radius, double valley, double width) {
      final corners = List<Offset>.generate(24, (i) => Offset.fromDirection(
          i * math.pi / 12, i.isEven ? radius : valley));
      c.drawPath(Path()..addPolygon(corners, true), band..strokeWidth = width);
    }
    star(118, 93, 3.5);
    star(91, 71, 3.5);
    for (int i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      line(Offset.fromDirection(a, 91), Offset.fromDirection(a + math.pi / 12, 93), slate, 3.5);
      line(Offset.fromDirection(a, 91), Offset.fromDirection(a - math.pi / 12, 93), slate, 3.5);
    }
    oval(Offset.zero, 67, 67, const Color(0xff254638));
    oval(Offset.zero, 62, 62, const Color(0xff688049));
    for (int i = 0; i < 3; i++) {
      for (int j = 0; j < 4; j++) {
        c.drawArc(Rect.fromCircle(center: Offset.zero, radius: 59 + j * 2.2),
            i * 2 * math.pi / 3 - .28, .56, false, band..strokeWidth = 2..color = sand);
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
          ink..color = i.isEven ? const Color(0xff984d58) : slate);
    }
    oval(Offset.zero, 5, 5, sand);
    c.restore();
  }
}
