import 'package:flutter/material.dart';

import '../../utils/design_constants.dart';

/// A dismissible notice along the top or bottom of the workspace. Settings and
/// the distinction between closing once and opting out belong to the caller.
class AppNoticeBar extends StatelessWidget {
  const AppNoticeBar({
    super.key,
    required this.message,
    required this.icon,
    required this.onDismiss,
    required this.onDisable,
    this.atBottom = false,
  });

  final String message;
  final IconData icon;
  final VoidCallback onDismiss;
  final VoidCallback onDisable;
  final bool atBottom;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final edge = BorderSide(color: colors.outline.withValues(alpha: .2));
    final content = Row(
      children: [
        Icon(icon, size: AppDesign.iconSizeSm, color: colors.onSurfaceVariant),
        const SizedBox(width: AppDesign.spacingSm),
        Expanded(
          child: Text(
            message,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
    final actions = TextButtonTheme(
      data: TextButtonThemeData(
        style: (theme.textButtonTheme.style ?? const ButtonStyle()).copyWith(
          minimumSize: const WidgetStatePropertyAll(
            Size.square(AppDesign.buttonHeight),
          ),
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.end,
        children: [
          TextButton(onPressed: onDismiss, child: const Text('OK')),
          TextButton(
            onPressed: onDisable,
            child: const Text("Don't show again"),
          ),
        ],
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: atBottom ? Border(top: edge) : Border(bottom: edge),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppDesign.spacingMd,
          vertical: AppDesign.spacingXs,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth <
                MediaQuery.textScalerOf(context).scale(14) * 40) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [content, actions],
              );
            }
            return Row(
              children: [
                Expanded(child: content),
                const SizedBox(width: AppDesign.spacingSm),
                actions,
              ],
            );
          },
        ),
      ),
    );
  }
}
