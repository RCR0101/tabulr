part of 'take_lite.dart';

extension on Campus {
  _LitePlace get place => switch (this) {
    Campus.pilani => _LitePlace.tower,
    Campus.goa => _LitePlace.dome,
    Campus.hyderabad => _LitePlace.garden,
  };
}

enum _LitePlace {
  tower(
    'PILANI   /   CLOCK TOWER', 'Pilani clock tower', 'A minute at the tower',
    Icons.nights_stay_outlined, 123, Color(0xff141e49), Color(0xff293a85),
    Color(0xffac8ee9), _LitePainter._gold, Color(0xff809fff), Color(0xff3347dc),
    [
      'Find a seat at the Rotunda.', 'Let your shoulders drop.',
      'Your 8 AM can wait.', 'Somewhere, someone is making chai.',
      'Leave the next slot empty.', 'One last look at the stars.',
    ],
  ),
  dome(
    'GOA   /   B-DOME LAWNS', 'Goa B-Dome', 'A minute at B-Dome',
    Icons.account_balance_outlined, 70, Color(0xff0c2e47), Color(0xff116175),
    Color(0xffffb58e), Color(0xff90f2df), Color(0xff4dd6cc), Color(0xff087485),
    [
      'Settle on the B-Dome lawns.', 'Watch the palms lean into the breeze.',
      'Somewhere past the lights, the Zuari.', 'Let the day drift downstream.',
      'The last windows are still glowing.', 'Take the long way back.',
    ],
  ),
  garden(
    'HYDERABAD   /   ROCK GARDEN', 'Hyderabad rock garden', 'A minute in the garden',
    Icons.spa_outlined, 73, Color(0xff281d4a), Color(0xff673f83),
    Color(0xffffad8c), Color(0xffffc0a7), Color(0xffd19aff), Color(0xff8043bc),
    [
      'Find a quiet rock by the water.', 'Watch the ripples between the lilies.',
      'Let the next deadline drift past.', 'The fireflies are waking up.',
      'Save a seat for a friend.', 'Take the long way back.',
    ],
  );

  const _LitePlace(this.heading, this.landmark, this.invite, this.icon,
      this.hitHeight, this.night, this.shade, this.horizon,
      this.accent, this.ring, this.tile, this.notes);
  final String heading, landmark, invite;
  final IconData icon;
  final double hitHeight;
  final Color night, shade, horizon, accent, ring, tile;
  final List<String> notes;
}

/// One static layer per open scene. Replay the vector commands at the
/// current scale, keeping lights, water, foliage and people on live frames.
class _SceneryCache {
  ui.Picture? _picture;
  (Campus, double, double, double)? _geometry;

  void draw(_Landscape view, Campus campus, void Function(_Landscape) paint) {
    final key = (campus, view.edge, view.halfWidth, view.extra);
    if (_geometry != key) {
      final recorder = ui.PictureRecorder();
      // Only used after the camera reaches its final position. A static
      // pass never reads a running clock or draws animated windows.
      paint(_Landscape(Canvas(recorder), view.edge, 1, 0, 0, 1,
          view.extra, view.halfWidth));
      _picture?.dispose();
      _picture = recorder.endRecording();
      _geometry = key;
    }
    view.c.drawPicture(_picture!);
  }

  void dispose() => _picture?.dispose();
}

/// In the same design coordinates as the Pilani arcade, with the origin
/// at the foot of the scene. Safe to crop either side on a phone.
class _Landscape {
  _Landscape(this.c, this.edge, this.settle, this.minute, this.elapsed, this.pan, this.extra, this.halfWidth, {this.cache});
  final _SceneryCache? cache;

  void scenery(Campus campus, void Function(_Landscape) paint) {
    final active = cache;
    if (active == null) {
      paint(this);
    } else {
      active.draw(this, campus, paint);
    }
  }

  final Canvas c;
  final double edge, settle, minute, elapsed, pan, extra, halfWidth;
  final Paint ink = Paint()..isAntiAlias = true;
  static const gold = Color(0xffffdf9a);
  static const midnight = Color(0xff090f29);
  static const teal = Color(0xff062137);
  double get phase => math.pi * 2 * (settle + elapsed * 6);

  void box(double x, double y, double w, double h, Color color) =>
      c.drawRect(Rect.fromLTWH(x,y,w,h), ink..color = color);

  void oval(Offset at, double rx, double ry, Color color) =>
      c.drawOval(Rect.fromCenter(center:at,width:2*rx,height:2*ry), ink..color = color);

  void line(Offset a, Offset b, Color color, [double width=1]) =>
      c.drawLine(a,b,ink..strokeWidth = width..color = color);

  void glow(Offset at, double r, Color color) {
    c.drawCircle(at,r,Paint()..shader = ui.Gradient.radial(at,r,
        [color.withAlpha(120),color.withAlpha(32),color.withAlpha(0)], [0,.28,1]));
  }

  void silhouette(double y, double height, double seed, Color color) {
    final path = Path()..moveTo(-edge,0);
    for (double x = -edge; x < edge + 3; x += 3) {
      path.lineTo(x,y + height * (.5 * math.sin(x*.019+seed) +
          .29 * math.sin(x*.043+seed) + .05 * math.cos(x*1.3)));
    }
    c.drawPath(path..lineTo(edge,0)..close(),ink..color=color);
  }

  // The light travelling through the windows follows the intro and the minute.
  Color window(int index, Color unlit) {
    final threshold = (index * 37 % 17) / 17;
    final level = ((settle * .38 + minute * .62 - threshold) * 8).clamp(0.0, 1.0);
    return Color.lerp(unlit, gold, .85 * level)!;
  }

  void wash(Rect bounds, Color top, Color bottom) {
    c.drawRect(bounds, Paint()..shader = ui.Gradient.linear(
        bounds.topCenter, bounds.bottomCenter, [top, bottom]));
  }

  // Draw a broken, scalloped canopy with the upper leaves catching the sky.
  void _canopy(double x, double y, double radius, Color shade, Color rim) {
    if (x.abs() > halfWidth + radius * 1.4) return;
    final crown = Path();
    for (int i = 0; i < 48; i++) {
      final a = i * math.pi / 24;
      final r = radius * (1 + .09 * math.sin(5*a+x) + .06 * math.sin(13*a+y));
      final dx = x + r * math.cos(a), dy = y + r * .77 * math.sin(a);
      i == 0 ? crown.moveTo(dx, dy) : crown.lineTo(dx, dy);
    }
    c.drawPath(crown..close(), ink..color = shade);
    for (int j = 0; j < 23; j++) {
      final a = (j + .25) * math.pi / 23;
      final r = radius * (.87 + .09 * math.sin(5*a-x) + .04 * math.cos(j*13));
      final at = Offset(x + r * math.cos(a), y - r * .8 * math.sin(a));
      oval(at, radius * .17, radius * .12, shade);
      final light = math.sin(x + j * 1.3 + y * 2);
      if (light > -.3) {
        final tint = Color.lerp(shade, rim, .48 + light * .39)!;
        final scale = radius * (.07 + light * .034);
        oval(at - Offset(0, radius * .07), 1.36 * scale, scale * .55, tint);
        oval(at - Offset(scale, radius * .11), scale * .75, scale * .48, tint);
        oval(at + Offset(-1.7 * scale, scale), scale * .63, scale * .39, tint);
      }
    }
  }

  void _granite(double x, double y, double rx, double ry, double tilt) {
    c.save();
    c.translate(x, y);
    c.rotate(tilt);
    c.scale(math.cos(x * 3) < -.24 ? -rx : rx, ry);
    final shape = Path()..moveTo(-.98, .28)
        ..quadraticBezierTo(-1, -.5, -.58, -.82)
        ..quadraticBezierTo(-.28, -1.03, .53, -.89)
        ..quadraticBezierTo(.92, -.8, 1, .09)
        ..lineTo(.71, .68)..quadraticBezierTo(-.34, 1.3, -.86, .71)..close();
    c.drawPath(shape, Paint()..shader = ui.Gradient.linear(
        const Offset(0, -.7), const Offset(0, .9),
        const [Color(0xff91677d), Color(0xff312640)]));
    c.drawPath(Path()..moveTo(.53, -.89)..quadraticBezierTo(.92, -.8, 1, .09)
        ..lineTo(.71, .68)..lineTo(.03, .74)..lineTo(.56, -.23)..close(),
        ink..color = const Color(0xff674c64));
    c.drawPath(Path()..moveTo(-.98, .28)..quadraticBezierTo(-1, -.5, -.58, -.82)
        ..quadraticBezierTo(-.28, -1.03, .53, -.89)..lineTo(.73, -.41)
        ..lineTo(.32, .13)..lineTo(-.26, .34)..lineTo(-.84, .62)..close(),
        ink..color = Color.lerp(const Color(0xff755770), const Color(0xffce8c88), .5 + .4 * math.sin(x))!);
    c.drawPath(Path()..moveTo(-.87, -.15)..lineTo(-.37, -.38)
        ..lineTo(.42, -.45)..lineTo(-.12, -.29)..lineTo(-.56, .24)..close(),
        ink..color = const Color(0x30ffdfad));
    c.drawPath(Path()..moveTo(-.91, -.19)..lineTo(-.58, -.82)..lineTo(-.12, -.91)
        ..lineTo(.53, -.89)..lineTo(-.38, -.57)..close(), ink..color = const Color(0xffedaf93));
    c.restore();
  }

}
