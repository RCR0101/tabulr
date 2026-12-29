import 'package:flutter/material.dart';
import '../../utils/design_constants.dart';

enum NoticeTone { info, warning, error, success }

/// A persistent message. Tone conveys meaning. Layout depends on whether the
/// parent already supplies a surface. Put spacing between notices in the parent.
class AppNotice extends StatelessWidget {
  const AppNotice(
    this.message, {
    super.key,
    this.tone = NoticeTone.info,
    this.icon,
    this.action,
  }) : _inline = false;
  const AppNotice.inline(
    this.message, {
    super.key,
    this.tone = NoticeTone.info,
    this.icon,
    this.action,
  }) : _inline = true;

  final String message;
  final NoticeTone tone;
  final IconData? icon;
  final Widget? action;
  final bool _inline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (color, symbol) = switch (tone) {
      NoticeTone.info => (scheme.primary, Icons.info_outline_rounded),
      NoticeTone.warning => (
        AppDesign.warning(context),
        Icons.warning_amber_rounded,
      ),
      NoticeTone.error => (scheme.error, Icons.error_outline_rounded),
      NoticeTone.success => (
        AppDesign.success(context),
        Icons.check_circle_outline_rounded,
      ),
    };
    final content = Row(
      children: [
        Icon(icon ?? symbol, size: AppDesign.iconSizeSm, color: color),
        const SizedBox(width: AppDesign.spacingSm),
        Expanded(
          child: Text(
            message,
            style: (_inline
                    ? theme.textTheme.bodyMedium
                    : theme.textTheme.bodySmall)
                ?.copyWith(color: scheme.onSurface),
          ),
        ),
        if (action != null) action!,
      ],
    );
    if (_inline) return content;
    // Clipped, as a one-sided border with rounded corners tapers into a sliver.
    return ClipRRect(
      borderRadius: AppDesign.cardBorderRadius(context),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .07),
          border: BorderDirectional(start: BorderSide(color: color, width: 3)),
        ),
        child: content,
      ),
    );
  }
}
