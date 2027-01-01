import 'package:flutter/material.dart';
import '../../utils/design_constants.dart';

/// Shared pieces of the generator's constraints panel.

/// One removable entry in a list of things to avoid.
class RemovableChip extends StatelessWidget {
  const RemovableChip({
    super.key,
    required this.label,
    required this.onRemove,
    this.tint,
  });

  final String label;
  final VoidCallback onRemove;

  /// Background tint. Defaults to the primary colour; the lab and instructor
  /// lists use the error colour to read as exclusions.
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Chip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      deleteIcon: const Icon(Icons.close, size: 16),
      onDeleted: onRemove,
      backgroundColor: (tint ?? scheme.primary).withValues(alpha: 0.1),
      deleteIconColor: AppDesign.danger(context),
    );
  }
}

/// Advanced opt-in that hardens a soft intent into a hard filter. Deliberately
/// blunt about the consequence: a required constraint can return nothing.
class RequireToggle extends StatelessWidget {
  const RequireToggle({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final color = value
        ? AppDesign.warning(context)
        : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: AppDesign.buttonBorderRadius(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Icon(Icons.lock_outline, size: 15, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                value
                    ? 'Must have. You may get no timetables'
                    : 'Must have this',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: value ? FontWeight.w600 : FontWeight.normal,
                  color: color,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Switch(
              value: value,
              onChanged: onChanged,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ],
        ),
      ),
    );
  }
}

/// One preference: what it is on the left, its control on the right, or under it
/// where there is no room. Every preference on the page has this shape.
class ConstraintRow extends StatelessWidget {
  const ConstraintRow({
    super.key,
    required this.label,
    required this.child,
    this.hint,
    this.below,
    this.isSmall = false,
  });

  final String label;
  final String? hint;
  final Widget child;

  /// Fits beside the label even on a phone, short of very large text.
  final bool isSmall;

  /// Across the whole row, such as [RequireToggle].
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final caption = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        if (hint case final hint?)
          Text(hint, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
      ],
    );
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: .5))),
      ),
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: LayoutBuilder(builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          if (isSmall && box.maxWidth >= MediaQuery.textScalerOf(context).scale(260))
            Row(
              spacing: 12,
              children: [Expanded(child: caption), child],
            )
          else if (box.maxWidth < MediaQuery.textScalerOf(context).scale(400)) ...[
            caption,
            child,
          ] else
            Row(
              spacing: 16,
              children: [
                Expanded(flex: 2, child: caption),
                Expanded(flex: 3, child: Align(alignment: Alignment.centerRight, child: child)),
              ],
            ),
          if (below case final below?) below,
        ],
      )),
    );
  }
}

/// What the rows under it are about.
class ConstraintHeading extends StatelessWidget {
  const ConstraintHeading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(0, 14, 0, 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    ),
  );
}

/// A number with a button either side. A null callback is the end of its range.
class NumberStepper extends StatelessWidget {
  const NumberStepper({super.key, required this.label, required this.onLess, required this.onMore});

  final String label;
  final VoidCallback? onLess;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: 'Fewer',
        onPressed: onLess,
        icon: const Icon(Icons.remove_circle_outline, size: 22),
      ),
      ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 28),
        child: Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
      IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: 'More',
        onPressed: onMore,
        icon: const Icon(Icons.add_circle_outline, size: 22),
      ),
    ],
  );
}

/// A group of settings folded to one line that says what is set inside.
class FoldGroup extends StatelessWidget {
  const FoldGroup({
    super.key,
    required this.icon,
    required this.title,
    required this.summary,
    required this.children,
    this.isSet = false,
    this.initiallyOpen = false,
  });

  final IconData icon;
  final String title;
  final String summary;

  /// Highlights [summary], so a change inside shows while folded.
  final bool isSet;
  final bool initiallyOpen;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExpansionTile(
      // Or it reads the scroll position of the form it is in as open or closed.
      key: PageStorageKey('fold $title'),
      leading: Icon(icon, size: 20, color: isSet ? scheme.primary : scheme.onSurfaceVariant),
      title: Text(title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: Text(
        summary,
        style: TextStyle(
          fontSize: 12,
          fontWeight: isSet ? FontWeight.w600 : FontWeight.normal,
          color: isSet ? scheme.primary : scheme.onSurfaceVariant,
        ),
      ),
      initiallyExpanded: initiallyOpen,
      backgroundColor: Colors.transparent,
      collapsedBackgroundColor: Colors.transparent,
      shape: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4))),
      collapsedShape: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4))),
      tilePadding: const EdgeInsets.symmetric(horizontal: 4),
      childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}
