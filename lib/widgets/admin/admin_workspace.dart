import '../common/hover_nudge.dart';
import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../services/ui/responsive_service.dart';
import '../../utils/design_constants.dart';
import '../common/app_dropdown.dart';
import '../common/app_search_field.dart';
import '../common/app_tappable.dart';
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

/// Standard hierarchy for an admin data group. The accent rail identifies the
/// section without adding another decorative icon tile.
class AdminSection extends StatefulWidget {
  const AdminSection({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.all(AppDesign.spacingMd),
    this.foldable = false,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Starts closed on a phone, where the dashboard's forms would otherwise be
  /// a very long scroll.
  final bool foldable;

  /// Opens the folded section inside [context], before scrolling to it.
  static void reveal(BuildContext context) {
    void visit(Element element) {
      if (element is StatefulElement && element.state is _AdminSectionState) {
        (element.state as _AdminSectionState)._show();
      } else {
        element.visitChildren(visit);
      }
    }

    (context as Element).visitChildren(visit);
  }

  @override
  State<AdminSection> createState() => _AdminSectionState();
}

class _AdminSectionState extends State<AdminSection> {
  // Kept once set, so a form being filled in stays open when a window narrows.
  bool? _open;

  void _show() {
    if (_open != true) setState(() => _open = true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final open = _open ??= !widget.foldable || MediaQuery.sizeOf(context).width >= 800;
    final subtitle = widget.subtitle;

    final header = Padding(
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
                  widget.title,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: AppDesign.spacingXxs),
                  Text(
                    subtitle,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppDesign.muted(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (widget.trailing != null) ...[
            const SizedBox(width: AppDesign.spacingMd),
            widget.trailing!,
          ],
          if (widget.foldable) ...[
            const SizedBox(width: AppDesign.spacingSm),
            AnimatedRotation(
              turns: open ? .5 : 0,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              child: Icon(Icons.expand_more_rounded, color: AppDesign.muted(context)),
            ),
          ],
        ],
      ),
    );

    return TabulrSurface(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.foldable)
            Semantics(
              expanded: open,
              child: AppTappable(
                borderRadius: BorderRadius.zero,
                onTap: () => setState(() => _open = !open),
                child: header,
              ),
            )
          else
            header,
          Visibility(
            visible: open,
            maintainState: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Divider(height: 1, color: AppDesign.dividerColor(context)),
                Padding(padding: widget.padding, child: widget.child),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The name over a group of admin sections.
class AdminGroupTitle extends StatelessWidget {
  const AdminGroupTitle(
    this.text, {
    super.key,
    this.subtitle,
    this.icon,
  });

  final String text;
  final String? subtitle;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        4,
        AppDesign.spacingLg,
        4,
        AppDesign.spacingSm + 4,
      ),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            if (icon != null) ...[
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.1),
                  borderRadius: AppDesign.borderRadiusSm,
                ),
                child: Icon(icon, size: 16, color: scheme.primary),
              ),
              const SizedBox(width: AppDesign.spacingSm + 2),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    text,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppDesign.muted(context),
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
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
    this.searchReplacement,
    required this.hint,
  });

  final String campusId;
  final ValueChanged<String> onCampus;
  final TextEditingController controller;
  final ValueChanged<String> onSearch;
  final Widget? searchReplacement;
  final String hint;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppDesign.spacingMd,
      AppDesign.spacingSm + 4,
      AppDesign.spacingMd,
      AppDesign.spacingSm,
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 470 * MediaQuery.textScalerOf(context).scale(1);
        final campus = AppDropdown<String>(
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
        );
        final search =
            searchReplacement ??
            AppSearchField(controller: controller, hint: hint, onChanged: onSearch);
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppDesign.spacingSm,
            children: [campus, search],
          );
        }
        return Row(
          spacing: AppDesign.spacingSm + 4,
          children: [
            campus,
            Expanded(child: search),
          ],
        );
      },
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
            if (onTap != null) HoverNudge(child: Icon(Icons.chevron_right_rounded, color: AppDesign.muted(context))),
          ],
        ),
      ),
    );
  }
}
