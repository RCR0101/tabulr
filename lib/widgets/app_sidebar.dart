import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'admin/bug_attention_badge.dart';
import 'tutorial_service.dart';
import '../utils/area_accent.dart';
import '../utils/design_constants.dart';
import 'app_workspaces.dart';
import 'common/creator_credit.dart';
import 'common/tabulr_mark.dart';

/// Shared desktop/tablet rail. It deliberately knows nothing about Firebase.
class AppSidebar extends StatelessWidget {
  const AppSidebar({
    super.key,
    required this.currentWorkspace,
    required this.workspaces,
    required this.onWorkspaceSelected,
    required this.collapsed,
    this.onToggleCollapse,
    required this.onShowCommandPalette,
    required this.onShowTheme,
  });

  final AppWorkspace currentWorkspace;
  final List<WorkspaceInfo> workspaces;
  final ValueChanged<AppWorkspace> onWorkspaceSelected;
  final bool collapsed;
  final VoidCallback? onToggleCollapse;
  final VoidCallback onShowCommandPalette;
  final VoidCallback onShowTheme;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final motion =
        MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppDesign.animDurationNormal;
    return RepaintBoundary(
      child: AnimatedContainer(
        key: TutorialKeys.sidebarNav,
        duration: motion,
        curve: Curves.easeOutCubic,
        clipBehavior: Clip.hardEdge,
        width:
            collapsed
                ? AppDesign.sidebarCollapsedWidth
                : AppDesign.sidebarWidth,
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(
            right: BorderSide(color: scheme.outline.withValues(alpha: 0.12)),
          ),
        ),
        child: SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(17, 28, 0, 28),
                      child: Row(
                        children: [
                          const TabulrMark(),
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: motion,
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              transitionBuilder:
                                  (child, animation) => FadeTransition(
                                    opacity: animation,
                                    child: SizeTransition(
                                      sizeFactor: animation,
                                      axis: Axis.horizontal,
                                      alignment: AlignmentDirectional.topStart,
                                      child: child,
                                    ),
                                  ),
                              child:
                                  collapsed
                                      ? const SizedBox.shrink(
                                        key: ValueKey('collapsed-brand'),
                                      )
                                      : Padding(
                                        key: const ValueKey('expanded-brand'),
                                        padding: const EdgeInsets.only(
                                          left: 12,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'tabulr',
                                              maxLines: 1,
                                              overflow: TextOverflow.clip,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .headlineSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: -1,
                                                  ),
                                            ),
                                            Text(
                                              'ACADEMIC PLANNER',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                letterSpacing: .6,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: _item(
                        context,
                        Icons.search_rounded,
                        'Search anything',
                        onShowCommandPalette,
                        outlined: true,
                        shortcut: true,
                      ),
                    ),
                    const SizedBox(height: 24),
                    // Not AnimatedSize: this column measures itself, and that
                    // one gives its final height while still shrinking.
                    ClipRect(
                      child: AnimatedAlign(
                        duration: motion,
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topLeft,
                        heightFactor: collapsed ? 0 : 1,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
                          child: Text(
                            'WORKSPACES',
                            softWrap: false,
                            semanticsLabel: collapsed ? '' : null,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.6,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Column(
                        children: [
                          for (final info in workspaces)
                            if (AppWorkspaces.primary.contains(info.workspace))
                              _workspaceItem(context, info),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          for (final info in workspaces)
                            if (!AppWorkspaces.primary.contains(info.workspace))
                              _workspaceItem(context, info),
                          const SizedBox(height: 8),
                          Divider(
                            color: scheme.outline.withValues(alpha: 0.15),
                          ),
                          _item(
                            context,
                            Icons.palette_outlined,
                            'Appearance',
                            onShowTheme,
                          ),
                          if (onToggleCollapse != null)
                            _item(
                              context,
                              collapsed
                                  ? Icons.keyboard_double_arrow_right
                                  : Icons.keyboard_double_arrow_left,
                              collapsed ? 'Expand sidebar' : 'Collapse sidebar',
                              onToggleCollapse!,
                            ),
                        ],
                      ),
                    ),
                    // No room for it on the narrow bar. Laid out at full width
                    // and cut off by the bar, as the labels above are.
                    ExcludeFocus(
                      excluding: collapsed,
                      child: ExcludeSemantics(
                        excluding: collapsed,
                        child: ClipRect(
                          child: AnimatedAlign(
                            duration: motion,
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topLeft,
                            heightFactor: collapsed ? 0 : 1,
                            child: const OverflowBox(
                              fit: OverflowBoxFit.deferToChild,
                              alignment: Alignment.topLeft,
                              minWidth: AppDesign.sidebarWidth - 1,
                              maxWidth: AppDesign.sidebarWidth - 1,
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(27, 0, 12, 10),
                                child: CreatorCredit(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// What is left of the open bar beside an icon.
  static const _labelWidth =
      AppDesign.sidebarWidth - 1 - 2 * 12 - 15 - 20 - 12;

  Widget _workspaceItem(BuildContext context, WorkspaceInfo info) => _item(
    context,
    info.icon,
    info.label,
    () => onWorkspaceSelected(info.workspace),
    color: AreaAccent.colorFor(context, info.workspace),
    selected: currentWorkspace == info.workspace,
    // Only admins ever see this workspace, so only they open the stream.
    badge: info.workspace == AppWorkspace.admin
        ? BugAttentionBadge(dotOnly: collapsed)
        : null,
  );

  Widget _item(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback onTap, {
    Color? color,
    bool selected = false,
    bool outlined = false,
    bool shortcut = false,
    Widget? badge,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final accent = color ?? scheme.primary;
    final motion =
        MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppDesign.animDurationFast;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        selected: selected,
        button: true,
        child: Tooltip(
          message:
              shortcut
                  ? 'Search anything'
                  : collapsed
                  ? label
                  : '',
          child: TweenAnimationBuilder<double>(
            duration: motion,
            curve: Curves.easeOutCubic,
            tween: Tween(end: selected ? 1 : 0),
            builder:
                (context, emphasis, child) => Stack(
                  children: [
                    Material(
                      color: Color.alphaBlend(
                        accent.withValues(alpha: .10 * emphasis),
                        Colors.transparent,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppDesign.cardBorderRadius(context),
                        side:
                            outlined
                                ? BorderSide(
                                  color: scheme.outline.withValues(alpha: 0.22),
                                )
                                : BorderSide.none,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onTap,
                        borderRadius: AppDesign.cardBorderRadius(context),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Padding(
                            // The same open or closed, so icons stay put
                            // while the bar changes width.
                            padding: const EdgeInsets.fromLTRB(15, 10, 0, 10),
                            child: Row(
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Icon(
                                      icon,
                                      size: 20,
                                      color: Color.lerp(
                                        color ?? scheme.onSurface,
                                        accent,
                                        emphasis,
                                      ),
                                    ),
                                    if (badge != null && collapsed)
                                      Positioned(top: -2, right: -3, child: badge),
                                  ],
                                ),
                                // Laid out at full width and cut off by the bar.
                                Expanded(
                                  child: ClipRect(
                                    child: OverflowBox(
                                      fit: OverflowBoxFit.deferToChild,
                                      alignment: Alignment.centerLeft,
                                      minWidth: _labelWidth,
                                      maxWidth: _labelWidth,
                                      child: AnimatedOpacity(
                                        opacity: collapsed ? 0 : 1,
                                        duration: motion,
                                        child: Row(
                                          children: [
                                            const SizedBox(width: 12),
                                              Expanded(
                                                child: Text(
                                                  shortcut ? 'Search' : label,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight:
                                                        selected
                                                            ? FontWeight.w600
                                                            : FontWeight.w500,
                                                    color: Color.lerp(
                                                      scheme.onSurface,
                                                      accent,
                                                      emphasis,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              if (shortcut)
                                                Text(
                                                  Theme.of(context).platform ==
                                                          TargetPlatform.macOS
                                                      ? 'Cmd K'
                                                      : 'Ctrl K',
                                                  style: Theme.of(
                                                    context,
                                                  ).textTheme.labelSmall?.copyWith(
                                                    color: scheme.onSurfaceVariant,
                                                  ),
                                                ),
                                              if (badge != null && !collapsed) ...[
                                                badge,
                                                const SizedBox(width: 6),
                                              ],
                                              if (!shortcut)
                                                SizedBox(
                                                  width: 14,
                                                  child: Icon(
                                                    Icons.arrow_forward_rounded,
                                                    size: 14,
                                                    color: accent.withValues(
                                                      alpha: emphasis,
                                                    ),
                                                  ),
                                                ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
          ),
        ),
      ),
    );
  }
}
