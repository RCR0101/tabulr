part of 'timetable_grid.dart';

class _GridGeometry {
  const _GridGeometry({
    required this.vertical,
    required this.hours,
    required this.days,
    required this.leadWidth,
    required this.headerHeight,
    required this.columnExtent,
    required this.rowExtent,
    required this.needsHorizontalScroll,
  });

  final bool vertical;
  final List<int> hours;
  final List<DayOfWeek> days;
  final double leadWidth;
  final double headerHeight;
  final double columnExtent;
  final double rowExtent;
  final bool needsHorizontalScroll;

  int get columnCount => vertical ? days.length : hours.length;
  int get rowCount => vertical ? hours.length : days.length;
  double get bodyWidth => columnExtent * columnCount;
  double get bodyHeight => rowExtent * rowCount;
}

/// Hairlines only, so empty space reads as empty.
class _GridLinesPainter extends CustomPainter {
  const _GridLinesPainter({
    required this.columnExtent,
    required this.rowExtent,
    required this.columnCount,
    required this.rowCount,
    required this.color,
  });

  final double columnExtent;
  final double rowExtent;
  final int columnCount;
  final int rowCount;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint =
        Paint()
          ..color = color
          ..strokeWidth = 1.0
          ..isAntiAlias = false;

    for (int row = 1; row < rowCount; row++) {
      final y = row * rowExtent;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    for (int column = 1; column < columnCount; column++) {
      final x = column * columnExtent;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_GridLinesPainter old) =>
      old.columnExtent != columnExtent ||
      old.rowExtent != rowExtent ||
      old.columnCount != columnCount ||
      old.rowCount != rowCount ||
      old.color != color;
}
