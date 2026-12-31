import 'package:flutter/material.dart';

import '../../utils/design_constants.dart';

/// Tells what is inside a pressable row that the pointer is on the row.
class HoverScope extends InheritedWidget {
  const HoverScope({super.key, required this.hovered, required super.child});

  final bool hovered;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HoverScope>()?.hovered ??
      false;

  @override
  bool updateShouldNotify(HoverScope old) => old.hovered != hovered;
}

/// The arrow at the end of a row that opens something. It leans that way while
/// the pointer is anywhere on the row.
class HoverNudge extends StatelessWidget {
  const HoverNudge({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSlide(
    offset: HoverScope.of(context) ? const Offset(0.18, 0) : Offset.zero,
    duration:
        MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppDesign.motionFast,
    curve: Curves.easeOut,
    child: child,
  );
}
