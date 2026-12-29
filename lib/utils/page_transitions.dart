import 'package:flutter/material.dart';
import 'design_constants.dart';

class FadeSlidePageRoute<T> extends PageRouteBuilder<T> {
  final Widget page;

  FadeSlidePageRoute({required this.page, super.settings})
    : super(
        pageBuilder: (context, animation, secondaryAnimation) => page,
        transitionDuration: AppDesign.motionStandard,
        reverseTransitionDuration: AppDesign.motionFast,
        transitionsBuilder: _fadeSlide(const Offset(0.025, 0)),
      );
}

/// Opens a timetable from its card with composited transforms only.
class ExpandPageRoute<T> extends PageRouteBuilder<T> {
  final Widget page;
  ExpandPageRoute({required this.page, super.settings})
    : super(
        pageBuilder: (context, animation, secondaryAnimation) => page,
        transitionDuration: AppDesign.motionEmphasized,
        reverseTransitionDuration: AppDesign.motionStandard,
        transitionsBuilder: _fadeSlide(const Offset(0, 0.018), scale: 0.985),
      );
}

RouteTransitionsBuilder _fadeSlide(Offset begin, {double? scale}) => (
  context,
  animation,
  secondaryAnimation,
  child,
) {
  if (MediaQuery.disableAnimationsOf(context)) return child;
  final curved = CurvedAnimation(
    parent: animation,
    curve: AppDesign.curveStandard,
    reverseCurve: Curves.easeInCubic,
  );
  return FadeTransition(
    opacity: curved,
    child: SlideTransition(
      position: Tween<Offset>(begin: begin, end: Offset.zero).animate(curved),
      child:
          scale == null
              ? child
              : ScaleTransition(
                scale: Tween<double>(begin: scale, end: 1).animate(curved),
                child: child,
              ),
    ),
  );
};
