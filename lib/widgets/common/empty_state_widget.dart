import 'package:flutter/material.dart';

import '../../utils/design_constants.dart';
import '../../utils/area_accent.dart';
import 'app_button.dart';

class EmptyStateWidget extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? actionIcon;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  const EmptyStateWidget({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.secondaryLabel,
    this.onSecondary,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      // On a short window the button would fall off the bottom.
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.all(AppDesign.spacingXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TimetableEmptyVisual(icon: icon).motionEntry(),
            const SizedBox(height: AppDesign.spacingLg),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ).motionFadeIn(delay: const Duration(milliseconds: 150)),
            if (subtitle != null) ...[
              const SizedBox(height: AppDesign.spacingSm),
              Text(
                subtitle!,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.6),
                ),
                textAlign: TextAlign.center,
              ).motionFadeIn(delay: const Duration(milliseconds: 250)),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppDesign.spacingLg),
              AppButton(
                label: actionLabel!,
                icon: actionIcon,
                onTap: onAction,
              ).motionEntry(delay: const Duration(milliseconds: 350)),
            ],
            if (secondaryLabel != null && onSecondary != null) ...[
              const SizedBox(height: AppDesign.spacingSm),
              AppButton(
                label: secondaryLabel!,
                variant: AppButtonVariant.ghost,
                onTap: onSecondary,
              ).motionEntry(delay: const Duration(milliseconds: 350)),
            ],
          ],
        ),
      ),
    );
  }
}

/// An empty week, with the page's own icon where a class would be.
class _TimetableEmptyVisual extends StatelessWidget {
  const _TimetableEmptyVisual({required this.icon});

  final IconData icon;

  static const _w = 26.0, _h = 20.0, _gap = 4.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: SizedBox(
        width: 5 * _w + 4 * _gap,
        height: 4 * _h + 3 * _gap,
        child: Stack(
          children: [
            for (var column = 0; column < 5; column++)
              for (var row = 0; row < 4; row++)
                Positioned(
                  left: column * (_w + _gap),
                  top: row * (_h + _gap),
                  width: _w,
                  height: _h,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.onSurface.withValues(alpha: 0.07),
                      borderRadius: AppDesign.borderRadiusXs,
                    ),
                  ),
                ),
            Positioned(
              left: 2 * _w + 2 * _gap - _w / 2,
              top: _h + _gap,
              width: 2 * _w,
              height: 2 * _h + _gap,
              child: Container(
                decoration: BoxDecoration(
                  color: AreaAccent.of(context),
                  borderRadius: AppDesign.innerBorderRadius(context),
                ),
                child: Icon(icon, size: 24, color: scheme.surface),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
