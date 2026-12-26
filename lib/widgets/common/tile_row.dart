import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show BoxParentData;

import '../../utils/design_constants.dart';

/// A row whose selected child sits on a solid tile, which slides to the next
/// choice. Each child colours its own text.
class TileRow extends StatefulWidget {
  const TileRow({
    super.key,
    required this.selected,
    required this.color,
    required this.children,
    this.from,
    this.shape,
  });

  final int selected;
  final Color color;
  final List<Widget> children;

  /// Where the tile slides in from when the row first appears.
  final int? from;

  /// The tile's place inside a child; all of it by default.
  final Rect Function(Rect child)? shape;

  @override
  State<TileRow> createState() => _TileRowState();
}

class _TileRowState extends State<TileRow> with SingleTickerProviderStateMixin {
  late final _slide = AnimationController(
    vsync: this,
    duration: AppDesign.animDurationNormal,
    value: 1,
  );
  late final _curve = CurvedAnimation(
    parent: _slide,
    curve: AppDesign.curveStandard,
  );
  final _keys = <GlobalKey>[];
  late int _from = widget.from ?? widget.selected;
  Color? _fromColor;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started && _from != widget.selected) _go();
    _started = true;
  }

  @override
  void didUpdateWidget(TileRow old) {
    super.didUpdateWidget(old);
    if (old.selected == widget.selected) return;
    _from = old.selected;
    _fromColor = old.color;
    _go();
  }

  void _go() =>
      MediaQuery.disableAnimationsOf(context)
          ? _slide.value = 1
          : _slide.forward(from: 0);

  @override
  void dispose() {
    _curve.dispose();
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    while (_keys.length < widget.children.length) {
      _keys.add(GlobalKey());
    }
    return CustomPaint(
      painter: _TilePainter(
        slide: _curve,
        from: _from,
        to: widget.selected,
        count: widget.children.length,
        keys: _keys,
        fromColor: _fromColor ?? widget.color,
        color: widget.color,
        radius: AppDesign.innerBorderRadius(context),
        shape: widget.shape,
      ),
      child: Row(
        children: [
          for (final (i, child) in widget.children.indexed)
            KeyedSubtree(key: _keys[i], child: child),
        ],
      ),
    );
  }
}

class _TilePainter extends CustomPainter {
  _TilePainter({
    required this.slide,
    required this.from,
    required this.to,
    required this.count,
    required this.keys,
    required this.fromColor,
    required this.color,
    required this.radius,
    required this.shape,
  }) : super(repaint: slide);

  final Animation<double> slide;
  final int from, to, count;
  final List<GlobalKey> keys;
  final Color fromColor, color;
  final BorderRadius radius;
  final Rect Function(Rect)? shape;

  Rect? _rect(int i) {
    if (i < 0 || i >= count) return null;
    final box = keys[i].currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    // The child's place in the row, which is laid out before this paints.
    final at = (box.parentData as BoxParentData?)?.offset ?? Offset.zero;
    final rect = at & box.size;
    return shape?.call(rect) ?? rect;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final end = _rect(to);
    if (end == null) return;
    final t = slide.value;
    canvas.drawRRect(
      radius.toRRect(Rect.lerp(_rect(from) ?? end, end, t)!),
      Paint()..color = Color.lerp(fromColor, color, t)!,
    );
  }

  @override
  bool shouldRepaint(_TilePainter old) =>
      old.to != to ||
      old.from != from ||
      old.count != count ||
      old.color != color ||
      old.radius != radius;
}
