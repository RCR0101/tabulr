import 'package:flutter/material.dart';

/// Something on a day. Hours count from 1, at 8 AM.
typedef DaySpan = ({double start, double hours, Color color});

/// One day of the week print, for a day's tab.
class DayTiles extends StatelessWidget {
  const DayTiles({
    super.key,
    required this.spans,
    required this.lastHour,
    this.hour = 4.2,
    this.width = 22,
  });

  final List<DaySpan> spans;
  final int lastHour;

  /// How tall an hour is.
  final double hour;
  final double width;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget tile(double start, double hours, Color color) => Positioned(
      top: (start - 1) * hour,
      left: 0,
      right: 0,
      height: hours * hour - 1.2,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(1.5),
        ),
      ),
    );
    return SizedBox(
      width: width,
      height: lastHour * hour,
      child: Stack(
        children: [
          for (var h = 1; h <= lastHour; h++)
            tile(h * 1.0, 1, scheme.onSurface.withValues(alpha: 0.09)),
          for (final s in spans) tile(s.start, s.hours, s.color),
          // An hour with two things in it.
          for (var h = 1; h <= lastHour; h++)
            if (spans
                    .where((s) => s.start < h + 1 && s.start + s.hours > h)
                    .length >
                1)
              tile(h * 1.0, 1, scheme.error),
        ],
      ),
    );
  }
}
