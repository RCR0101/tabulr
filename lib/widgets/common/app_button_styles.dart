import 'package:flutter/material.dart';

import '../../utils/design_constants.dart';

/// Overrides for native Material buttons. Keep shape, typography, focus and
/// disabled colours inherited from ThemeService unless a role requires them.
abstract final class AppButtonStyles {
  static const compact = ButtonStyle(visualDensity: VisualDensity.compact);

  /// Secondary text actions embedded in a dense row. The row owns spacing.
  static const inline = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size.zero),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    padding: WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    ),
  );

  static const barAction = ButtonStyle(
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)),
  );

  static const toolbar = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(0, 42)),
  );

  static const prominent = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(0, AppDesign.buttonHeight)),
    padding: WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    ),
  );

  static const formChoice = ButtonStyle(
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 14)),
  );

  static ButtonStyle danger(BuildContext context) => TextButton.styleFrom(
    foregroundColor: Theme.of(context).colorScheme.error,
  );

  static ButtonStyle filter(BuildContext context, {required bool active}) {
    final scheme = Theme.of(context).colorScheme;
    return OutlinedButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      backgroundColor:
          active ? scheme.primaryContainer : scheme.surfaceContainerLow,
      foregroundColor: active ? scheme.onPrimaryContainer : scheme.onSurface,
      side: BorderSide(
        color:
            active
                ? scheme.primary.withValues(alpha: .5)
                : scheme.outline.withValues(alpha: .35),
      ),
    );
  }
}

/// A short action in a row or group heading, with native button semantics.
class AppInlineAction extends StatelessWidget {
  const AppInlineAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.add_rounded,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: AppButtonStyles.inline.copyWith(
      foregroundColor:
          color == null
              ? null
              : WidgetStateProperty.resolveWith(
                (states) =>
                    states.contains(WidgetState.disabled) ? null : color,
              ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16),
        const SizedBox(width: AppDesign.spacingXs),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    ),
  );
}

/// Name the item being removed so repeated close icons are distinguishable.
class AppRemoveButton extends StatelessWidget {
  const AppRemoveButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    this.icon = Icons.close_rounded,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final IconData icon;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      foregroundColor: Theme.of(context).colorScheme.error,
      minimumSize: const Size.square(32),
      padding: const EdgeInsets.all(4),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    icon: Icon(icon, size: 16),
  );
}
