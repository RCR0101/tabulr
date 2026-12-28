part of 'take_lite.dart';

extension _HyderabadScene on _Landscape {
  // From the lily pond, the hedge walk leads to the terrace on the left.
  void rockGarden() {
    _gardenWindows();
    scenery(Campus.hyderabad, (view) => view._terrace());
    _gardenForeground();
  }

  void _gardenWindows() {
    const pine = Color(0xff12273d);
    silhouette(-107, 15, 2, const Color(0xff844e79));
    silhouette(-98, 14, 1, const Color(0xff583f68));
    for (int bay = -3; bay <= 3; bay++) {
      final x = bay * 57.0 - 28;
      final y = -104.0 + bay.abs() * 3;
      box(x, y, 57, 28, const Color(0xff925664));
      box(x + 17, y - 5, 22, 6, const Color(0xffb8615e));
      box(x + 15, y - 2, 26, 2, const Color(0xffed9d86));
      for (int j = 0; j < 7; j++) {
        final left = x + 2 + j * 8;
        box(left, y + 4, 5, 15, const Color(0xff472e51));
        for (int row = 0; row < 2; row++) {
          box(left, y + 4 + row * 7, 5, 4, window(j + row * 9 + bay, pine));
        }
      }
      box(x, y, 57, 2, const Color(0xffe5a896));
    }
  }

  void _terrace() {
    const pine = Color(0xff12273d), forest = Color(0xff19444a), leaf = Color(0xff447861);
    box(-200, -102, 400, 24, const Color(0x493e264e));
    _granite(6, -98, 11, 9, -.38);
    _granite(20, -101, 10, 10, .14);
    _granite(33, -97, 9, 8, .45);
    for (int j = 0; j * 24 < halfWidth + 36; j++) {
      for (final side in [-1.0, 1.0]) {
        final x = side * (10 + j * 24);
        _canopy(x, -80 + 6 * math.sin(x), 17 + 5 * math.cos(x * .24), pine, forest);
      }
    }
    wash(Rect.fromLTWH(-edge, -78, edge * 2, 79 + extra), leaf, pine);
    for (int j = -6; j <= 6; j++) {
      final x = j * 17.0;
      oval(Offset(x + 5, -76), 18, 3, const Color(0x4112273d));
      _canopy(x, -82 + 3 * math.sin(j), 12, forest, const Color(0xff376760));
    }
    final terrace = -math.min(83.0, halfWidth * .76);
    c.save();
    c.translate(terrace, -76);
    c.scale((-terrace / 83).clamp(.73, 1.0));
    _granite(-11, -13, 17, 15, -.18);
    _granite(5, -16, 9, 18, .06);
    _granite(17, -18, 7, 19, -.21);
    _granite(17, -32, 6, 5, -.31);
    _granite(-16, -3, 7, 5, .12);
    _canopy(-31, -22, 14, forest, leaf);
    _canopy(27, -11, 12, forest, leaf);
    oval(const Offset(0, 4), 25, 3, pine);
    oval(const Offset(1, 11), 28, 5.5, const Color(0x7012273d));
    oval(const Offset(0, 8), 26, 6, const Color(0xff57485b));
    oval(const Offset(0, 6), 26, 6, const Color(0xffc39782));
    oval(const Offset(0, 5), 20, 4.8, forest);
    oval(const Offset(0, 3), 20, 4.3, const Color(0xff82a465));
    oval(const Offset(0, 3), 13, 2.4, const Color(0xff325345));
    for (int i = 0; i < 36; i++) {
      final a = i * math.pi / 18;
      oval(Offset(17 * math.cos(a), 2 + 3.4 * math.sin(a)), 2.1,
          1.36 + .43 * math.cos(i * 4), const Color(0xff759a57));
    }
    _cycad(0, 3, 7);
    for (int i = 0; i < 4; i++) {
      box(8 - .65 * i, 11 + i * 1.2, 11 + 1.1 * i, .73, const Color(0xffebba9a));
    }
    c.restore();
    for (int i = 0; i < 3; i++) {
      final y = -73.0 + i * 1.9;
      c.drawPath(Path()..moveTo(-edge, y + 22)..quadraticBezierTo(-177, y, -108, y),
          Paint()..style = PaintingStyle.stroke..strokeWidth = 1.25..color = const Color(0xffac8680));
    }
    for (final (x, y, r) in [
      (-177.0, -83.0, 35.0), (-125.0, -72.0, 19.0), (97.0, -79.0, 25.0),
      (135.0, -98.0, 32.0), (193.0, -84.0, 34.0),
    ]) {
      oval(Offset(x + 8, -52), r * .91, r * .13, const Color(0x55162837));
      line(Offset(x + 3, -52), Offset(x, y), _Landscape.midnight, 3);
      line(Offset(x + 2, -65), Offset(x - 11, y), _Landscape.midnight, 1.5);
      _canopy(x, y, r, pine, leaf);
      _canopy(x + r * .7, y + 5, r * .67, forest, leaf);
    }
    for (int j = 0; j < 6; j++) {
      _canopy(127 + j * 25, -36 + 6 * math.sin(j), 14 + j * 1.6, forest, leaf);
    }
    oval(const Offset(-5, -57), 58, 9, const Color(0x5012273d));
    for (int i = 0; i < 55; i++) {
      final x = 122 * math.sin(i * 7.4);
      final y = -76 + (i * 7.91 % 36);
      oval(Offset(x, y), 1 + i % 6, .41, const Color(0x228db668));
    }
    // The photo looks along this path. Seen from the pond it recedes
    // diagonally from the left edge of the lawn to the terrace steps.
    Offset walk(double t, double side) => Offset(
        terrace * .84 - 98 * t * t, -76 + 15 * (-terrace / 83).clamp(.73, 1.0) + 24 * t + side * (1 + t * 2.2));
    for (int i = 0; i < 22; i++) {
      final t = i / 22, next = (i + .93) / 22;
      c.drawPath(Path()..addPolygon([walk(t, -1), walk(next, -1), walk(next, 1), walk(t, 1)], true),
          ink..color = const Color(0xffb89289));
    }
    for (final side in [-1.0, 1.0]) {
      for (int i = 0; i <= 36; i++) {
        final t = i / 36, at = walk(t, side * 1.45);
        final r = 1.4 + t * 2.8;
        oval(at, r, r * .58, const Color(0xff223f36));
        oval(at - Offset(0, r * .47), r, r * .48, const Color(0xff688443));
        oval(at - Offset(.2, r * .72), r * .86, r * .22, const Color(0xffb1b957));
      }
    }
  }

  void _gardenForeground() {
    const forest = Color(0xff19444a), leaf = Color(0xff447861);
    c.save();
    c.scale((halfWidth / 94).clamp(.80, 1.0), 1);
    _rockery();
    c.restore();
    _granite(-81, -43, 7, 3, -.18);
    _granite(-37, -42, 4, 2, -.25);
    final bed = math.min(90.0, halfWidth - 10);
    oval(Offset(bed, -44), 16, 3.6, forest);
    _granite(bed + 4, -49, 9, 6, .25);
    _granite(bed, -45, 6, 3, -.08);
    _canopy(bed - 6, -52, 10, forest, leaf);
    for (int i = 0; i < 13; i++) {
      oval(Offset(bed - 6 + 8 * math.sin(i * 9), -54 + 4 * math.cos(i * 4)),
          .76, .6, i.isEven ? _Landscape.gold : const Color(0xffbd9952));
    }
    for (final side in [-1.0, 1.0]) {
      final x = side * math.min(109.0, halfWidth - 3);
      final bulb = Offset(x - side * 4, -67);
      line(Offset(x, -46), Offset(x, -65), _Landscape.midnight, .92);
      line(Offset(x, -65), bulb, _Landscape.midnight, 1.1);
      glow(bulb, 9, _Landscape.gold);
      oval(bulb, 1.86, .55, const Color(0xfffff4cf));
      oval(Offset(x, -46), 12, 2.3, const Color(0x307fd97d));
    }
    _lilyPond();
    for (int i = 0; i < 24; i++) {
      final x = math.sin(i * 71.1) * 135 + 9 * math.sin(phase + i);
      final y = -20 - (i * 17.4 % 78) - 8 * math.cos(phase + i * 3);
      final radius = .72 + .43 * math.sin(phase * 2 + i * 34);
      glow(Offset(x, y), 6 * radius, _Landscape.gold);
      oval(Offset(x, y), radius, radius, _Landscape.gold);
    }
  }

  void _cycad(double x, double y, double size) {
    line(Offset(x, y), Offset(x, y - size * .5), _Landscape.midnight, size * .22);
    for (int i = -4; i <= 4; i++) {
      final tip = Offset(x + i * size * .25, y - size * (1.4 - i * i * .06));
      c.drawPath(Path()..moveTo(x, y - size * .4)
          ..quadraticBezierTo(x + i * size * .09, y - size * 1.3, tip.dx, tip.dy)
          ..lineTo(x, y - size * .32)..close(),
          ink..color = i.isEven ? const Color(0xff25605a) : const Color(0xff699561));
    }
  }

  void _rockery() {
    const forest = Color(0xff19444a), leaf = Color(0xff72945b);
    final channel = Path()..moveTo(-43, -72)..cubicTo(-51, -71, -57, -55, -46, -52)
        ..quadraticBezierTo(-31, -47, -10, -51)..lineTo(-4, -53)
        ..quadraticBezierTo(61, -51, 47, -60)..lineTo(26, -72)..close();
    c.drawPath(channel, Paint()..style = PaintingStyle.stroke
        ..strokeWidth = 1.2..color = const Color(0xff998d81));
    c.drawPath(channel, ink..color = const Color(0xff102638));
    for (int i = 0; i < 23; i++) {
      final x = -44.0 + i * 4;
      oval(Offset(x, -53.5 + 1.5 * math.sin(i + phase) - x * .036),
          1 + .7 * math.cos(i), .19, const Color(0xaa85cebf));
    }
    // Three staggered rows turn the corner toward the circular terrace.
    for (int row = 0; row < 3; row++) {
      for (int j = -9; j <= 25; j++) {
        final x = -55 + math.max(0, j) * 4.1 + row * .81 + .53 * math.sin(j * 9 + row)
            + math.min(j, 0) * math.min(j, 0) * .12;
        final y = -49 + row * 1.35 + math.min(0, j) * 1.96 - .0014 * (x + 32) * (x + 32);
        c.save();
        c.translate(x, y);
        c.rotate((j < 0 ? 1.86 : -.002 * (x + 32)) + .09 * math.sin(j * 7 + row));
        box(-1.5, -.47, j < 0 ? 1.56 : 3.1, j < 0 ? .72 : .97,
            j.isEven ? const Color(0xffad9689) : const Color(0xffc8aa8d));
        c.restore();
      }
    }
    _granite(-49, -54, 3, 2, -.12);
    _canopy(2, -88, 11, forest, leaf);
    _canopy(-14, -86, 8, forest, leaf);
    _granite(-17, -73, 24, 14, -.24);
    _granite(10, -72, 20, 13, .15);
    _canopy(-29, -84, 11, forest, leaf);
    line(const Offset(17, -69), const Offset(13, -90), _Landscape.midnight, 2.1);
    line(const Offset(16, -79), const Offset(23, -91), _Landscape.midnight, 1.35);
    _canopy(17, -90, 14, const Color(0xff123442), forest);
    _canopy(7, -91, 9, forest, const Color(0xff50765e));
    _canopy(32, -74, 10, forest, leaf);
    for (int row = 0; row < 4; row++) {
      final count = 6 + row * 3;
      for (int j = 0; j < count; j++) {
        final seed = j * 43.1 + row * 17.9;
        final x = (j - (count - 1) / 2) * (9 - row) - 3 + math.sin(seed) * 1.5;
        final y = -78 + row * 6.25 + 1.26 * math.sin(seed * .71) - x * .047;
        final size = 7.4 - row * 1.17 + math.sin(seed * 3) - x * .033;
        _granite(x, y, size, size * (.8 + .21 * math.cos(seed)), math.sin(seed * .29) * .6);
      }
    }
    for (final (x, y, r) in [(-15.0, -82.0, 5.0), (-21.0, -70.0, 8.0),
        (6.0, -74.0, 5.0), (-28.0, -56.0, 6.0)]) {
      _canopy(x - r * .6, y - 2, r * .7, forest, leaf);
      _canopy(x + r * .45, y - 2, r * .54, const Color(0xff375f51), leaf);
      oval(Offset(x, y + 2), r + 1, 1.9, const Color(0x772f253f));
      box(x - r, y, 2 * r, 3, const Color(0xff493c50));
      for (int i = 0; i < 8; i++) {
        box(x - r + i % 4 * r * .5 + (i ~/ 4) * .55, y + (i ~/ 4) * 1.55,
            r * .44, 1.13, i.isOdd ? const Color(0xff68566c) : const Color(0xff866b75));
      }
    }
    for (int i = 0; i < 10; i++) {
      _granite(7 + i * 3.6, -56.8 - .9 * math.sin(i * 5), 2.5, 1.9, .48 * math.cos(i));
    }
    _canopy(-38, -65, 6, forest, leaf);
    _canopy(24, -74, 7, forest, leaf);
    _cycad(-5, -82, 8);
    _cycad(6, -74, 6);
    _cycad(47, -54, 4);
    _cycad(51, -55, 3);
  }

  void _lilyPond() {
    c.save();
    c.translate(9 * pan, 0);
    c.scale(1 + .09 * pan, 1);
    c.save();
    c.translate(0, -39);
    final depth = 1 + extra / 42;
    c.scale(1, depth);
    c.translate(0, 39);
    const centre = Offset(0, -14);
    oval(centre, 148, 25, const Color(0xffad8d90));
    oval(centre, 147, 24, _Landscape.midnight);
    c.drawOval(const Rect.fromLTWH(-146, -36, 292, 46), Paint()
        ..shader = ui.Gradient.linear(const Offset(0, -36), const Offset(0, 10),
          const [Color(0xff795574), Color(0xff294361), Color(0xff0c243f)], const [0, .47, 1]));
    c.restore();
    double waterY(double y) => (y + 39) * depth - 39;
    for (int i = 0; i < 43; i++) {
      final x = 5 + 2.1 * math.sin(i * 1.7 + phase) - i * .06;
      final y = waterY(-10 + i * .41);
      oval(Offset(x, y), 2 + i * .11, .33, const Color(0x90101830));
    }
    for (int i = 0; i < 49; i++) {
      final at = Offset(103 * math.sin(i * 4.4) + 2 * math.sin(phase + i),
          waterY(-28 + (i * 17.3 % 29)));
      oval(at, 1 + i % 6, .32, const Color(0x7382e8eb));
    }
    for (int i = 0; i < 3; i++) {
      final f = (elapsed * 12 + i / 3) % 1;
      c.drawOval(Rect.fromCenter(center: Offset(-48, waterY(-14)), width: f * 59, height: f * (10 + extra * .06)),
          Paint()..style = PaintingStyle.stroke..strokeWidth = .54
          ..color = const Color(0xffcfc7ff).withValues(alpha: .74 * (1 - f)));
    }
    for (int i = 0; i < 48; i++) {
      final a = i * 2.4;
      final ring = .72 + .28 * math.cos(i * 1.68);
      final x = 122 * ring * math.cos(a), y = -13 + 18 * ring * math.sin(a);
      if (x.abs() > halfWidth + 32) continue;
      for (int j = 0; j < 7; j++) {
        final dx = x + 13 * math.cos(j * 4 + a) + math.cos(phase + i);
        final dy = waterY(y + 3.8 * math.sin(j * 8 + i));
        final r = 1.1 + (j * 1.7 % 2.35);
        final colour = const [Color(0xff1b5556), Color(0xff388278), Color(0xff7ba46f)][(i+j)%3];
        oval(Offset(dx, dy + .46), r, r * .38, const Color(0xff172943));
        c.drawArc(Rect.fromCenter(center: Offset(dx, dy), width: 2 * r, height: .83 * r),
            j * 2.1, math.pi * 1.83, true, ink..color = colour);
        if (j == 1 && i % 5 == 0) _lotus(dx, dy);
      }
    }
    for (final x in [-61.0, 38.0, 68.0, -27.0]) {
      final y = waterY(-5 + 4 * math.sin(x));
      oval(Offset(x, y), 5, 1.8, const Color(0xff286963));
      oval(Offset(x + 6, y + .5), 3.6, 1.4, const Color(0xff488579));
      _lotus(x, y);
    }
    c.translate(0, extra * 25 / 42);
    c.save();
    c.scale(1, 1 + extra / 100);
    oval(const Offset(4, -12), 29, 7, _Landscape.midnight);
    oval(const Offset(4, -14), 28, 6, const Color(0xff315e51));
    oval(const Offset(4, -15), 24, 4, const Color(0xff589050));
    oval(const Offset(13, -14), 10, 1.5, const Color(0xff214c42));
    for (int i = 0; i < 40; i++) {
      final a = i * math.pi / 20;
      final at = Offset(4 + 25 * math.cos(a), -14 + 4.4 * math.sin(a));
      oval(at, 2.4, 1.45 + .5 * math.cos(7 * i), const Color(0xff295447));
      oval(at - const Offset(.5, 1), 1.2, .69, const Color(0xff72a362));
    }
    c.restore();
    c.translate(6, -14 - extra * .14);
    c.scale(.86, .85 + extra / 435);
    c.drawPath(Path()..moveTo(-2, 0)..quadraticBezierTo(0, -25, 4, -48)
        ..lineTo(6, -48)..quadraticBezierTo(3, -24, 2, 0)..close(), ink..color = _Landscape.midnight);
    c.translate(5, -48);
    c.rotate(.045 * math.sin(phase));
    for (int i = 0; i < 14; i++) {
      c.save();
      c.scale(i.isEven ? 1 : -1, 1);
      c.rotate(-1.14 + (i ~/ 2) * .4 + .08 * math.sin(i + phase));
      final length = 24 + 5 * math.sin(i * 5.2);
      final colour = i % 3 == 0 ? const Color(0xff145657) : _Landscape.midnight;
      final frond = Path()..moveTo(0, 0)..quadraticBezierTo(length * .64, -18, length, 6);
      for (int j = 12; j >= 1; j--) {
        final f = j / 13;
        final y = 6 * f - 25 * f * (1 - f);
        frond..lineTo(length * f + 1.2, y + 4 * math.sin(f * math.pi))..lineTo(length * f - .4, y);
      }
      c.drawPath(frond..close(), ink..color = colour);
      c.restore();
    }
    c.restore();
  }

  void _lotus(double x, double y) {
    glow(Offset(x, y - 1), 5, const Color(0xffff9b93));
    for (int k = -2; k <= 2; k++) {
      final base = Offset(x, y);
      final tip = Offset(x + k * 1.45, y - 4 + k.abs() * 1.1);
      c.drawPath(Path()..moveTo(base.dx, base.dy)
          ..quadraticBezierTo(tip.dx - 1.3, y - 1.6, tip.dx, tip.dy)
          ..quadraticBezierTo(tip.dx + 1.3, y - 1, base.dx, base.dy),
          ink..color = k.isEven ? const Color(0xfff78da5) : const Color(0xffffcebb));
    }
    oval(Offset(x, y - .7), .93, .64, _Landscape.gold);
  }
}
