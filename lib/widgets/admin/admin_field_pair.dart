import 'package:flutter/material.dart';

/// Keeps related fields together without shrinking either control below its
/// readable width. Scale the breakpoint with the text, including on desktop.
class AdminFieldPair extends StatelessWidget {
  const AdminFieldPair({
    super.key,
    required this.first,
    required this.second,
    this.minWidth = 350,
    this.firstFlex = 1,
    this.secondFlex = 1,
  });
  final Widget first;
  final Widget second;
  final double minWidth;
  final int firstFlex;
  final int secondFlex;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      if (constraints.maxWidth < minWidth * scale) {
        return Column(
          spacing: 8,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, second],
        );
      }
      return Row(
        spacing: 8,
        children: [
          Expanded(flex: firstFlex, child: first),
          Expanded(flex: secondFlex, child: second),
        ],
      );
    },
  );
}
