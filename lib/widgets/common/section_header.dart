import 'package:flutter/material.dart';
import '../../utils/design_constants.dart';

enum _Heading { label, group, page }

/// Shared title hierarchy. Group captions sit alongside the title. A subtitle
/// explains the section on a separate line. Actions move below on tight layouts.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
    this.padding = const EdgeInsets.only(
      top: AppDesign.spacingSm,
      bottom: AppDesign.spacingXs,
    ),
  }) : _kind = _Heading.label,
       caption = null;

  const SectionHeader.group(
    this.title, {
    super.key,
    this.caption,
    this.icon,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(16, 18, 16, 8),
  }) : _kind = _Heading.group,
       subtitle = null;

  const SectionHeader.page(
    this.title, {
    super.key,
    this.subtitle,
    this.icon,
    this.trailing,
    this.padding = const EdgeInsets.only(bottom: AppDesign.spacingMd),
  }) : _kind = _Heading.page,
       caption = null;

  final _Heading _kind;
  final String title;
  final String? subtitle, caption;
  final IconData? icon;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final scheme = theme.colorScheme;
    final titleStyle = switch (_kind) {
      _Heading.label => text.titleSmall?.copyWith(
        fontWeight: FontWeight.w600,
        color: scheme.primary,
      ),
      _Heading.group => text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      _Heading.page => text.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    };
    final quiet = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final heading = Row(
      crossAxisAlignment:
          subtitle == null
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          SizedBox(
            height:
                subtitle == null
                    ? null
                    : MediaQuery.textScalerOf(
                          context,
                        ).scale(titleStyle?.fontSize ?? 14) *
                        (titleStyle?.height ?? 1.2),
            child: Icon(
              icon,
              size: AppDesign.iconSizeSm,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: AppDesign.spacingSm),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text.rich(
                  TextSpan(
                    text: title,
                    style: titleStyle,
                    children: [
                      if (caption != null)
                        TextSpan(text: '   $caption', style: quiet),
                    ],
                  ),
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: AppDesign.spacingXs),
                Text(subtitle!, style: quiet),
              ],
            ],
          ),
        ),
      ],
    );
    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, box) {
          if (trailing == null) return heading;
          if (box.maxWidth < MediaQuery.textScalerOf(context).scale(14) * 22) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading,
                const SizedBox(height: AppDesign.spacingXs),
                trailing!,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: heading),
              const SizedBox(width: AppDesign.spacingSm),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth * .55),
                child: trailing!,
              ),
            ],
          );
        },
      ),
    );
  }
}
