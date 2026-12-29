import 'dart:math';

import 'package:flutter/material.dart';

/// Lets a page with fixed controls above a list scroll as a whole when it is
/// shorter than [minHeight]: a phone held sideways, or one with its keyboard up.
class ShortPage extends StatelessWidget {
  final double minHeight;
  final Widget child;

  const ShortPage({super.key, required this.minHeight, required this.child});

  // The same widgets at every height, so opening the keyboard keeps the focus.
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, space) => SingleChildScrollView(
      primary: false,
      child: SizedBox(
        height: max(minHeight, space.maxHeight),
        child: child,
      ),
    ),
  );
}
