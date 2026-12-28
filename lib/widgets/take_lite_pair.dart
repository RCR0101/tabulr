part of 'take_lite.dart';

/// Foreground figures in the landscape's world space. Keep the shoulders,
/// seat and props anchored together throughout the camera move.
extension _QuietSeat on _Landscape {
  void quietSeat(Campus campus) {
    final (x, rise, shirt) = switch (campus) {
      Campus.pilani => (
        -math.min(55.0, halfWidth * .46),
        6.5,
        const Color(0xff84a4ce),
      ),
      Campus.hyderabad => (
        -math.min(80.0, halfWidth * .57),
        8.0,
        const Color(0xff78b8ae),
      ),
      Campus.goa => (
        math.min(43.0, halfWidth * .45),
        8.5 + extra * .15,
        const Color(0xff78bcd4),
      ),
    };
    // The foreground moves slightly faster than the skyline. Leave space for
    // the props on both sides even in a tall phone crop.
    final scale = math.min(.42, (halfWidth - x.abs() - 2) / 65);
    c.save();
    c.translate(x, extra - rise);
    c.scale(scale);
    _seat(campus);
    oval(const Offset(1, 2), 43, 6.5, const Color(0x77070c27));
    _book();
    _phone();
    _figures(shirt);
    c.restore();
  }

  void _seat(Campus campus) {
    switch (campus) {
      case Campus.pilani:
        // A curved, sandstone step on the near edge of the Rotunda.
        c.drawPath(
          Path()
            ..moveTo(-82, 1)
            ..quadraticBezierTo(-8, -13, 74, 1)
            ..lineTo(74, 12)
            ..quadraticBezierTo(0, 24, -82, 13)
            ..close(),
          ink..color = const Color(0xff47304b),
        );
        oval(const Offset(-4, 2), 78, 10, const Color(0xffe3a07f));
        oval(const Offset(-4, 1), 78, 9.5, const Color(0xffac6d69));
        line(
          const Offset(-44, 10),
          const Offset(-44, 16),
          _Landscape.midnight,
          .8,
        );
        line(
          const Offset(39, 10),
          const Offset(39, 16),
          _Landscape.midnight,
          .8,
        );
      case Campus.hyderabad:
        // A shelf of granite with a warm western edge and a shaded face.
        c.drawPath(
          Path()
            ..moveTo(-126, 33)
            ..lineTo(-89, 0)
            ..lineTo(-52, -6)
            ..lineTo(28, -8)
            ..lineTo(65, -3)
            ..lineTo(78, 11)
            ..lineTo(90, 40)
            ..lineTo(-126, 40)
            ..close(),
          ink..color = const Color(0xff372540),
        );
        c.drawPath(
          Path()
            ..moveTo(-89, 0)
            ..lineTo(-52, -6)
            ..lineTo(28, -8)
            ..lineTo(65, -3)
            ..lineTo(72, 5)
            ..lineTo(31, 12)
            ..lineTo(-26, 10)
            ..lineTo(-84, 15)
            ..close(),
          ink..color = const Color(0xff966677),
        );
        c.drawPath(
          Path()
            ..moveTo(-89, 0)
            ..lineTo(-52, -6)
            ..lineTo(28, -8)
            ..lineTo(65, -3)
            ..lineTo(29, -4)
            ..lineTo(-47, -2)
            ..close(),
          ink..color = const Color(0xffeca889),
        );
        c.drawPath(
          Path()
            ..moveTo(31, 12)
            ..lineTo(72, 5)
            ..lineTo(78, 11)
            ..lineTo(54, 15)
            ..lineTo(17, 30)
            ..close(),
          ink..color = const Color(0xff62405b),
        );
        _granite(-82, 13, 25, 13, -.2);
      case Campus.goa:
        // A clearing in the low flowers with grass catching the last light.
        oval(const Offset(0, 1), 72, 11, const Color(0xff235649));
        for (int i = 0; i < 23; i++) {
          final x = 66 * math.cos(i * 7);
          final y = 8 + 3 * math.sin(i * 2);
          line(Offset(x, y), Offset(x + 2, y - 3), const Color(0xff599367), .8);
        }
    }
  }

  void _book() {
    c.save();
    c.translate(-49, 2);
    c.rotate(-.09);
    oval(const Offset(0, 1), 14, 4.7, const Color(0x66080824));
    final lift = .75 + .7 * math.sin(phase);
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, 1);
      c.drawPath(
        Path()
          ..moveTo(0, 5)
          ..lineTo(13, 3)
          ..lineTo(10, -4)
          ..lineTo(0, -3)
          ..close(),
        ink..color = const Color(0xff572445),
      );
      c.drawPath(
        Path()
          ..moveTo(0, 3.5)
          ..quadraticBezierTo(6, -lift, 12, 1)
          ..lineTo(10, -5)
          ..quadraticBezierTo(5, -7 - lift, 0, -4)
          ..close(),
        ink
          ..color =
              side < 0 ? const Color(0xffffefc5) : const Color(0xffe5bf99),
      );
      for (int i = 0; i < 3; i++) {
        line(
          Offset(2, -3 + i * 1.6),
          Offset(8, -4 + i * 1.6),
          const Color(0x88542d42),
          .55,
        );
      }
      c.restore();
    }
    line(const Offset(0, -4), const Offset(0, 4), const Color(0xff945752), .85);
    line(const Offset(1, 2), const Offset(3, 7), const Color(0xffef4859), 1.4);
    c.restore();
  }

  void _phone() {
    c.save();
    c.translate(50, 2);
    oval(const Offset(0, 1), 9, 4, const Color(0x55070124));
    c.scale(1, .55);
    c.rotate(-.72);
    void screen(double w, double h, Color color) => c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        const Radius.circular(1.6),
      ),
      ink..color = color,
    );
    screen(10, 17, const Color(0xffdfb8a8));
    screen(9, 16, _Landscape.midnight);
    screen(7, 13, const Color(0xff43577f));
    line(
      const Offset(-2, -2),
      const Offset(2, -5),
      const Color(0x90c3eaff),
      1.2,
    );
    line(const Offset(-1, 5), const Offset(1, 5), const Color(0xffadcfea), .7);
    c.restore();
  }

  // Seen from behind, with knees turned out and her head tilted to his left
  // shoulder. A shared contour across the shoulders keeps the contact clear.
  void _figures(Color shirt) {
    const dress = Color(0xffa3aa59);
    const hair = Color(0xff15132c);
    const skin = Color(0xffc97e62);
    const rim = Color(0xffffce92);
    final shade = Color.lerp(shirt, _Landscape.midnight, .53)!;
    const fold = Color(0xff606937);
    final breeze = 2.2 * math.sin(phase) + .7 * math.sin(phase * 2);
    void fill(Path path, Color color) =>
        c.drawPath(path..close(), ink..color = color);

    // His folded leg, jeans, neck and simple cotton T-shirt.
    fill(
      Path()
        ..moveTo(1, -13)
        ..lineTo(18, -16)
        ..quadraticBezierTo(33, -29, 35, -19)
        ..lineTo(33, -8)
        ..quadraticBezierTo(31, 4, 21, 4)
        ..lineTo(0, 4),
      hair,
    );
    fill(
      Path()
        ..moveTo(21, -13)
        ..quadraticBezierTo(33, -29, 35, -19)
        ..quadraticBezierTo(31, -22, 25, -11),
      const Color(0xff41436a),
    );
    fill(
      Path()
        ..moveTo(6, -55)
        ..lineTo(19, -55)
        ..lineTo(20, -45)
        ..lineTo(12, -39)
        ..lineTo(4, -44),
      skin,
    );
    fill(
      Path()
        ..moveTo(5, -48)
        ..quadraticBezierTo(12, -43, 20, -48)
        ..lineTo(29, -43)
        ..quadraticBezierTo(32, -40, 34, -29)
        ..lineTo(26, -26)
        ..lineTo(26, -15)
        ..lineTo(29, -4)
        ..quadraticBezierTo(17, 2, 1, -2)
        ..lineTo(-4, -24)
        ..lineTo(-11, -42),
      shade,
    );
    fill(
      Path()
        ..moveTo(5, -48)
        ..quadraticBezierTo(12, -43, 20, -48)
        ..lineTo(29, -43)
        ..quadraticBezierTo(32, -40, 34, -30)
        ..lineTo(27, -28)
        ..lineTo(26, -36)
        ..quadraticBezierTo(21, -22, 25, -13)
        ..lineTo(17, -16)
        ..lineTo(25, -9)
        ..quadraticBezierTo(10, -6, 2, -10)
        ..lineTo(-6, -41),
      shirt,
    );
    fill(
      Path()
        ..moveTo(19, -48)
        ..lineTo(29, -43)
        ..quadraticBezierTo(32, -40, 34, -30)
        ..lineTo(30, -38)
        ..lineTo(18, -46),
      rim,
    );
    fill(
      Path()
        ..moveTo(27, -27)
        ..lineTo(33, -29)
        ..lineTo(36, -8)
        ..quadraticBezierTo(36, -4, 42, -2)
        ..lineTo(40, 0)
        ..lineTo(33, -1)
        ..lineTo(30, -13),
      skin,
    );
    line(const Offset(33, -28), const Offset(36, -8), rim, .95);
    // His head tips just slightly towards hers.
    c.save();
    c.translate(12, -59);
    c.rotate(-.12);
    oval(Offset.zero, 10.2, 12, skin);
    oval(const Offset(10, 2), 2, 3, skin);
    fill(
      Path()
        ..moveTo(-10, 3)
        ..lineTo(-12, -4)
        ..lineTo(-10, -5)
        ..lineTo(-12, -7)
        ..lineTo(-8, -8)
        ..quadraticBezierTo(-5, -15, 4, -13)
        ..lineTo(3, -15)
        ..quadraticBezierTo(13, -12, 12, -3)
        ..lineTo(10, 3)
        ..lineTo(9, 1)
        ..lineTo(7, 9)
        ..quadraticBezierTo(2, 12, -6, 10),
      hair,
    );
    fill(
      Path()
        ..moveTo(-9, -8)
        ..quadraticBezierTo(-4, -15, 4, -13)
        ..lineTo(3, -15)
        ..quadraticBezierTo(12, -12, 12, -5)
        ..quadraticBezierTo(9, -12, 5, -11)
        ..lineTo(7, -10)
        ..quadraticBezierTo(-2, -13, -9, -8),
      rim,
    );
    fill(
      Path()
        ..moveTo(-10, -5)
        ..quadraticBezierTo(-6, -12, 2, -10)
        ..lineTo(-1, -9)
        ..lineTo(3, -9)
        ..quadraticBezierTo(-4, -9, -10, -5),
      const Color(0xff352c49),
    );
    c.restore();

    // Her full skirt pools on the seat. Pleats and a waist tie distinguish
    // the fabric even at the small scale of the initial landscape.
    fill(
      Path()
        ..moveTo(-22, -24)
        ..lineTo(-4, -23)
        ..quadraticBezierTo(-1, -13, 8, -3)
        ..quadraticBezierTo(10, 2, 5, 3)
        ..quadraticBezierTo(-8, 7, -21, 3)
        ..quadraticBezierTo(-30, 5, -39, 0)
        ..quadraticBezierTo(-42, -7, -35, -14)
        ..quadraticBezierTo(-29, -20, -22, -24),
      dress,
    );
    fill(
      Path()
        ..moveTo(-21, -21)
        ..lineTo(-29, 0)
        ..lineTo(-35, -1)
        ..quadraticBezierTo(-27, -11, -21, -21),
      fold,
    );
    fill(
      Path()
        ..moveTo(-15, -17)
        ..lineTo(-15, 2)
        ..lineTo(-22, 2),
      fold,
    );
    fill(
      Path()
        ..moveTo(-9, -19)
        ..lineTo(4, 2)
        ..lineTo(-3, 3),
      fold,
    );
    fill(
      Path()
        ..moveTo(-21, -42)
        ..lineTo(-8, -45)
        ..lineTo(0, -39)
        ..lineTo(-4, -21)
        ..lineTo(-22, -20)
        ..lineTo(-24, -29)
        ..lineTo(-29, -30)
        ..quadraticBezierTo(-30, -39, -21, -42),
      dress,
    );
    fill(
      Path()
        ..moveTo(-28, -29)
        ..lineTo(-23, -28)
        ..lineTo(-24, -20)
        ..lineTo(-33, -8)
        ..quadraticBezierTo(-33, -4, -38, -4)
        ..lineTo(-38, -8)
        ..lineTo(-29, -22),
      skin,
    );
    line(const Offset(-32, -15), const Offset(-29, -13), rim, 1);
    line(const Offset(-22, -21), const Offset(-4, -22), rim, 1.4);
    for (final dot in const [
      Offset(-33, -6),
      Offset(-24, -10),
      Offset(-18, -15),
      Offset(-11, -7),
      Offset(-10, 0),
      Offset(-5, -12),
      Offset(-24, -35),
    ]) {
      oval(dot, .85, .85, rim);
    }

    // His arm rests across her shoulders, behind her hair.
    fill(
      Path()
        ..moveTo(3, -42)
        ..quadraticBezierTo(-12, -45, -23, -38)
        ..quadraticBezierTo(-29, -38, -29, -32)
        ..lineTo(-25, -32)
        ..lineTo(-22, -35)
        ..quadraticBezierTo(-10, -37, 1, -34),
      skin,
    );
    fill(
      Path()
        ..moveTo(3, -45)
        ..lineTo(-10, -43)
        ..lineTo(-9, -34)
        ..lineTo(4, -32),
      shirt,
    );
    // Fingers curl over the far sleeve.
    line(
      const Offset(-29, -35),
      const Offset(-24, -36),
      const Color(0xffebae81),
      1,
    );
    line(
      const Offset(-29, -33),
      const Offset(-25, -34),
      const Color(0xffe29e76),
      .8,
    );
    // Loose hair, with a fine lit edge and a few moving ends.
    oval(const Offset(-5, -48), 10.3, 10.7, skin);
    fill(
      Path()
        ..moveTo(5, -45)
        ..quadraticBezierTo(5, -38, -3, -34)
        ..cubicTo(-10, -27, -2, -21, -5 + breeze, -16)
        ..quadraticBezierTo(-8 + breeze, -17, -12, -24)
        ..quadraticBezierTo(-10, -17, -8 + breeze, -13)
        ..quadraticBezierTo(-18, -15, -19, -24)
        ..quadraticBezierTo(-20, -19, -17 + breeze, -16)
        ..cubicTo(-27 + breeze, -22, -22, -29, -23, -38)
        ..quadraticBezierTo(-21, -58, -9, -59)
        ..quadraticBezierTo(2, -61, 5, -49),
      hair,
    );
    fill(
      Path()
        ..moveTo(-22, -41)
        ..quadraticBezierTo(-19, -59, -8, -59)
        ..quadraticBezierTo(2, -61, 5, -49)
        ..quadraticBezierTo(-4, -63, -16, -52)
        ..lineTo(-22, -39),
      rim,
    );
    fill(
      Path()
        ..moveTo(-11, -53)
        ..quadraticBezierTo(-21, -40, -17 + breeze, -30)
        ..quadraticBezierTo(-23, -40, -11, -53),
      const Color(0xff45304b),
    );
    fill(
      Path()
        ..moveTo(-15, -39)
        ..cubicTo(-22, -28, -14, -18, -12 + breeze, -17)
        ..quadraticBezierTo(-18, -28, -15, -39),
      const Color(0xff45304b),
    );
    // Fix the butterfly to the gathered strands, above the moving ends.
    c.save();
    c.translate(-15, -44);
    c.rotate(-.36);
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, 1);
      fill(
        Path()
          ..moveTo(0, 0)
          ..cubicTo(1, -3, 5.8, -5, 5.1, -2.6)
          ..quadraticBezierTo(4.8, 1, 0, .6),
        const Color(0xffffdab1),
      );
      fill(
        Path()
          ..moveTo(0, .2)
          ..quadraticBezierTo(5.4, -.4, 3.2, 3)
          ..quadraticBezierTo(1.6, 4.8, 0, .2),
        const Color(0xffff9184),
      );
      c.restore();
    }
    oval(Offset.zero, .68, 2.25, const Color(0xffb85f53));
    c.restore();
  }
}
