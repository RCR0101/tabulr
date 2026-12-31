import 'package:flutter/material.dart';

import '../../utils/design_constants.dart';
import 'hover_nudge.dart';

/// One activation surface with optional independent controls inside. The row
/// owns its insets so the whole padded area responds to pointer and keyboard.
class AppActionRow extends StatefulWidget {
  const AppActionRow({
    super.key,
    required this.onTap,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    this.expanded,
    this.selected,
    this.borderRadius,
  });

  final VoidCallback? onTap;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool? expanded;
  final bool? selected;
  final BorderRadius? borderRadius;

  @override
  State<AppActionRow> createState() => _AppActionRowState();
}

class _AppActionRowState extends State<AppActionRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: widget.onTap != null,
    expanded: widget.expanded,
    selected: widget.selected,
    child: InkWell(
      onTap: widget.onTap,
      onHover: (hovered) => setState(() => _hovered = hovered),
      hoverDuration: AppDesign.motionFast,
      borderRadius: widget.borderRadius ?? AppDesign.innerBorderRadius(context),
      child: HoverScope(
        hovered: _hovered,
        child: Padding(padding: widget.padding, child: widget.child),
      ),
    ),
  );
}

/// A short, selectable label in a toolbar or schedule editor. Keeps the
/// painted shape and ink identical, including when the theme changes.
class AppChoiceButton extends StatelessWidget {
  const AppChoiceButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  }) : _dense = false,
       accent = null;

  const AppChoiceButton.dense({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.accent,
  }) : _dense = true;

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool _dense;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = accent ?? scheme.primary;
    final radius = AppDesign.chipBorderRadius(context);
    return Material(
      color: selected ? color.withValues(alpha: .14) : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side:
            _dense
                ? BorderSide(
                  color:
                      selected
                          ? color.withValues(alpha: .5)
                          : scheme.outline.withValues(alpha: .2),
                )
                : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: AppActionRow(
        selected: selected,
        onTap: onTap,
        borderRadius: radius,
        padding:
            _dense
                ? const EdgeInsets.symmetric(horizontal: 6, vertical: 4)
                : const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Text(
          label,
          style: TextStyle(
            fontSize: _dense ? 11 : 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? color : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
