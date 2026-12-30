part of 'take_lite.dart';

/// The clock runs backwards to eight as the campus settles for the night.
class _CampusNight extends CustomPainter {
  final Campus campus;
  final _SceneryCache scenery;
  _CampusNight(this.motion, this.minute, this.focus, this.near, this.foreground, this.still, this.campus, this.scenery)
      : super(repaint: Listenable.merge([motion, focus, if (!still) minute]));
  final Animation<double> focus;
  final double near, foreground;
  // Frame each landmark by its silhouette. Tall phones reveal more of the
  // pond, stage or lawn once the central subject reaches the width limit.
  static ({double zoom, double foreground, double height}) framing(
      Size size, Campus campus, double top, bool horizontal) {
    final (span, peak, depth) = switch (campus) {
      Campus.goa => (146.0, 132.0, 51.0),
      Campus.hyderabad => (151.0, 123.0, 64.0),
      Campus.pilani => (118.0, 176.0, 25.0),
    };
    final room = size.height - top - (horizontal ? 144 : 226);
    final target = math.min(room, size.height * (horizontal ? .70 : .63));
    final zoom = math.max(scaleOf(size), math.min(size.width / span, target / peak));
    final foreground = (target / zoom - peak).clamp(0.0, depth);
    return (zoom: zoom, foreground: foreground, height: (peak + foreground) * zoom);
  }

  final Animation<double> minute;
  final bool still;
  static double scaleOf(Size size) =>
      math.min(size.width / 500, size.height / 810).clamp(.55, 1.65);
  final Animation<double> motion;

  @override
  void paint(Canvas canvas, Size size) {
    final place = campus.place;
    final t = motion.value;
    // Keep the water and fireflies moving at a steady pace during the pan.
    final elapsed = still ? 0.0 : minute.value;
    final pMinute = elapsed * focus.value;
    final w = size.width, h = size.height;
    final pan = focus.value;
    final settle = Curves.easeOutCubic.transform(t);
    final sky = Offset.zero & size;
    final far = scaleOf(size);
    final scale = ui.lerpDouble(far, near, pan)!;
    final extra = foreground * pan;
    // Keep the last light behind the roofs throughout the camera move.
    final skyline = (1 - (extra + (campus == Campus.pilani ? 60 : 96)) * scale / h)
        .clamp(.38, .87);
    final dusk =
        Color.lerp(const Color(0xffffa076), place.horizon, settle)!;
    // Goa's hall faces the sunset, so behind it the sky only turns mauve.
    final horizon = Color.lerp(dusk,
        campus == Campus.goa ? const Color(0xffb795ae) : const Color(0xffffae76),
        Curves.easeIn.transform(pMinute))!;
    canvas.drawRect(
      sky,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xff080e28),
            place.night,
            Color.lerp(
              const Color(0xff754672),
              place.shade,
              settle,
            )!,
            horizon,
          ],
          stops: [0, ui.lerpDouble(.66, skyline * .51, pan)!,
            ui.lerpDouble(.86, skyline * .80, pan)!, ui.lerpDouble(1, skyline + .13, pan)!],
        ).createShader(sky),
    );

    final paint = Paint();
    for (var i = 0; i < (w * h / 4300).clamp(90, 360); i++) {
      final x = (i * .75487766 + .03) % 1;
      final y = (i * .56984029 + .1) % 1;
      final center = Offset(w * (.5 + (x - .5) * (1 + .08 * pan)),
          y * h * .92 - 15 * settle - h * .085 * pan);
      final pulse = .5 + .5 * math.sin(18 * t + i * 9 + elapsed * 38);
      final bright = i % 13 == 0 && (x < .09 || x > .91 || y < .23 || y > .88);
      paint.color = (i.isEven ? Colors.white : _LitePainter._gold).withValues(
        alpha: (.24 + .6 * pulse) * (bright || x < .09 || x > .91 ? 1 : .48),
      );
      canvas.drawCircle(center, .5 + .85 * pulse, paint);
      if (bright) {
        final r = 2 + 3 * pulse;
        canvas.drawOval(
          Rect.fromCenter(center: center, width: r * 2, height: 1.2),
          paint,
        );
        canvas.drawOval(
          Rect.fromCenter(center: center, width: 1.3, height: r * 2.6),
          paint,
        );
      }
    }

    // A pair of meteors cross at different depths.
    for (final (start, x, y) in [(0.03, .85, .035), (.70, .48, .09)]) {
      final p = ((t - start) / .24).clamp(0.0, 1.0);
      if (p == 0 || p == 1) continue;
      final head = Offset(w * x - w * .46 * p, h * y + h * .24 * p);
      final tail = head + Offset(w * .17, -h * .089);
      final ink = _LitePainter._gold.withValues(alpha: math.sin(p * math.pi));
      canvas.drawLine(
        head,
        tail,
        Paint()
          ..strokeWidth = 1.7
          ..shader = ui.Gradient.linear(head, tail, [ink, ink.withAlpha(0)]),
      );
      canvas.drawCircle(head, 2, Paint()..color = ink);
    }

    if (pMinute > 0 && campus == Campus.pilani) {
      // Fireflies climb from the clock into the sky with each breath.
      final source = Offset(w / 2, h - (142 + extra) * scale);
      for (var i = 0; i < 54; i++) {
        final age = elapsed * 6 - i / 54;
        if (age <= 0) continue;
        final f = age % 1;
        final dx = math.sin(i * 713) * (.08 + .40 * f);
        final point = source + Offset(dx * w * math.sin(f * 2),
            -h * f * (.34 + .52 * (i * .618 % 1)));
        // Let the sparks fade as they cross the breathing instructions.
        final clear = ((point.dx - w / 2).abs() / math.min(252.0, w * .47)).clamp(.12, 1.0);
        final ink = _LitePainter._gold.withValues(alpha: .78 * clear * pan * math.sin(math.pi * f));
        canvas.drawCircle(point, 7, Paint()..shader = ui.Gradient.radial(
            point, 7, [ink.withAlpha((ink.a * 98).round()), ink.withAlpha(0)]));
        canvas.drawCircle(point, 1.45, paint..color = ink);
      }
    }
    canvas.save();
    canvas.translate(w / 2, h - extra * scale + (1 - settle) * 26);
    canvas.scale(scale);
    // Anchor distant scenery in world coordinates so it moves continuously
    // as the camera travels, without re-spacing lights, ripples or foliage.
    final edge = w / far / 2;
    final view = _Landscape(canvas, edge, settle, pMinute, elapsed, pan, extra, w / (2 * scale),
        cache: pan == 1 ? scenery : null);
    switch (campus) {
      case Campus.pilani:
        view.clockTower();
      case Campus.goa:
        view.bDome();
      case Campus.hyderabad:
        view.rockGarden();
    }
    view.quietSeat(campus);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CampusNight old) => old.scenery != scenery || old.near != near || old.foreground != foreground || old.focus != focus || old.campus != campus || old.motion != motion || old.still != still || old.minute != minute;
}
