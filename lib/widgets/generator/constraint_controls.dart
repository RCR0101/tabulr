import '../common/app_button_styles.dart';
import 'package:flutter/material.dart';
import '../../utils/design_constants.dart';

/// Shared pieces of the generator's constraints panel.

/// Section heading with an "Add" action, above a list of chips.
class ChipListSection extends StatelessWidget {
  const ChipListSection({
    super.key,
    required this.title,
    required this.actionLabel,
    required this.onAction,
    required this.chips,
    this.emptyHint,
    this.maxHeight = 80,
  });

  final String title;
  final String actionLabel;

  /// Null disables the action — the instructor lists use this to require a
  /// course selection first.
  final VoidCallback? onAction;

  final List<Widget> chips;

  /// Shown in place of the chip box when there is nothing yet AND the action is
  /// unavailable, explaining why.
  final String? emptyHint;

  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(title,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            const Spacer(),
            TextButton.icon(
              onPressed: onAction,
              icon: Icon(
                  actionLabel == 'Rank' ? Icons.sort : Icons.add,
                  size: 16),
              label: Text(actionLabel, style: const TextStyle(fontSize: 12)),
              style: AppButtonStyles.inline,
            ),
          ],
        ),
        if (chips.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            constraints: BoxConstraints(maxHeight: maxHeight),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow.withValues(alpha: 0.5),
              borderRadius: AppDesign.cardBorderRadius(context),
              border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.4)),
            ),
            padding: const EdgeInsets.all(8),
            child: SingleChildScrollView(
              child: Wrap(spacing: 6, runSpacing: 4, children: chips),
            ),
          ),
        ] else if (emptyHint != null)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow.withValues(alpha: 0.5),
              borderRadius: AppDesign.cardBorderRadius(context),
              border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.4)),
            ),
            child: Text(
              emptyHint!,
              style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

/// One removable entry in a [ChipListSection].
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

/// A labelled row with a control on the right.
class ConstraintRow extends StatelessWidget {
  const ConstraintRow({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: LayoutBuilder(builder: (context, box) {
        final caption = Text(label, style: const TextStyle(fontSize: 13));
        if (box.maxWidth < MediaQuery.textScalerOf(context).scale(344)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [caption, child],
          );
        }
        return Row(
          children: [
            caption,
            const SizedBox(width: 12),
            Expanded(child: Align(alignment: Alignment.centerRight, child: child)),
          ],
        );
      }),
    );
  }
}

/// A titled group of constraints, separated by a rule.
class ConstraintGroup extends StatelessWidget {
  const ConstraintGroup({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: scheme.onSurface.withValues(alpha: 0.5)),
            const SizedBox(width: 8),
            Text(title,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface.withValues(alpha: 0.7))),
            const SizedBox(width: 12),
            Expanded(
              child: Divider(
                  height: 1,
                  color: scheme.outlineVariant.withValues(alpha: 0.4)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ],
    );
  }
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
