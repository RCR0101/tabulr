part of 'take_lite.dart';

extension _HyderabadScene on _Landscape {
  // Across the lily pond, as in the campus tour. The round garden fills the gap
  // between the split rock face behind it and the planted mound to its right.
  double get _narrow => (halfWidth / 94).clamp(.80, 1.0);

  /// Where the mound stands, right of centre to leave the gap in view. Sizes
  /// and places are measured in docs/take-lite-landmarks.md: a degree of the
  /// view from the pond is 2.7 units.
  static const _moundX = 20.0;
  /// The whole island has to fit on a phone.
  double get _islandSize => (halfWidth / 80).clamp(.62, 1.0);
  double get _islandX => math.min(41.0, (halfWidth - 9) / 1.09 - 4 - 40 * _islandSize);
  double get _terraceX => -math.min(45.0, halfWidth * .62);
  double get _outcropX => _terraceX - 11 * _narrow;
  static const _outcropFoot = -78.0;

  void rockGarden() {
    _gardenWindows();
    scenery(Campus.hyderabad, (view) => view
      .._terrace()
      .._gardenForeground()
      .._pond());
    _gardenLife();
  }

  void _gardenWindows() {
    const pine = Color(0xff12273d);
    silhouette(-107, 15, 2, const Color(0xff844e79));
    silhouette(-98, 14, 1, const Color(0xff583f68));
    for (int bay = -3; bay <= 3; bay++) {
      final x = bay * 57.0 - 28;
      final y = -105.0 + bay.abs() * 2;
      wash(Rect.fromLTWH(x, y, 57.5, 30), const Color(0xffb79a9b), const Color(0xff77627a));
      box(x + 14, y - 3, 25, 3.2, const Color(0xffa98f95));
      for (final (inset, up, colour) in [
        (15.0, 6.0, Color(0xffa54f45)), (17.0, 8.0, Color(0xffc4685a)),
      ]) {
        box(x + inset, y - up, 53 - 2 * inset, 2.6, colour);
        box(x + inset - 1, y - up, 55 - 2 * inset, .8, const Color(0xffe39a80));
      }
      for (int j = 0; j < 9; j++) {
        for (int row = 0; row < 2; row++) {
          box(x + 3 + j * 6, y + 4 + row * 7, 3, 3.6, window(j + row * 9 + bay, pine));
        }
      }
      box(x, y, 57.5, 1.4, const Color(0xffdcc0b4));
    }
  }

  void _terrace() {
    const pine = Color(0xff12273d), forest = Color(0xff19444a), leaf = Color(0xff447861);
    box(-200, -102, 400, 24, const Color(0x493e264e));
    // The hill's own boulders are the highest point, one of them perched.
    for (final (x, y, rx, ry, tilt) in [
      (40.0, -104.0, 12.0, 7.0, .1), (35.0, -112.0, 6.0, 5.0, -.25),
      (56.0, -105.0, 9.0, 10.0, .25), (70.0, -102.0, 9.0, 8.0, .55),
    ]) {
      _granite(x * _narrow, y, rx, ry, tilt);
    }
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
    final terrace = _terraceX;
    final size = _narrow;
    _canopy(_outcropX - 12 * size, _outcropFoot - 24, 13 * size, pine, forest);
    _canopy(_outcropX + 14 * size, _outcropFoot - 23, 12 * size, pine, forest);
    _outcrop();
    _canopy(_outcropX - 34 * size, -82, 14 * size, forest, leaf);
    _canopy(terrace + 27 * size, -84, 13 * size, forest, leaf);
    oval(Offset(_outcropX, _outcropFoot + 5), 40 * size, 4, const Color(0xff4d7d5c));
    c.save();
    c.translate(terrace, -73);
    c.scale(size * .68);
    oval(const Offset(1, 9), 28, 5, const Color(0x7012273d));
    oval(const Offset(0, 5), 26, 6.4, const Color(0xff57485b));
    oval(const Offset(0, 3), 26, 6.4, const Color(0xffc39782));
    oval(const Offset(0, 2), 17, 4.6, forest);
    oval(const Offset(0, 0), 17, 4.3, const Color(0xff82a465));
    oval(const Offset(0, .2), 11.4, 2.5, const Color(0xff325345));
    for (int i = 0; i < 36; i++) {
      final a = i * math.pi / 18;
      oval(Offset(14.6 * math.cos(a), -.8 + 3.4 * math.sin(a)), 1.9,
          1.36 + .43 * math.cos(i * 4), const Color(0xff759a57));
    }
    _cycad(0, .4, 7);
    for (int i = 0; i < 4; i++) {
      box(8 - .65 * i, 8.6 + i * 1.3, 12 + 1.1 * i, .9, const Color(0xffebba9a));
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
    for (int i = 0; i < 9; i++) {
      final x = 128 * math.sin(i * 5.3), y = -68 + (i * 11.3 % 24);
      oval(Offset(x, y), 13 + i % 4 * 3, 1.5, const Color(0x2ec9a06c));
    }
    // A paved walk between two hedges comes up from the road on the left.
    final gate = Offset(terrace - 16 * size, -71);
    Offset walk(double t, double side) => Offset(
        gate.dx - 112 * t, gate.dy + 22 * t - 3 * math.sin(t * math.pi) + side * (.8 + t * 2.2));
    for (int i = 0; i < 24; i++) {
      final t = i / 24, next = (i + .93) / 24;
      c.drawPath(Path()..addPolygon([walk(t, -1), walk(next, -1), walk(next, 1), walk(t, 1)], true),
          ink..color = const Color(0xffbfa39b));
    }
    for (final side in [-1.0, 1.0]) {
      for (int i = 0; i <= 44; i++) {
        final t = i / 44, at = walk(t, side * 1.5), r = 1.1 + t * 2.5;
        oval(at, r, r * .6, const Color(0xff223f36));
        oval(at - Offset(0, r * .5), r, r * .5, const Color(0xff688443));
        oval(at - Offset(.2, r * .8), r * .84, r * .22, const Color(0xffb1b957));
      }
    }
    // Stepping stones climb beside the moat to the terrace steps.
    final steps = Offset(terrace + 9 * size, -63.6);
    final corner = Offset((_moundX - 65) * size, -50);
    for (int i = 0; i < 13; i++) {
      final t = i / 13;
      final at = Offset.lerp(corner, steps, t)! + Offset(-2.6 * math.sin(t * math.pi), 0);
      for (int j = -1; j <= 1; j++) {
        _flagstone(at.dx + j * (2.9 - t * 1.4), at.dy + .3 * math.sin(i * 5 + j), 1.3 - t * .6, i * 3 + j);
      }
    }
  }

  /// The split rock, traced from a front view. Points are that photograph's
  /// pixels, 1,156 across with the foot at 700.
  void _outcrop() {
    c.save();
    c.translate(_outcropX, _outcropFoot);
    c.scale(.0433 * _narrow, .0415 * _narrow);
    c.translate(-578, -700);
    void rock(List<double> xy, Color top, Color foot, {List<double> lit = const [], List<double> dim = const []}) {
      Path shape(List<double> p) => Path()
        ..addPolygon([for (int i = 0; i < p.length; i += 2) Offset(p[i], p[i + 1])], true);
      final path = shape(xy), bounds = path.getBounds();
      c.drawPath(path, Paint()..shader = ui.Gradient.linear(bounds.topCenter, bounds.bottomCenter, [top, foot]));
      // Rounds the corners off, as weather has.
      c.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round..strokeWidth = 16
          ..shader = ui.Gradient.linear(bounds.topCenter, bounds.bottomCenter, [top, foot]));
      if (dim.isNotEmpty) c.drawPath(shape(dim), ink..color = const Color(0x553f3350));
      if (lit.isNotEmpty) c.drawPath(shape(lit), ink..color = const Color(0xb8f3d3b0));
    }

    const sun = Color(0xffd8b49a), stone = Color(0xffa98a80), deep = Color(0xff4a3d50), mid = Color(0xff7d6872);
    // The clefts show between the blocks.
    rock([120, 690, 160, 450, 420, 320, 600, 300, 700, 320, 1060, 340, 1110, 690], deep, deep);
    rock([0, 690, 6, 610, 44, 510, 98, 425, 150, 420, 130, 690], mid, deep);
    rock([1080, 330, 1150, 385, 1156, 690, 1110, 690], mid, deep);
    rock([552, 230, 588, 182, 640, 184, 664, 220, 662, 400, 590, 400], stone, deep, lit: [560, 226, 590, 186, 640, 188, 612, 240]);
    rock([104, 690, 116, 540, 140, 425, 205, 352, 312, 308, 398, 280, 408, 430, 382, 560, 372, 690], sun, mid,
        lit: [146, 428, 208, 358, 314, 312, 392, 286, 330, 350, 220, 420], dim: [300, 420, 400, 380, 384, 560, 372, 690, 300, 690]);
    rock([444, 690, 458, 560, 504, 436, 600, 426, 630, 560, 640, 692], stone, deep, dim: [560, 430, 600, 428, 630, 560, 638, 690, 590, 690]);
    rock([376, 400, 384, 330, 402, 272, 472, 226, 552, 222, 592, 272, 618, 345, 610, 402, 500, 420, 404, 446], sun, stone,
        lit: [410, 276, 474, 232, 548, 228, 520, 290, 430, 320], dim: [540, 330, 612, 340, 606, 400, 500, 418]);
    rock([680, 306, 738, 282, 832, 260, 950, 242, 1046, 250, 1084, 336, 1114, 480, 1138, 640, 1126, 690, 784, 692, 762, 560, 738, 480, 728, 390], sun, mid,
        lit: [690, 306, 740, 288, 950, 248, 1040, 256, 980, 310, 800, 340], dim: [1000, 330, 1080, 336, 1112, 480, 1136, 640, 1124, 690, 1010, 690, 1036, 520]);
    rock([674, 244, 694, 200, 762, 172, 816, 176, 820, 246, 704, 284], sun, mid, lit: [682, 240, 698, 204, 760, 178, 786, 214], dim: [790, 200, 816, 180, 820, 244, 720, 276]);
    rock([206, 690, 236, 566, 302, 508, 366, 560, 408, 640, 400, 690], sun, mid, lit: [242, 570, 302, 514, 350, 556, 290, 590]);
    rock([186, 648, 196, 600, 240, 572, 268, 602, 242, 656], sun, mid);
    rock([388, 690, 398, 650, 440, 634, 470, 660, 466, 690], sun, mid);
    rock([652, 694, 656, 564, 702, 526, 744, 546, 780, 640, 768, 694], stone, deep, lit: [662, 566, 702, 532, 738, 550, 700, 590]);
    // Rain has left dark streaks where the water isn't running.
    for (final (x, top, foot) in [(706.0, 300.0, 440.0), (860.0, 270.0, 600.0), (900.0, 262.0, 520.0), (330.0, 330.0, 470.0)]) {
      line(Offset(x, top), Offset(x + 6, foot), const Color(0x4a3a2c40), 9);
    }
    c.restore();
    _canopy(_outcropX + 3.9 * _narrow, _outcropFoot - 10.6 * _narrow, 3 * _narrow, const Color(0xff1f4f42), const Color(0xff7da45a));
    oval(Offset(_outcropX, _outcropFoot + .7), 27 * _narrow, 1.5, const Color(0xffa99c9b));
    oval(Offset(_outcropX, _outcropFoot + .5), 26 * _narrow, 1, const Color(0xff3c5358));
  }

  void _flagstone(double x, double y, double r, int seed) {
    final path = Path();
    for (int i = 0; i < 5; i++) {
      final a = i * math.pi * .4 + .5 * math.sin(seed * 7.0);
      final reach = r * (1 + .22 * math.sin(seed * 3.0 + i * 2));
      final at = Offset(x + reach * math.cos(a), y + reach * .42 * math.sin(a));
      i == 0 ? path.moveTo(at.dx, at.dy) : path.lineTo(at.dx, at.dy);
    }
    c.drawPath(path..close(), ink..color = seed.isEven ? const Color(0xffd6bfa9) : const Color(0xffb7a297));
  }

  void _gardenForeground() {
    const forest = Color(0xff19444a), leaf = Color(0xff447861);
    c.save();
    c.scale(_narrow, 1);
    c.translate(_moundX, 0);
    _rockery();
    c.restore();
    _granite(-20 * _narrow, -43.6, 6, 3.4, -.12);
    _granite(-math.min(80.0, halfWidth * .86), -44, 6.4, 2.8, .1);
    final bed = math.min(90.0, halfWidth - 10);
    oval(Offset(bed, -44), 16, 3.6, forest);
    _granite(bed + 4, -49, 9, 6, .25);
    _granite(bed, -45, 6, 3, -.08);
    _canopy(bed - 7, -53, 11, const Color(0xff2f5a45), leaf);
    // Blossom gathers in loose clusters, thickest on the sunny side.
    for (int i = 0; i < 90; i++) {
      final a = math.sin(i ~/ 5 * 12.9) * 9 + .5 * math.sin(i * 7.7);
      final r = 10 * (1 - .8 * math.pow(math.sin(i ~/ 5 * 5.1), 2)) + 1.1 * math.cos(i * 3.1);
      oval(Offset(bed - 7 + r * math.cos(a), -53.5 + r * .74 * math.sin(a)),
          .5 + .25 * math.sin(i * 2.3), .42, i % 3 == 0 ? const Color(0xffd9a13c) : const Color(0xffffcf5c));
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
  }

  /// Both rocks run with water: veils over the split face, and on the mound a
  /// stepped cascade and a spill over the big front boulder.
  void _waterfalls() {
    c.save();
    c.translate(_outcropX, _outcropFoot);
    c.scale(_narrow);
    _fall(const Offset(-20.6, -11.8), 1.8, 10.8, -2.6);
    _fall(const Offset(-12.6, -16), 5, 15.2, -4.6);
    _fall(const Offset(-3.4, -19.8), 6, 19.2, -2.4);
    _fall(const Offset(15.8, -19), 2.4, 18.6, 2.8);
    c.restore();
    c.save();
    c.scale(_narrow, 1);
    c.translate(_moundX, 0);
    _fall(const Offset(-41.4, -61), 2.8, 8, -2);
    _fall(const Offset(7.4, -87.6), 2.6, 7, -.5); // between the two palms
    _fall(const Offset(11.4, -76), 2.8, 7, .6);
    _fall(const Offset(12.4, -69.2), 4.6, 7.4, 1);
    _fall(const Offset(13.8, -61.8), 5.8, 8.2, 1.4);
    c.restore();
  }

  /// Water from a lip at [at], [width] wide there, falling [drop]. It bends by
  /// [lean] as it rolls over the rock and breaks into strands lower down.
  void _fall(Offset at, double width, double drop, double lean) {
    double middle(double f) => at.dx + lean * math.sqrt(f);
    double half(double f) => width * (.5 + .34 * f);
    Path sheet(double from, double to, double spread) {
      final left = <Offset>[], right = <Offset>[];
      for (int i = 0; i <= 8; i++) {
        final f = from + (to - from) * i / 8, y = at.dy + drop * f;
        final edge = half(f) * spread + .14 * math.sin(i * 2.6 + at.dx);
        left.add(Offset(middle(f) - edge, y));
        right.insert(0, Offset(middle(f) + edge, y));
      }
      return Path()..addPolygon([...left, ...right], true);
    }

    final foot = Offset(middle(1), at.dy + drop);
    c.drawPath(sheet(0, 1, 1.25), ink..color = const Color(0x55302740)); // wet rock
    c.drawPath(sheet(0, 1, 1), Paint()..shader = ui.Gradient.linear(at, foot,
        const [Color(0xb8e6f1f5), Color(0x70b9d3e2), Color(0x8fdcebf2)], const [0, .55, 1]));
    // Bright strands run down it, quicker as they fall.
    final seconds = elapsed * 60, count = (width * 3.2).round() + 3;
    final strand = Paint()..strokeCap = StrokeCap.round..isAntiAlias = true;
    for (int i = 0; i < count; i++) {
      final lane = 2 * (i + .5) / count - 1 + .1 * math.sin(i * 7.0);
      for (int k = 0; k < 2; k++) {
        final t = (seconds * (.62 + .2 * math.sin(i * 3.7)) + i * .618 + k * .5) % 1;
        final from = t * t, to = math.min(1.0, from + .16 + .16 * t);
        c.drawLine(
          Offset(middle(from) + lane * half(from), at.dy + drop * from),
          Offset(middle(to) + lane * half(to), at.dy + drop * to),
          strand..strokeWidth = .22 + .2 * ((i * 5 + k) % 3) / 2
              ..color = Colors.white.withValues(alpha: (.35 + .55 * (1 - t)) * (t < .06 ? t / .06 : 1)),
        );
      }
    }
    // A rounded white lip above, spray and foam below.
    c.drawPath(Path()..moveTo(at.dx - width * .5, at.dy + .5)
        ..quadraticBezierTo(at.dx, at.dy - .9, at.dx + width * .5, at.dy + .5),
        Paint()..style = PaintingStyle.stroke..strokeWidth = .7..strokeCap = StrokeCap.round..color = const Color(0xddf6fbfd));
    glow(foot, width * .9 + 1.6, const Color(0xffdcecf5));
    for (int i = 0; i < width * 2 + 4; i++) {
      final t = (seconds * 1.1 + i * .618) % 1, way = math.sin(i * 12.9);
      oval(foot + Offset(way * (half(1) + t * 1.6), -2.4 * math.sin(math.pi * t) * (.4 + (i % 3) * .3)),
          .24, .22, Colors.white.withValues(alpha: .85 * (1 - t)));
    }
    oval(foot, half(1) * 1.15, .55, const Color(0xb8eef6f9));
  }

  void _gardenLife() {
    _waterfalls();
    for (int i = 0; i < 14; i++) {
      oval(Offset((_moundX - 46 + i * 7.1) * _narrow, -52.6 - i * .11 + .2 * math.sin(i * 3 + phase)),
          1.4 + .7 * math.cos(i), .2, const Color(0x99c9cf9a));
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
    const lime = Color(0xffa9b65c), bush = Color(0xff3f6b45);
    // A narrow olive moat inside a pale kerb.
    final moat = Path()..moveTo(-46, -61.5)..cubicTo(-61, -62.5, -61, -53, -46, -51.7)
        ..cubicTo(-20, -50.5, 30, -52, 50, -56)..quadraticBezierTo(57, -59, 47, -61)..close();
    c.drawPath(moat, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.8..color = const Color(0xffbdb0ac));
    c.drawPath(moat, Paint()..shader = ui.Gradient.linear(const Offset(0, -62), const Offset(0, -51),
        const [Color(0xff2c3b35), Color(0xff6b6f45)]));
    // Three rows of stepping stones follow the moat.
    for (int row = 0; row < 3; row++) {
      for (int j = 0; j < 38; j++) {
        final x = -66 + j * 3.1 + row * 1.1;
        _flagstone(x, -49.4 + row * 1.25 - .0011 * (x + 40) * (x + 40) + .2 * math.sin(j * 5 + row), 1.35, j * 3 + row);
      }
    }

    // The hill behind and the bare slab running down its left side.
    _canopy(-24, -86, 12, forest, leaf);
    _canopy(-38, -79, 9, forest, leaf);
    _canopy(38, -80, 13, forest, bush);
    c.drawPath(Path()..moveTo(-52, -57)..quadraticBezierTo(-40, -70, -22, -78)
        ..quadraticBezierTo(-6, -92, 10, -91)..quadraticBezierTo(26, -88, 36, -72)
        ..lineTo(48, -58)..close(), Paint()..shader = ui.Gradient.linear(
          const Offset(-20, -90), const Offset(20, -54),
          const [Color(0xff8b7577), Color(0xff3a3145)]));
    c.drawPath(Path()..moveTo(-2, -86)..lineTo(6, -82)..quadraticBezierTo(-6, -74, -20, -68)
        ..lineTo(-38, -64)..quadraticBezierTo(-26, -76, -2, -86)..close(),
        ink..color = const Color(0xffb99f93));
    for (int i = 0; i < 4; i++) {
      line(Offset(-3 - i * 2.0, -84 + i * 2.4), Offset(-27 + i * 2.6, -69 + i * 1.3), const Color(0x4d5b4a58), .5);
    }
    // Loose stones, largest halfway up and smallest along the water.
    double brow(double x) => x < 8
        ? -90 + 30 * math.pow((8 - x) / 60, 1.25).toDouble() : -90 + 30 * math.pow((x - 8) / 40, 1.45).toDouble();
    for (int row = 0; row < 10; row++) {
      final y = -86.5 + row * 3.3;
      final r = row < 3 ? 3.2 : 4.1 - (row - 3) * .24;
      for (int j = -19; j <= 19; j++) {
        final seed = j * 43.1 + row * 17.9;
        final x = j * r * 1.62 + (row.isOdd ? r * .8 : 0) + math.sin(seed);
        if (y < brow(x) + r * .3 || x < -51 || x > 47 || (y < -80 && x > 4)) continue;
        // Leave the slab bare.
        if (row < 7 && x < 4 && x > -34 && (y + 75 + x * .52).abs() < 5.4) continue;
        final size = r * (.86 + .26 * math.sin(seed * 3));
        _granite(x, y + 1.1 * math.sin(seed * .7), size, size * (.76 + .16 * math.cos(seed)), .5 * math.sin(seed * .3));
      }
    }
    // A close row of rounded stones stands in the water.
    for (int i = 0; i < 27; i++) {
      final x = -45 + i * 3.45;
      final size = 2.5 + .5 * math.sin(i * 4.0);
      _granite(x, -54.4 - .0009 * (x + 20) * (x + 20) + .4 * math.sin(i * 7), size, size * .82, .4 * math.sin(i * 2.7));
    }
    _granite(-37.6, -57.4, 4.9, 4.9, -.12);
    _granite(-33, -54, 4.6, 2.1, .05);

    // Dry-stone ledges with planting along the top.
    for (final (x, y, r) in [(-12.0, -73.4, 6.6), (3.0, -77.4, 5.4), (-22.0, -58.6, 6.6)]) {
      for (int i = 0; i < 6; i++) {
        _canopy(x - r + 1 + i * r * .36, y - 1.4 - .8 * math.sin(i * 3 + x), 2.3, bush, leaf);
      }
      // The front planter stands as high as the boulder beside it.
      final rows = x < -20 ? 5 : 3;
      for (int i = 0; i < 8 * rows; i++) {
        final row = i % rows;
        oval(Offset(x - r + (i ~/ rows) * r * .28 + (row % 2) * .6, y + .8 + row * 1.05), r * .15, .58,
            i % 4 == 0 ? const Color(0xffa58d86) : const Color(0xff67596a));
      }
    }
    // One dark tree crowns the mound, above a pair of cycads.
    line(const Offset(20, -78), const Offset(18, -92), _Landscape.midnight, 1.8);
    line(const Offset(19, -84), const Offset(26, -94), _Landscape.midnight, 1.2);
    _canopy(26, -91, 10, const Color(0xff1b3438), const Color(0xff5b7763));
    _canopy(16, -94, 11, const Color(0xff1b3438), const Color(0xff6b8468));
    _canopy(21, -86, 9, const Color(0xff1b3438), const Color(0xff5b7763));
    _cycad(2, -89, 9);
    _cycad(-2, -79, 5);
    _cycad(5, -80, 5);
    for (final (x, y, r, light) in [
      (-35.0, -69.8, 5.4, false), (-25.4, -69.4, 5.4, true), (-16.4, -82.0, 4.0, false),
      (-11.0, -82.6, 4.0, false), (-6.0, -88.0, 3.6, true), (33.0, -74.0, 4.4, false),
    ]) {
      oval(Offset(x, y + r * .75), r, 1.1, const Color(0x662f253f));
      _canopy(x, y, r, bush, light ? lime : leaf);
    }
    // Clipped bushes step down the right-hand bank.
    for (int i = 0; i < 4; i++) {
      _canopy(38 + i * 6.4, -70 + i * 1.7 + (i.isOdd ? 1.2 : 0), 5, const Color(0xff44733c), const Color(0xff9fbe57));
    }
    for (int i = 0; i < 6; i++) {
      oval(Offset(50 + i * 1.9, -57 + 1.6 * math.sin(i * 2)), 2, 1.1, i.isEven ? lime : bush);
    }
    _cycad(56, -56, 4);
    _cycad(-15, -52, 3);
    _cycad(22, -53, 3);
  }

  /// Tall screens show more of the pond, so its near half stretches.
  double get _pondDepth => 1 + extra / 42;
  double _waterY(double y) => (y + 39) * _pondDepth - 39;

  void _overPond() {
    c.translate(9 * pan, 0);
    c.scale(1 + .09 * pan, 1);
  }

  /// A pointed oval inside a grey kerb, lying a little lower on the right, with
  /// the pads that keep still.
  void _pond() {
    c.save();
    _overPond();
    Path lens(double rx, double top, double foot) {
      final back = <Offset>[], front = <Offset>[];
      for (int i = -40; i <= 40; i++) {
        final t = i / 40, bow = 1 - math.pow(t.abs(), 2.4).toDouble(), x = rx * t;
        final middle = (top + foot) / 2, half = (foot - top) / 2;
        back.add(Offset(x, _waterY(middle - half * bow) + x * .022));
        front.insert(0, Offset(x, _waterY(middle + half * bow) + x * .022));
      }
      return Path()..addPolygon([...back, ...front], true);
    }

    c.drawPath(lens(151, -38.4, 12), ink..color = const Color(0xff6f6470));
    c.drawPath(lens(151, -39, 11.4), ink..color = const Color(0xffcbc0be));
    c.drawPath(lens(148.6, -37, 9.4), ink..color = const Color(0xff4c4456)); // inner face
    c.drawPath(lens(148.6, -35.4, 9.4), Paint()..shader = ui.Gradient.linear(
        Offset(0, _waterY(-36)), Offset(0, _waterY(10)),
        const [Color(0xff795574), Color(0xff294361), Color(0xff0c243f)], const [0, .47, 1]));
    for (int i = -18; i <= 18; i++) {
      final x = i * 8.0, t = x / 150;
      final y = _waterY(-13.8 - 25.2 * (1 - math.pow(t.abs(), 2.4).toDouble())) + x * .022;
      line(Offset(x, y), Offset(x * .996, y + 1.8), const Color(0x66786c76), .3);
    }
    // Small pads crowd into mats and leave open water between them.
    double chance(int i) {
      final n = math.sin(i * 12.9898) * 43758.5453;
      return n - n.floorToDouble();
    }

    final count = (halfWidth * 19 * (1 + (_pondDepth - 1) * .7)).round();
    for (int i = 0; i < count; i++) {
      final near = math.pow(chance(i), 1.2).toDouble();
      final x = (chance(i + 5000) * 2 - 1) * (halfWidth + 8);
      final drift = math.sin(x * .09 + near * 5) + math.sin(x * .037 - near * 8 + 2) + .7 * math.sin(x * .17 + near * 13 + 1);
      if (drift < -.35 || x.abs() > 128) continue;
      final t = x / 148.6, bank = -13 - 22 * (1 - math.pow(t.abs(), 2.4).toDouble());
      final y = _waterY(bank + 1.4 + (9 - bank) * near) + x * .022;
      _pad(Offset(x + math.sin(i * 7.0), y), (.8 + 1.5 * near) * (.75 + .5 * chance(i + 9000)), i);
    }
    c.restore();
  }

  void _pad(Offset at, double r, int seed) {
    final colour = const [
      Color(0xff3b7358), Color(0xff578f5a), Color(0xff86ab5e), Color(0xff457d61),
      Color(0xff6d9c5b), Color(0xffd0b04e), Color(0xff4c8a5c),
    ][seed * 5 % 7];
    oval(at + Offset(0, r * .2), r, r * .42, const Color(0xff172943));
    c.drawArc(Rect.fromCenter(center: at, width: 2 * r, height: .86 * r),
        seed * 2.1, math.pi * 1.83, true, ink..color = colour);
  }

  void _lilyPond() {
    c.save();
    _overPond();
    final islandY = -17 + extra * 25 / 42, tall = 1 + extra / 100;
    for (int i = 0; i < 40; i++) {
      final x = _islandX + 4 + 3 * _islandSize + 2.1 * math.sin(i * 1.7 + phase) - i * .06;
      oval(Offset(x, islandY + 15 * tall * _islandSize + i * .5 * _pondDepth), 2 + i * .1, .33, const Color(0x80101830));
    }
    for (int i = 0; i < 49; i++) {
      final at = Offset(103 * math.sin(i * 4.4) + 2 * math.sin(phase + i),
          _waterY(-28 + (i * 17.3 % 29)));
      oval(at, 1 + i % 6, .28, const Color(0x5c82e8eb));
    }
    for (int i = 0; i < 3; i++) {
      final f = (elapsed * 12 + i / 3) % 1;
      c.drawOval(Rect.fromCenter(center: Offset(-math.min(34.0, halfWidth * .3), _waterY(-14)), width: f * 52, height: f * (10 + extra * .06)),
          Paint()..style = PaintingStyle.stroke..strokeWidth = .54
          ..color = const Color(0xffcfc7ff).withValues(alpha: .74 * (1 - f)));
    }
    // A few loose pads rock on the ripples, and the flowers stand above them.
    for (int i = 0; i < 34; i++) {
      final near = i * .618 % 1, x = (i * .7548 % 1 * 2 - 1) * math.min(120.0, halfWidth);
      _pad(Offset(x + 1.2 * math.cos(phase + i), _waterY(-29 + 34 * near) + .3 * math.sin(phase + i * 2)), 1.1 + 1.5 * near, i);
    }
    for (int i = 0; i < 15; i++) {
      final near = (i * .618 + .2) % 1, x = (i * .5698 % 1 * 2 - 1) * math.min(116.0, halfWidth - 4);
      final at = Offset(x, _waterY(-29 + 35 * near)), size = .5 + .5 * near;
      line(at + const Offset(0, .6), at - Offset(0, 1.4 * size), const Color(0xff4b3b3f), .35);
      c.save();
      c.translate(at.dx, at.dy - 1.2 * size);
      c.scale(size);
      _lotus(0, 0);
      c.restore();
    }

    // A terracotta slab lies on the water behind the palm, kerb to island.
    final back = islandY - 7.6 * tall * _islandSize, bank = _waterY(-36.6) + _islandX * .022;
    Offset slab(double across, double f) => Offset(
        _islandX + 4 + _islandSize * (1.4 + across * (2.2 + 1.9 * f)), bank + (back - bank) * f);
    c.drawPath(Path()..addPolygon([slab(-1.5, 0), slab(1.3, 0), slab(1.4, 1), slab(-1.9, 1)], true),
        ink..color = const Color(0x8010182e));
    c.drawPath(Path()..addPolygon([slab(-1, 0), slab(1, 0), slab(1, 1), slab(-1, 1)], true),
        Paint()..shader = ui.Gradient.linear(Offset(0, bank), Offset(0, back),
            const [Color(0xff8a5358), Color(0xffa9604f)]));
    for (int i = 1; i < 6; i++) {
      final f = i * i / 36;
      line(slab(-1, f), slab(1, f), const Color(0x88613a40), .3 + .2 * f);
    }
    c.translate(_islandX + 4, islandY);
    c.scale(_islandSize);
    _island(tall);
    c.restore();
  }

  /// A round lawn in a grey wall with a thick ring of red-flowering shrubs, and
  /// one royal palm just behind its middle.
  void _island(double tall) {
    const rx = 40.0, ry = 9.4, wall = 4.8;
    c.save();
    c.scale(1, tall);
    oval(const Offset(0, wall + 1), rx + .6, ry, _Landscape.midnight);
    c.drawPath(Path()..addOval(const Rect.fromLTWH(-rx, -ry + wall, 2 * rx, 2 * ry))
        ..addRect(const Rect.fromLTWH(-rx, 0, 2 * rx, wall)), Paint()..shader = ui.Gradient.linear(
          const Offset(-rx, 0), const Offset(rx, 0),
          const [Color(0xff8e8389), Color(0xffa99fa2), Color(0xff5d5362)], const [0, .35, 1]));
    for (int i = 1; i < 20; i++) {
      final a = math.pi * i / 20, x = rx * math.cos(a), y = ry * math.sin(a);
      line(Offset(x, y + .4), Offset(x, y + wall), const Color(0x66453c4b), .35);
    }
    oval(Offset.zero, rx, ry, const Color(0xffd3c8c4));
    oval(const Offset(0, .1), rx - 1.5, ry - .7, const Color(0xff8a5546));
    void shrubs(double from, double to) {
      for (int i = 0; i <= 34; i++) {
        final a = from + (to - from) * i / 34;
        final at = Offset((rx - 4.6) * math.cos(a), (ry - 1.7) * math.sin(a) - 1);
        final leaf = i % 4 == 2 ? const Color(0xff7a5c48) : const Color(0xff3a6746);
        oval(at, 3.2, 2.1 + .35 * math.sin(i * 4), leaf);
        oval(at - Offset(.5, 1 + .2 * math.sin(i * 7)), 2, .8, i % 3 == 0 ? const Color(0xff97a05a) : const Color(0xff6d9455));
        for (int k = 0; k < 2; k++) {
          if ((i + k) % 3 != 1) {
            oval(at + Offset(1.6 * math.sin(i * 5 + k * 2), -.9 + 1.2 * math.cos(i * 3 + k * 4)), .5, .38, const Color(0xffe9593f));
          }
        }
      }
    }

    shrubs(math.pi, 2 * math.pi);
    oval(const Offset(0, .2), rx - 7, ry - 2.6, const Color(0xff63904f));
    oval(const Offset(-5, -.8), rx - 19, ry - 5.2, const Color(0xff86a95a));
    oval(const Offset(13, .8), 13, 1.5, const Color(0xff3a653f));
    c.restore();
    c.save();
    c.translate(1, -1.2 * tall);
    c.scale(.75, .73 + extra / 520);
    _royalPalm();
    c.restore();
    c.save();
    c.scale(1, tall);
    shrubs(0, math.pi);
    c.restore();
  }

  void _royalPalm() {
    c.drawPath(Path()..moveTo(-2.4, 0)..cubicTo(-3.4, -12, -.4, -24, 3.6, -40)
        ..lineTo(6.2, -40)..cubicTo(4.4, -24, 4.4, -12, 2.8, 0)..close(),
        Paint()..shader = ui.Gradient.linear(const Offset(-3, 0), const Offset(5, 0),
            const [Color(0xffc3b5b7), Color(0xff5d5468)]));
    for (int i = 1; i < 10; i++) {
      final y = -i * 3.9, x = -2.4 + i * i * .062;
      line(Offset(x, y), Offset(x + 4.6 - i * .16, y), const Color(0x55473f55), .5);
    }
    c.drawPath(Path()..moveTo(3.4, -39)..quadraticBezierTo(3.6, -46, 4.6, -49)..lineTo(5.6, -49)
        ..quadraticBezierTo(6.6, -46, 6.4, -39)..close(), ink..color = const Color(0xff6f9258));
    c.translate(5, -48);
    c.rotate(.045 * math.sin(phase));
    for (int i = 0; i < 14; i++) {
      c.save();
      c.scale(i.isEven ? 1 : -1, 1);
      c.rotate(-1.42 + (i ~/ 2) * .4 + .08 * math.sin(i + phase));
      final length = 27 + 5 * math.sin(i * 5.2);
      final colour = const [Color(0xff2f6b52), Color(0xff173f45), Color(0xff3f7d55)][i % 3];
      final frond = Path()..moveTo(0, 0)..quadraticBezierTo(length * .64, -18, length, 6);
      for (int j = 12; j >= 1; j--) {
        final f = j / 13;
        final y = 6 * f - 25 * f * (1 - f);
        frond..lineTo(length * f + 1.2, y + 4 * math.sin(f * math.pi))..lineTo(length * f - .4, y);
      }
      c.drawPath(frond..close(), ink..color = colour);
      c.restore();
    }
  }

  void _lotus(double x, double y) {
    glow(Offset(x, y - 1), 5, const Color(0xffff9b93));
    for (int k = -2; k <= 2; k++) {
      final base = Offset(x, y);
      final tip = Offset(x + k * 1.45, y - 4 + k.abs() * 1.1);
      c.drawPath(Path()..moveTo(base.dx, base.dy)
          ..quadraticBezierTo(tip.dx - 1.3, y - 1.6, tip.dx, tip.dy)
          ..quadraticBezierTo(tip.dx + 1.3, y - 1, base.dx, base.dy),
          ink..color = k.isEven ? const Color(0xfff0609a) : const Color(0xffffa3c0));
    }
    oval(Offset(x, y - .7), .93, .64, _Landscape.gold);
  }
}
