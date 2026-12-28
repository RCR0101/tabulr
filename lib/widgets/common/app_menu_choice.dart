import 'package:flutter/material.dart';

import '../../utils/design_constants.dart';

/// A single-choice row. PopupMenuButton.initialValue paints a full-width
/// rectangle outside the item, so selection and ink share a local Material.
class AppMenuChoice<T> extends PopupMenuItem<T> {
  AppMenuChoice({
    super.key,
    required super.value,
    required String label,
    required this.selected,
    this.icon,
    super.height,
  }) : super(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text(label));

  final bool selected;
  final IconData? icon;

  @override
  PopupMenuItemState<T, AppMenuChoice<T>> createState() => _AppMenuChoiceState<T>();
}

class _AppMenuChoiceState<T> extends PopupMenuItemState<T, AppMenuChoice<T>> {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Material(
        color: widget.selected ? scheme.primaryContainer : Colors.transparent,
        borderRadius: AppDesign.innerBorderRadius(context),
        clipBehavior: Clip.antiAlias,
        child: Semantics(selected: widget.selected, child: super.build(context)),
      ),
    );
  }

  @override
  Widget buildChild() {
    final scheme = Theme.of(context).colorScheme;
    return Row(children: [
      if (widget.icon != null) ...[
        Icon(widget.icon, size: 18,
            color: widget.selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant),
        const SizedBox(width: 10),
      ],
      Expanded(child: DefaultTextStyle.merge(
        style: TextStyle(
          color: widget.selected ? scheme.onPrimaryContainer : scheme.onSurface,
          fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w400,
        ),
        child: widget.child!,
      )),
      const SizedBox(width: 12),
      if (widget.selected) Icon(Icons.check_rounded, size: 18, color: scheme.onPrimaryContainer)
      else const SizedBox(width: 18),
    ]);
  }
}
