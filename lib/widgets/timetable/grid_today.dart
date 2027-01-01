part of 'timetable_grid.dart';

/// The part of a day showing while it opens. Null is all of it, and lets a class
/// sliding in cross the day's edge.
class _Unrolled extends CustomClipper<Rect> {
  const _Unrolled(this.width);
  final double? width;

  @override
  Rect getClip(Size size) => width == null
      ? Rect.largest
      : Rect.fromLTWH(0, 0, width!, size.height);

  @override
  bool shouldReclip(_Unrolled old) => old.width != width;
}

/// The current-time rule. Owns its own ticker so advancing it repaints only
/// this line, not the grid of course blocks behind it.
class _NowIndicator extends StatefulWidget {
  const _NowIndicator({required this.geo, required this.color, required this.now});

  final DateTime Function() now;

  final _GridGeometry geo;
  final Color color;

  @override
  State<_NowIndicator> createState() => _NowIndicatorState();
}

class _NowIndicatorState extends State<_NowIndicator> {
  late Timer _ticker;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = widget.now();
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _now = widget.now());
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  /// Distance along the hour axis for the current time, or null when outside
  /// teaching hours. Hour 1 starts at 08:00.
  double? _offset() {
    final geo = widget.geo;
    final today = _todayOfWeek(_now);
    if (today == null || !geo.days.contains(today)) return null;

    final minutesSinceFirstHour = (_now.hour * 60 + _now.minute) - 8 * 60;
    if (minutesSinceFirstHour < 0) return null;

    final hour = minutesSinceFirstHour ~/ 60;
    if (hour >= geo.hours.length) return null;

    return geo.hourAt(hour) + geo.hourExtent(hour) * (minutesSinceFirstHour % 60) / 60;
  }

  @override
  Widget build(BuildContext context) {
    final offset = _offset();
    if (offset == null) return const SizedBox.shrink();
    final geo = widget.geo;
    final today = _todayOfWeek(_now);
    final todayIdx = geo.days.indexOf(today!); // or there is no offset
    const dotSize = 7.0;
    // Only across today: it is not that time on the other days.
    final along = geo.dayExtent(todayIdx);
    return Positioned(
      top: geo.vertical ? offset - dotSize / 2 : geo.dayAt(todayIdx),
      left: geo.vertical ? geo.dayAt(todayIdx) : offset - dotSize / 2,
      width: geo.vertical ? along : dotSize,
      height: geo.vertical ? dotSize : along,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: geo.vertical ? (dotSize - 1.5) / 2 : 0,
                left: geo.vertical ? 0 : (dotSize - 1.5) / 2,
                width: geo.vertical ? along : 1.5,
                height: geo.vertical ? 1.5 : along,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: widget.color),
                ),
              ),
              Positioned(
                  left: geo.vertical ? 1 - dotSize / 2 : 0,
                  top: geo.vertical ? 0 : 1 - dotSize / 2,
                  width: dotSize,
                  height: dotSize,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: widget.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
