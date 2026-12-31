import 'package:flutter/material.dart';

import '../../utils/design_constants.dart';

enum TabulrSurfaceLevel { canvas, panel, raised }

/// The app's surfaces. Use spacing or dividers inside one instead of nesting
/// cards.
class TabulrSurface extends StatelessWidget {
  const TabulrSurface({
    super.key,
    required this.child,
    this.level = TabulrSurfaceLevel.panel,
    this.padding,
    this.borderRadius,
    this.clipBehavior = Clip.antiAlias,
    this.onTap,
    this.borderColor,
  });

  final Widget child;
  final TabulrSurfaceLevel level;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final Clip clipBehavior;

  /// Makes the whole surface clickable. An InkWell around it would be hidden.
  final VoidCallback? onTap;

  /// Marks a surface as the one picked.
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = borderRadius ?? AppDesign.cardBorderRadius(context);
    final color = switch (level) {
      TabulrSurfaceLevel.canvas => scheme.surface,
      TabulrSurfaceLevel.panel => AppDesign.cardColor(context),
      TabulrSurfaceLevel.raised => scheme.surfaceContainer,
    };

    final content =
        padding == null ? child : Padding(padding: padding!, child: child);

    // The colour is painted by a Material so ink and ListTile backgrounds
    // inside a surface land on it instead of being hidden behind it.
    final Widget surface = Material(
      color: color,
      clipBehavior: clipBehavior,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side:
            borderColor == null
                ? BorderSide.none
                : BorderSide(color: borderColor!),
      ),
      child: onTap == null
          ? content
          : Semantics(
              button: true,
              child: InkWell(
                onTap: onTap,
                hoverDuration: AppDesign.motionFast,
                child: content,
              ),
            ),
    );

    if (level != TabulrSurfaceLevel.raised) return surface;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(
              alpha:
                  Theme.of(context).brightness == Brightness.dark ? 0.18 : 0.06,
            ),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: surface,
    );
  }
}
