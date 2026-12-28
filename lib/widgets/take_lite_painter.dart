part of 'take_lite.dart';

/// One finite timeline. The mark opens into the timetable, the free cells
/// join into a class, and a sleepy crescent lands in it.
class _LitePainter extends CustomPainter {
  _LitePainter({
    required this.place,
    required this.animation,
    required this.tiles,
    required this.rows,
    required this.gap,
  }) : super(repaint: animation);

  final _LitePlace place;
  final Animation<double> animation;
  final List<PrintTile> tiles;
  final int rows;
  final LiteBreak? gap;

  static const gridWidth = 270.0;
  static const _gold = Color(0xFFFFE19E);
  static const _blue = Color(0xFF637DFF);

  double _phase(
    double start,
    double end, [
    Curve curve = Curves.easeOutCubic,
  ]) => curve.transform(
    ((animation.value - start) / (end - start)).clamp(0.0, 1.0),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final center = bounds.center;
    final pitch =
        math.min(gridWidth, size.width - 46) / DayOfWeek.values.length;
    final step = (size.height - 50) / rows;
    final gridLeft = center.dx - pitch * 3;
    Rect slot(int day, int hour, int length) => Rect.fromLTWH(
      gridLeft + day * pitch + 2,
      34 + (hour - 1) * step + 1.5,
      pitch - 4,
      length * step - 3,
    );
    final rest = gap;
    final target =
        rest == null
            ? Rect.fromCenter(center: center, width: 52, height: 52)
            : slot(rest.day.index, rest.start, rest.length);
    final wake = _phase(.43, .68);
    final burst = _phase(.02, .39, Curves.easeInOutCubic);
    if (burst < 1) {
      for (var i = 0; i < 28; i++) {
        final angle = i * math.pi / 14 + burst * 1.55;
        final radius = (30 + burst * 100) * (1 + .18 * math.sin(i * 13));
        final point = center + Offset.fromDirection(angle, radius);
        _spark(
          canvas,
          point,
          (i.isEven ? 3.1 : 1.6) * math.sin(burst * math.pi),
          i % 3 == 0 ? _gold : Colors.white,
        );
      }
    }

    final open = _phase(.07, .24);
    final expand = _phase(.18, .45, Curves.easeInOutCubic);
    // Keep the mark complete even for a week of merged, all-day classes.
    final fade = 1 - _phase(.16, .32);
    Offset origin(int x, int y) =>
        center +
        Offset((x - 2) * 16, (y - 1.5) * 16) * (1 + .13 * open * (1 - expand));
    if (fade > 0) {
      for (final (y, (from, to)) in TabulrMark.rows.indexed) {
        for (var x = from; x <= to; x++) {
          final rect = Rect.fromCenter(
            center: origin(x, y),
            width: 13,
            height: 13,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(3.8)),
            Paint()
              ..color = TabulrMark.tileColor(
                x,
                y,
                dark: true,
              ).withValues(alpha: fade),
          );
        }
      }
    }

    // Split each square into several cells with staggered, curved paths.
    // All copies coincide exactly at rest, so the first frame is Tabulr's mark.
    final paint = Paint();
    for (final tile in tiles) {
      final y = ((tile.start + tile.end - 2) * 1.5 / (rows - 1)).round();
      final (from, last) = TabulrMark.rows[y];
      final x = (tile.day * .8).round().clamp(from, last);
      final start = origin(x, y);
      final to = slot(tile.day, tile.start, tile.end - tile.start + 1);
      final delay = (tile.day + tile.start / rows * 3) * .012;
      final t = _phase(.16 + delay, .46 + delay, Curves.easeInOutCubic);
      if (t == 0) continue;
      final arc = math.sin(t * math.pi);
      final here =
          Offset.lerp(start, to.center, t)! +
          Offset((y - 1.5) * 7, (x - 2) * 6) * arc;
      final rect = Rect.fromCenter(
        center: here,
        width: 13 + (to.width - 13) * t,
        height: 13 + (to.height - 13) * t,
      );
      final tint = tile.fill;
      final color =
          tint == null
              ? const Color(0xFF293967)
              : Color.lerp(tint, Colors.white, .30)!;
      paint.color =
          Color.lerp(TabulrMark.tileColor(x, y, dark: true), color, t)!;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(3.8)),
        paint,
      );
    }

    if (animation.value <= .34) return;
    final land = _phase(.57, .78, Curves.easeOutBack);
    final sweep = _phase(.47, .72);
    final moon = target.center;
    final bloom = math.sin(math.pi * _phase(.48, .93, Curves.linear));
    canvas.drawCircle(
      moon,
      43 + 18 * bloom,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _blue.withValues(alpha: .50 * wake),
            _blue.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: moon, radius: 43 + 18 * bloom)),
    );

    final block = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: moon,
        width: target.width * math.sqrt(sweep),
        height: target.height * sweep,
      ),
      Radius.circular(rest == null ? 26 : 6),
    );
    canvas.drawRRect(
      block,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [place.ring, place.tile, place.shade],
        ).createShader(target),
    );
    canvas.drawRRect(
      block,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFFA9C5FF).withValues(alpha: sweep),
    );
    // A shooting star curves into the selected gap just before moonrise.
    final fly = _phase(.34, .62, Curves.easeInOutCubic);
    if (fly > 0 && fly < 1) {
      for (int i = 24; i >= 0; i--) {
        final f = (fly - i * .009).clamp(0.0, 1.0);
        final d =
            Offset.lerp(const Offset(-12, 160), moon, f)! -
            Offset(0, math.sin(f * math.pi) * 70);
        final a = (1 - i / 25) * math.sin(fly * math.pi);
        canvas.drawCircle(
          d,
          3 * a,
          Paint()..color = _gold.withValues(alpha: a),
        );
        if (i == 0) _spark(canvas, d, 10 * a, Colors.white);
      }
    }
    if (land <= 0) return;

    final r = math.min(12.0, target.width * .33);
    final bob = math.sin(_phase(.68, 1, Curves.linear) * math.pi);
    canvas.save();
    canvas.translate(moon.dx, moon.dy + 14 * (1 - land) - 2 * bob);
    canvas.scale(land);
    canvas.rotate(-.45 * (1 - land) - .10 * bob);
    // A short gap still gets a legible moon without covering neighbouring classes.
    if (target.height < r * 2.6) {
      canvas.drawCircle(
        Offset.zero,
        r + 3,
        Paint()..color = place.tile,
      );
    }
    final crescent =
        Path()
          ..moveTo(r * .28, -r * .96)
          ..arcToPoint(
            Offset(r * .98, r * .19),
            radius: Radius.circular(r),
            largeArc: true,
            clockwise: false,
          )
          ..arcToPoint(
            Offset(r * .28, -r * .96),
            radius: Radius.circular(.83 * r),
          );
    canvas.drawPath(crescent, Paint()..color = _gold);
    _spark(canvas, Offset(.78 * r, -.72 * r), 3.4 + bob, Colors.white);
    canvas.restore();

    // Tiny four-point glints ripple out on landing, then come to rest.
    for (var i = 0; i < 8; i++) {
      final p = _phase(.58 + i * .012, .91 + i * .012, Curves.linear);
      final angle = (i + .5) * math.pi / 4;
      final distance =
          8 + (i.isEven ? 31 : 47) * Curves.easeOutQuad.transform(p);
      _spark(
        canvas,
        moon + Offset.fromDirection(angle, distance),
        (i.isEven ? 4.5 : 3) * math.sin(math.pi * p),
        i.isEven ? _gold : Colors.white,
      );
    }
  }

  void _spark(Canvas canvas, Offset pt, double r, Color color) {
    if (r < .05) return;
    final star = Path()..moveTo(pt.dx, pt.dy - r);
    for (final v in [
      Offset(r, 0),
      Offset(0, r),
      Offset(-r, 0),
      Offset(0, -r),
    ]) {
      star.quadraticBezierTo(pt.dx, pt.dy, pt.dx + v.dx, pt.dy + v.dy);
    }
    canvas.drawPath(star, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LitePainter old) =>
      old.tiles != tiles ||
      old.animation != animation ||
      old.rows != rows ||
      old.gap != gap;
}
