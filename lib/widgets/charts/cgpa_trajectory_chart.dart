import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/cgpa_data.dart';

/// SGPA bars with the CGPA as a line, on one 0-10 scale. [targetCgpa] adds a
/// dashed goal line. The figures sit above the plot; tap or hover a semester to
/// change them.
class CgpaTrajectoryChart extends StatefulWidget {
  const CgpaTrajectoryChart({
    super.key,
    required this.points,
    this.targetCgpa,
    this.unit = 'units',
    this.height = 240,
  });

  final List<CgpaTrajectoryPoint> points;
  final double? targetCgpa;

  /// What credits are counted in, for the readout ('units' or 'hours').
  final String unit;
  final double height;

  static Color barColorOf(ColorScheme s) => s.primary.withValues(alpha: 0.38);
  static Color lineColorOf(ColorScheme s) => s.tertiary;
  static Color targetColorOf(ColorScheme s) =>
      s.onSurface.withValues(alpha: 0.6);

  @override
  State<CgpaTrajectoryChart> createState() => _CgpaTrajectoryChartState();
}

class _CgpaTrajectoryChartState extends State<CgpaTrajectoryChart> {
  /// The semester the readout describes; null means the latest.
  int? _selected;

  int get _index =>
      (_selected ?? widget.points.length - 1).clamp(0, widget.points.length - 1);

  void _selectAt(double dx, double width) {
    final i = _TrajectoryPainter.slotAt(dx, width, widget.points.length);
    if (i != null && i != _selected) setState(() => _selected = i);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    if (widget.points.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text(
            'Add graded semesters to see your trajectory.',
            style: TextStyle(color: scheme.onSurface.withValues(alpha: 0.7)),
          ),
        ),
      );
    }
    final p = widget.points[_index];
    void step(int by) => setState(() {
      _selected = (_index + by).clamp(0, widget.points.length - 1);
    });
    final muted = scheme.onSurface.withValues(alpha: 0.7);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The readable values: text inks, never the series colours.
        CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () => step(-1),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () => step(1),
          },
          child: Row(
            children: [
              IconButton(
                tooltip: 'Previous semester',
                onPressed: _index > 0 ? () => step(-1) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  excludeSemantics: true,
                  label:
                      '${p.semester}, SGPA ${p.sgpa.toStringAsFixed(2)}, CGPA ${p.cumulativeCgpa.toStringAsFixed(2)}, ${p.credits.toStringAsFixed(0)} ${widget.unit}',
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: p.semester,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(
                          text: '  SGPA ',
                          style: TextStyle(color: muted),
                        ),
                        TextSpan(
                          text: p.sgpa.toStringAsFixed(2),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(
                          text: '  ·  CGPA ',
                          style: TextStyle(color: muted),
                        ),
                        TextSpan(
                          text: p.cumulativeCgpa.toStringAsFixed(2),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(
                          text:
                              '  ·  ${p.credits.toStringAsFixed(0)} ${widget.unit}',
                          style: TextStyle(color: muted),
                        ),
                      ],
                    ),
                    style: text.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next semester',
                onPressed: _index < widget.points.length - 1
                    ? () => step(1)
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              onHover: (e) => _selectAt(e.localPosition.dx, w),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                // A whole column is the hit target, not the 8px dot.
                onTapDown: (d) => _selectAt(d.localPosition.dx, w),
                onHorizontalDragUpdate: (d) => _selectAt(d.localPosition.dx, w),
                child: SizedBox(
                  height: widget.height,
                  width: w,
                  child: CustomPaint(
                    painter: _TrajectoryPainter(
                      points: widget.points,
                      selected: _index,
                      targetCgpa: widget.targetCgpa,
                      barColor: CgpaTrajectoryChart.barColorOf(scheme),
                      lineColor: CgpaTrajectoryChart.lineColorOf(scheme),
                      targetColor: CgpaTrajectoryChart.targetColorOf(scheme),
                      surfaceColor: scheme.surfaceContainerLow,
                      gridColor: scheme.onSurface.withValues(alpha: 0.08),
                      guideColor: scheme.onSurface.withValues(alpha: 0.06),
                      axisTextColor: muted,
                      strongTextColor: scheme.onSurface,
                      fontFamily: DefaultTextStyle.of(context).style.fontFamily,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _TrajectoryPainter extends CustomPainter {
  _TrajectoryPainter({
    required this.points,
    required this.selected,
    required this.targetCgpa,
    required this.barColor,
    required this.lineColor,
    required this.targetColor,
    required this.surfaceColor,
    required this.gridColor,
    required this.guideColor,
    required this.axisTextColor,
    required this.strongTextColor,
    required this.fontFamily,
  });

  final List<CgpaTrajectoryPoint> points;
  final int selected;
  final double? targetCgpa;
  final Color barColor;
  final Color lineColor;
  final Color targetColor;
  final Color surfaceColor;
  final Color gridColor;
  final Color guideColor;
  final Color axisTextColor;
  final Color strongTextColor;
  final String? fontFamily;

  static const double _maxScale = 10.0;
  static const double _topPad = 8;
  static const double _bottomPad = 22;
  static const double _leftPad = 24;

  /// Which semester column [dx] falls in, or null left of the plot.
  static int? slotAt(double dx, double width, int count) {
    if (count == 0 || dx < _leftPad) return null;
    final slot = (width - _leftPad) / count;
    return ((dx - _leftPad) / slot).floor().clamp(0, count - 1);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final chartH = size.height - _topPad - _bottomPad;
    final chartW = size.width - _leftPad;
    if (chartH <= 0 || chartW <= 0) return;

    double yFor(double v) => _topPad + chartH * (1 - v / _maxScale);
    final slot = chartW / points.length;
    double cx(int i) => _leftPad + slot * (i + 0.5);

    // Selected column: a faint full-height band, behind everything.
    canvas.drawRect(
      Rect.fromLTRB(
        cx(selected) - slot / 2,
        _topPad,
        cx(selected) + slot / 2,
        yFor(0),
      ),
      Paint()..color = guideColor,
    );

    // Recessive solid gridlines + axis labels at 0/2/4/6/8/10.
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var g = 0; g <= 10; g += 2) {
      final y = yFor(g.toDouble());
      canvas.drawLine(Offset(_leftPad, y), Offset(size.width, y), gridPaint);
      _text(canvas, '$g', Offset(0, y - 7), axisTextColor, 10,
          width: _leftPad - 6, align: TextAlign.right);
    }

    // SGPA bars: anchored to the baseline, 4px rounded data end. The
    // selected one is full strength so the readout has a visible subject.
    final barW = (slot * 0.56).clamp(6.0, 40.0);
    for (var i = 0; i < points.length; i++) {
      final color = i == selected ? barColor.withValues(alpha: 0.75) : barColor;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(
            cx(i) - barW / 2,
            yFor(points[i].sgpa),
            cx(i) + barW / 2,
            yFor(0),
          ),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        Paint()..color = color,
      );
      _text(
        canvas,
        points[i].semester,
        Offset(cx(i) - slot / 2, size.height - _bottomPad + 6),
        i == selected ? strongTextColor : axisTextColor,
        10,
        width: slot,
        align: TextAlign.center,
        bold: i == selected,
      );
    }

    // Target: a dashed reference line; its value is in the legend.
    final target = targetCgpa;
    if (target != null && target > 0 && target <= _maxScale) {
      final y = yFor(target);
      final p = Paint()
        ..color = targetColor
        ..strokeWidth = 1.5;
      const dash = 6.0, gap = 4.0;
      for (var x = _leftPad; x < size.width; x += dash + gap) {
        canvas.drawLine(
          Offset(x, y),
          Offset((x + dash).clamp(0, size.width), y),
          p,
        );
      }
    }

    // Cumulative CGPA: 2px line, dots with a 2px surface ring so they sit
    // cleanly on bars in either theme.
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final o = Offset(cx(i), yFor(points[i].cumulativeCgpa));
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    for (var i = 0; i < points.length; i++) {
      final o = Offset(cx(i), yFor(points[i].cumulativeCgpa));
      final r = i == selected ? 5.5 : 4.0;
      canvas.drawCircle(o, r + 2, Paint()..color = surfaceColor);
      canvas.drawCircle(o, r, Paint()..color = lineColor);
    }
  }

  void _text(
    Canvas canvas,
    String s,
    Offset at,
    Color color,
    double size, {
    required double width,
    TextAlign align = TextAlign.left,
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          fontFamily: fontFamily,
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: width);
    final dx = switch (align) {
      TextAlign.center => at.dx + (width - tp.width) / 2,
      TextAlign.right => at.dx + width - tp.width,
      _ => at.dx,
    };
    tp.paint(canvas, Offset(dx, at.dy));
  }

  @override
  bool shouldRepaint(_TrajectoryPainter old) =>
      old.points != points ||
      old.selected != selected ||
      old.targetCgpa != targetCgpa ||
      old.fontFamily != fontFamily ||
      old.barColor != barColor ||
      old.axisTextColor != axisTextColor;
}
