part of 'timetable_grid.dart';

class _GridGeometry {
  _GridGeometry({
    required this.vertical,
    required this.hours,
    required this.days,
    required this.leadWidth,
    required this.headerHeight,
    required this.thin,
    required double thinExtent,
    required this.fullHour,
    required List<double> dayExtents,
    required this.needsHorizontalScroll,
    this.opensDays = false,
  }) : _hourEdges = _edges([for (final h in hours) thin.contains(h) ? thinExtent : fullHour]),
       _dayEdges = _edges(dayExtents);

  final bool vertical;
  final List<int> hours;
  final List<DayOfWeek> days;
  final double leadWidth;
  final double headerHeight;
  final bool needsHorizontalScroll;

  /// A phone's week, whose days change width as they open.
  final bool opensDays;

  /// Hours nobody has a class in, drawn as strips so the others get the space.
  final Set<int> thin;

  /// How long an hour with a class is.
  final double fullHour;
  final List<double> _hourEdges, _dayEdges;

  static List<double> _edges(Iterable<double> extents) {
    var at = 0.0;
    return [0, for (final extent in extents) at += extent];
  }

  // By place in [hours] and [days]: where each starts, and how far it goes.
  double hourAt(int i) => _hourEdges[i];
  double hourExtent(int i) => _hourEdges[i + 1] - _hourEdges[i];
  double dayAt(int i) => _dayEdges[i];
  double dayExtent(int i) => _dayEdges[i + 1] - _dayEdges[i];

  double get bodyWidth => (vertical ? _dayEdges : _hourEdges).last;
  double get bodyHeight => (vertical ? _hourEdges : _dayEdges).last;

  /// One hour of one day, on the whole grid.
  Rect cell(int day, int hour) => vertical
      ? Rect.fromLTWH(dayAt(day), hourAt(hour), dayExtent(day), hourExtent(hour))
      : Rect.fromLTWH(hourAt(hour), dayAt(day), hourExtent(hour), dayExtent(day));
}

/// One day's empty hours, each a faint tile the shape of a class.
class _TilesPainter extends CustomPainter {
  const _TilesPainter({required this.tiles, required this.color});

  final List<RRect> tiles;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (final tile in tiles) {
      canvas.drawRRect(tile, paint);
    }
  }

  /// The "+" of an empty hour is underneath.
  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_TilesPainter old) =>
      old.color != color || !listEquals(old.tiles, tiles);
}
