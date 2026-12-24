import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../services/ui/responsive_service.dart';
import '../../utils/design_constants.dart';
import '../common/app_dropdown.dart';
import '../common/app_search_field.dart';
import '../common/tabulr_surface.dart';

/// Centers an admin workspace while preserving edge-to-edge scrolling on
/// compact screens.
class AdminWorkspace extends StatelessWidget {
  const AdminWorkspace({
    super.key,
    required this.child,
    this.maxWidth = 1240,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final resolvedPadding =
        padding ??
        ResponsiveService.getAdaptivePadding(
          context,
          const EdgeInsets.all(AppDesign.spacingLg),
        );

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: resolvedPadding, child: child),
      ),
    );
  }
}

/// A compact control row that wraps naturally instead of overflowing on phone.
class AdminToolbar extends StatelessWidget {
  const AdminToolbar({
    super.key,
    required this.children,
    this.leading,
    this.trailing,
  });

  final List<Widget> children;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return TabulrSurface(
      padding: const EdgeInsets.all(AppDesign.spacingSm + 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leading != null) ...[
            Padding(
              padding: const EdgeInsets.only(
                top: AppDesign.spacingSm,
                right: AppDesign.spacingMd,
              ),
              child: leading!,
            ),
          ],
          Expanded(
            child: Wrap(
              spacing: AppDesign.spacingSm,
              runSpacing: AppDesign.spacingSm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: children,
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppDesign.spacingSm),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Standard hierarchy for an admin data group. The accent rail identifies the
/// section without adding another decorative icon tile.
class AdminSection extends StatelessWidget {
  const AdminSection({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.all(AppDesign.spacingMd),
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return TabulrSurface(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDesign.spacingMd,
              AppDesign.spacingMd,
              AppDesign.spacingMd,
              AppDesign.spacingSm + 4,
            ),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: subtitle == null ? 22 : 38,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: AppDesign.borderRadiusXxs,
                  ),
                ),
                const SizedBox(width: AppDesign.spacingSm + 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: AppDesign.spacingXxs),
                        Text(
                          subtitle!,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppDesign.muted(context),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: AppDesign.spacingMd),
                  trailing!,
                ],
              ],
            ),
          ),
          Divider(height: 1, color: AppDesign.dividerColor(context)),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// Which campus, and a search within it: the top of every per-campus page.
class AdminCampusBar extends StatelessWidget {
  const AdminCampusBar({
    super.key,
    required this.campusId,
    required this.onCampus,
    required this.controller,
    required this.onSearch,
    required this.hint,
  });

  final String campusId;
  final ValueChanged<String> onCampus;
  final TextEditingController controller;
  final ValueChanged<String> onSearch;
  final String hint;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppDesign.spacingMd,
          AppDesign.spacingSm + 4,
          AppDesign.spacingMd,
          AppDesign.spacingSm,
        ),
        child: Row(
          children: [
            AppDropdown<String>(
              value: campusId,
              width: 150,
              height: 48,
              isExpanded: true,
              items: [
                for (final id in CampusConstants.ids)
                  DropdownMenuItem(value: id, child: Text(CampusConstants.labels[id]!)),
              ],
              onChanged: (id) {
                if (id != null && id != campusId) onCampus(id);
              },
            ),
            const SizedBox(width: AppDesign.spacingSm + 4),
            Expanded(
              child: AppSearchField(controller: controller, hint: hint, onChanged: onSearch),
            ),
          ],
        ),
      );
}

/// One record in an admin list. Tapping it opens the editor.
class AdminListRow extends StatelessWidget {
  const AdminListRow({
    super.key,
    required this.title,
    required this.subtitle,
    this.subtitleIsProblem = false,
    this.trailing,
    this.onTap,
  });

  final String title;
  final String subtitle;

  /// Says what's missing, so it stands out.
  final bool subtitleIsProblem;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppDesign.spacingMd, 0, AppDesign.spacingMd, AppDesign.spacingSm),
      child: TabulrSurface(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: AppDesign.spacingMd, vertical: AppDesign.spacingSm + 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: AppDesign.spacingXxs),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(
                      color: subtitleIsProblem ? AppDesign.warning(context) : AppDesign.muted(context),
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: AppDesign.spacingSm), trailing!],
            if (onTap != null) Icon(Icons.chevron_right_rounded, color: AppDesign.muted(context)),
          ],
        ),
      ),
    );
  }
}
