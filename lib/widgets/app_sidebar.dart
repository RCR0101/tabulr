import 'package:flutter/material.dart';
import 'admin/bug_attention_badge.dart';
import '../services/ui/tutorial_service.dart';
import '../utils/design_constants.dart';
import 'app_workspaces.dart';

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
                      padding: EdgeInsets.fromLTRB(
                        collapsed ? 16 : 22,
                        28,
                        16,
                        28,
                      ),
                      child: Row(
                        children: [
                          Image.asset(
                            'images/logo_nobg.png',
                            width: 40,
                            height: 40,
                            fit: BoxFit.contain,
                            semanticLabel: 'Tabulr logo',
                          ),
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
                                                fontSize: 10,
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
                    AnimatedSize(
                      duration: motion,
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child:
                          collapsed
                              ? const SizedBox.shrink()
                              : Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  24,
                                  0,
                                  24,
                                  10,
                                ),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'WORKSPACES',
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
                              'Collapse sidebar',
                              onToggleCollapse!,
                            ),
                        ],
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

  Widget _workspaceItem(BuildContext context, WorkspaceInfo info) => _item(
    context,
    info.icon,
    info.label,
    () => onWorkspaceSelected(info.workspace),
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
    bool selected = false,
    bool outlined = false,
    bool shortcut = false,
    Widget? badge,
  }) {
    final scheme = Theme.of(context).colorScheme;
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
                    PositionedDirectional(
                      start: 0,
                      top: 5,
                      bottom: 5,
                      child: Container(
                        width: 3 * emphasis,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    Material(
                      color: Color.alphaBlend(
                        scheme.primary.withValues(alpha: .10 * emphasis),
                        Colors.transparent,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppDesign.cardBorderRadius(context),
                        side:
                            selected
                                ? BorderSide(
                                  color: scheme.primary.withValues(alpha: 0.18),
                                )
                                : outlined
                                ? BorderSide(
                                  color: scheme.outline.withValues(alpha: 0.22),
                                )
                                : BorderSide.none,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onTap,
                        borderRadius: AppDesign.cardBorderRadius(context),
                        hoverColor: scheme.primary.withValues(alpha: 0.065),
                        highlightColor: scheme.primary.withValues(alpha: 0.09),
                        splashColor: scheme.primary.withValues(alpha: 0.09),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: collapsed ? 0 : 12,
                              vertical: 10,
                            ),
                            child: Row(
                              mainAxisAlignment:
                                  collapsed
                                      ? MainAxisAlignment.center
                                      : MainAxisAlignment.start,
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Icon(
                                      icon,
                                      size: 20,
                                      color: Color.lerp(
                                        scheme.onSurface,
                                        scheme.primary,
                                        emphasis,
                                      ),
                                    ),
                                    if (badge != null && collapsed)
                                      Positioned(top: -2, right: -3, child: badge),
                                  ],
                                ),
                                if (!collapsed) ...[
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      shortcut ? 'Search' : label,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight:
                                            selected
                                                ? FontWeight.w600
                                                : FontWeight.w500,
                                        color: Color.lerp(
                                          scheme.onSurface,
                                          scheme.primary,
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
                                  if (badge != null) ...[
                                    badge,
                                    const SizedBox(width: 6),
                                  ],
                                  if (!shortcut)
                                    SizedBox(
                                      width: 14,
                                      child: Icon(
                                        Icons.arrow_forward_rounded,
                                        size: 14,
                                        color: scheme.primary.withValues(
                                          alpha: emphasis,
                                        ),
                                      ),
                                    ),
                                ],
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
