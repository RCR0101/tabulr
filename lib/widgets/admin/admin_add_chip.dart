import 'package:flutter/material.dart';
import '../../utils/design_constants.dart';

/// An insertion point at the end of an editable collection of chips.
class AdminAddChip extends StatelessWidget {
  const AdminAddChip({
    super.key,
    required this.label,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: AppDesign.chipBorderRadius(context),
    );
    final side = BorderSide(color: scheme.primary.withValues(alpha: .4));
    if (compact) {
      return IconButton.outlined(
        tooltip: label,
        onPressed: onTap,
        style: IconButton.styleFrom(
          shape: shape,
          side: side,
          minimumSize: const Size.square(32),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: scheme.primary,
        ),
        icon: const Icon(Icons.add_rounded, size: 16),
      );
    }
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        shape: shape,
        side: side,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      icon: const Icon(Icons.add_rounded, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }
}
