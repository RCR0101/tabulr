import 'package:flutter/material.dart';

import '../../utils/area_accent.dart';
import '../../utils/design_constants.dart';

/// The tinted block at the top of a page that says what the page is about.
class AccentPanel extends StatelessWidget {
  const AccentPanel({
    super.key,
    required this.child,
    this.accent,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final Color? accent;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final color = accent ?? AreaAccent.of(context);
    return Material(
      color: Color.alphaBlend(
        color.withValues(alpha: 0.12),
        Theme.of(context).colorScheme.surface,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: AppDesign.cardBorderRadius(context),
        side: BorderSide(color: color.withValues(alpha: 0.35)),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// A person's first letter in a circle.
class InitialAvatar extends StatelessWidget {
  const InitialAvatar(this.name, {super.key, this.radius = 20});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final bare = name.replaceFirst(
      RegExp(r'^(dr|prof|mr|ms|mrs)\b\.?\s*', caseSensitive: false),
      '',
    );
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        backgroundColor: AreaAccent.of(context).withValues(alpha: 0.16),
        child: Text(
          bare.isEmpty ? '?' : bare[0].toUpperCase(),
          style: TextStyle(
            fontSize: radius * 0.85,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}
