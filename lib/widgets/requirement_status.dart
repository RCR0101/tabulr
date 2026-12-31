import 'package:flutter/material.dart';

import '../utils/design_constants.dart';

enum RequirementState { met, planned, remaining, neutral }

/// Short labels for degree, plan and minor requirements.
class RequirementBadge extends StatelessWidget {
  const RequirementBadge(this.label, {super.key, required this.state});

  final String label;
  final RequirementState state;

  static Color color(BuildContext context, RequirementState state) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return switch (state) {
      RequirementState.met =>
        dark ? Colors.greenAccent.shade100 : Colors.green.shade900,
      RequirementState.planned => theme.colorScheme.primary,
      RequirementState.remaining =>
        dark ? Colors.amber.shade200 : Colors.brown.shade800,
      RequirementState.neutral => theme.colorScheme.onSurfaceVariant,
    };
  }

  @override
  Widget build(BuildContext context) {
    final ink = color(context, state);
    final icon = switch (state) {
      RequirementState.met => Icons.check_rounded,
      RequirementState.planned => Icons.event_available_outlined,
      RequirementState.remaining => Icons.schedule_rounded,
      RequirementState.neutral => null,
    };
    return Container(
      decoration: BoxDecoration(
        color: ink.withValues(alpha: .11),
        borderRadius: AppDesign.chipBorderRadius(context),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: ink),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Keeps the value aligned without padding labels with spaces.
class RequirementRow extends StatelessWidget {
  const RequirementRow(this.label, this.value, {super.key});
  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelLarge),
          value,
        ],
      ),
    ),
  );
}
