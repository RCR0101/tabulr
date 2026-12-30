import 'package:flutter/material.dart';

/// A row that scrolls sideways when it doesn't fit, fading at an edge that has
/// more behind it. Without that, a row cut between two items looks complete.
class SidewaysRow extends StatefulWidget {
  final EdgeInsetsGeometry padding;
  final Widget child;

  const SidewaysRow({super.key, this.padding = EdgeInsets.zero, required this.child});

  /// [children] in one such row, [spacing] apart.
  SidewaysRow.of(
    List<Widget> children, {
    super.key,
    this.padding = EdgeInsets.zero,
    double spacing = 8,
  }) : child = Row(spacing: spacing, children: children);

  @override
  State<SidewaysRow> createState() => _SidewaysRowState();
}

class _SidewaysRowState extends State<SidewaysRow> {
  bool _before = false, _after = false;

  @visibleForTesting
  bool get fadesBefore => _before;
  @visibleForTesting
  bool get fadesAfter => _after;

  bool _update(ScrollMetrics at) {
    final before = at.extentBefore > 1, after = at.extentAfter > 1;
    if (mounted && (before != _before || after != _after)) {
      setState(() {
        _before = before;
        _after = after;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollMetricsNotification>(
    onNotification: (n) => _update(n.metrics),
    child: NotificationListener<ScrollUpdateNotification>(
      onNotification: (n) => _update(n.metrics),
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (box) {
          final edge = box.width < 1 ? 0.0 : (20 / box.width).clamp(0.0, .5);
          final rtl = Directionality.of(context) == TextDirection.rtl;
          final left = rtl ? _after : _before, right = rtl ? _before : _after;
          return LinearGradient(
            colors: [
              left ? Colors.transparent : Colors.black,
              Colors.black,
              Colors.black,
              right ? Colors.transparent : Colors.black,
            ],
            stops: [0, edge, 1 - edge, 1],
          ).createShader(box);
        },
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: widget.padding,
          child: widget.child,
        ),
      ),
    ),
  );
}
