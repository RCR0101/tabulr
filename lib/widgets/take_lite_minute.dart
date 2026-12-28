part of 'take_lite.dart';

class _LiteMinute extends StatelessWidget {
  const _LiteMinute(this.minute, this.elapsed, this.still, this.restart, this.place, this.horizontal);
  final _LitePlace place;
  final ValueNotifier<int> elapsed;
  final Animation<double> minute;
  final bool still;
  final VoidCallback restart;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final gold = place.accent;
    return ValueListenableBuilder<int>(
      valueListenable: elapsed,
      builder: (context, seconds, _) {
        final done = seconds == 60;
        final index = seconds ~/ 10;
        final title = done ? 'Distinction in Doing Nothing'
            : still ? 'Take it easy' : seconds % 10 < 4 ? 'Breathe in' : 'Breathe out';
        final screen = MediaQuery.sizeOf(context);
        final short = screen.height < 640;
        final diameter = horizontal
            ? (screen.height * .21).clamp(104.0, 184.0)
            : (screen.height * .157).clamp(104.0, 148.0);
        final dial = CustomPaint(
          painter: _LunarDial(minute, still, seconds, place),
          child: SizedBox.square(
            dimension: diameter,
            child: Center(child: done
                ? Icon(Icons.local_cafe_outlined, size: diameter * .32, color: gold)
                : SizedBox(width: diameter * .54, child: FittedBox(
                    fit: BoxFit.scaleDown, child: Text(
                    seconds == 0 ? '1:00' : '0:${(60 - seconds).toString().padLeft(2, '0')}',
                    style: TextStyle(color: Colors.white, fontSize: diameter * .18,
                        fontFeatures: const [ui.FontFeature.tabularFigures()]))))),
          ),
        );
        final align = horizontal ? TextAlign.left : TextAlign.center;
        final heading = Text(done ? 'LITE F000   /   COURSE COMPLETE' : place.heading,
            textAlign: align, style: TextStyle(color: gold, fontSize: horizontal ? 13 : 12,
                letterSpacing: 1.65, fontWeight: FontWeight.w700));
        final details = Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: horizontal ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
          if (horizontal) ...[heading, const SizedBox(height: 9)],
          AnimatedSwitcher(
            duration: Duration(milliseconds: still ? 0 : 500),
            child: Text(title, key: ValueKey(title), textAlign: align,
                style: TextStyle(fontFamily: 'SpaceGrotesk', fontSize: done ? 25 : horizontal ? 34 : 29,
                    height: 1.1, color: Colors.white, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 6),
          Semantics(liveRegion: true, child: Text(
              done ? 'Attendance 100%   ·   Credits 0   ·   Chai earned 1'
                  : place.notes[index], textAlign: align,
              style: TextStyle(color: const Color(0xffdee3ff), fontSize: horizontal ? 16 : 15))),
          if (done) ...[
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: gold,
                  foregroundColor: const Color(0xff101940), minimumSize: const Size(124, 48)),
              onPressed: restart,
              child: const Text('Another minute'),
            ),
          ],
        ]);
        if (horizontal) {
          return Center(child: SizedBox(width: diameter + 356, child: Row(children: [
            dial, const SizedBox(width: 24), Expanded(child: details),
          ])));
        }
        return Column(mainAxisSize: MainAxisSize.min, children: [
          heading, SizedBox(height: short ? 4 : 10), dial, details,
          const SizedBox(height: 10),
        ]);
      },
    );
  }
}

class _LunarDial extends CustomPainter {
  _LunarDial(this.minute, this.still, this.seconds, this.place)
      : super(repaint: still ? null : minute);
  final Animation<double> minute;
  final int seconds;
  final _LitePlace place;
  double get t => still ? seconds / 60 : minute.value;
  final bool still;

  @override
  void paint(Canvas c, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .41;
    final phase = t * 6 % 1;
    final breath = still ? .5 : Curves.easeInOut.transform(
        phase < .4 ? phase / .4 : (1 - phase) / .6);
    final gold = place.accent;
    final blue = place.ring;
    c.drawCircle(center, radius * 1.2, Paint()..shader = ui.Gradient.radial(
      center, radius * 1.2, [blue.withValues(alpha: .18 + breath * .21), blue.withAlpha(0)],
    ));
    final pen = Paint()..style = PaintingStyle.stroke;
    for (var i = 0; i < 3; i++) {
      c.drawCircle(center, radius * (.49 + .065 * i + breath * .31),
          pen..color = blue.withAlpha(156 - i * 38));
    }
    const start = -math.pi / 2;
    for (var i = 0; i < 60; i++) {
      final a = start + i * math.pi / 30;
      final major = i % 10 == 0;
      final point = center + Offset.fromDirection(a, radius);
      c.drawCircle(point, major ? 3.5 : 1.1,
          Paint()..color = i < t * 60 ? gold : blue.withAlpha(150));
      if (major && (i + 10) <= t * 60) {
        c.drawCircle(point, 7, pen..color = gold.withAlpha(120));
      }
    }
    if (!still && t < 1) {
      final moon = center + Offset.fromDirection(start + t * 2 * math.pi, radius);
      c.drawCircle(moon, 8, Paint()..color = gold);
      c.drawCircle(moon + const Offset(3, -3), 6.5, Paint()..color = place.night);
    }
  }

  @override
  bool shouldRepaint(_LunarDial old) => old.seconds != seconds || old.still != still || old.minute != minute;
}
