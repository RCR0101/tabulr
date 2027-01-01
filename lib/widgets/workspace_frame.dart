import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;

import '../services/ui/responsive_service.dart';
import '../utils/area_accent.dart';
import '../utils/design_constants.dart';
import '../utils/web_utils.dart';
import 'app_sidebar.dart';
import 'app_workspaces.dart';
import 'common/app_dialog.dart';
import 'common/creator_credit.dart';
import 'common/tile_row.dart';
import 'page_selection_area.dart';
import 'workspace_navigation_scope.dart';

const double _pageInset = 20;

/// Navigation chrome shared by every workspace, with feature bodies kept lazy
/// by the shell. No nested Navigator: editor leave guards stay on the root.
class WorkspaceFrame extends StatefulWidget {
  /// iPhones and iPads have no install prompt a page can open.
  static void showAppleInstall(BuildContext context) {
    AppDialog.adaptive<void>(
      context: context,
      title: 'Install Tabulr',
      icon: Icons.install_mobile_rounded,
      content: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(Icons.ios_share_rounded),
            title: Text("Tap Share in your browser's toolbar"),
          ),
          ListTile(
            leading: Icon(Icons.add_box_outlined),
            title: Text('Choose Add to Home Screen'),
          ),
          ListTile(
            leading: Icon(Icons.login_rounded),
            title: Text('Open it from there and sign in once more'),
          ),
        ],
      ),
    );
  }

  const WorkspaceFrame({
    super.key,
    required this.workspace,
    required this.workspaces,
    required this.entries,
    required this.selectedId,
    required this.onWorkspaceSelected,
    required this.onEntrySelected,
    required this.onSearch,
    required this.onTheme,
    this.account,
    required this.collapsed,
    required this.onToggleCollapse,
    required this.child,
  });

  final WorkspaceInfo workspace;
  final List<WorkspaceInfo> workspaces;
  final List<WorkspaceEntry> entries;
  final String selectedId;
  final ValueChanged<AppWorkspace> onWorkspaceSelected;
  final ValueChanged<WorkspaceEntry> onEntrySelected;
  final VoidCallback onSearch;
  final VoidCallback onTheme;
  /// Who is signed in, Profile, and the way out; top right of every page.
  /// The one way into Profile, so the sidebar and More sheet don't repeat it.
  final Widget? account;
  final bool collapsed;
  final VoidCallback onToggleCollapse;
  final Widget child;

  @override
  State<WorkspaceFrame> createState() => _WorkspaceFrameState();
}

class _WorkspaceFrameState extends State<WorkspaceFrame>
    with TickerProviderStateMixin {
  bool _tabsVisible = true;

  /// How much of the phone's tab strip shows. Only app bars listen to it, so
  /// hiding the strip does not rebuild the pages.
  late final AnimationController _tabs;
  final HeaderActions _headerActions = HeaderActions();
  late final AnimationController _switchController;
  late final Animation<double> _switchFade;
  late final CurvedAnimation _switchCurve;
  Offset _switchBegin = Offset.zero;

  @override
  void initState() {
    super.initState();
    _tabs = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      value: 1,
    );
    _switchController = AnimationController(
      vsync: this,
      duration: AppDesign.motionFast,
      value: 1.0,
    );
    _switchCurve = CurvedAnimation(
      parent: _switchController,
      curve: AppDesign.curveStandard,
    );
    _switchFade = Tween<double>(begin: 0.84, end: 1.0).animate(_switchCurve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _moveTabs(); // the keyboard takes the strip's space
  }

  void _moveTabs() {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final double target = keyboard || !_tabsVisible ? 0 : 1;
    if (MediaQuery.disableAnimationsOf(context)) {
      _tabs.value = target;
    } else {
      _tabs.animateTo(target, curve: Curves.easeOutCubic);
    }
  }

  @override
  void didUpdateWidget(WorkspaceFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wsChanged =
        oldWidget.workspace.workspace != widget.workspace.workspace;
    final tabChanged = oldWidget.selectedId != widget.selectedId;
    if (wsChanged || tabChanged) {
      _showTabs();
      if (wsChanged) {
        final oldIdx = oldWidget.workspaces.indexWhere(
          (w) => w.workspace == oldWidget.workspace.workspace,
        );
        final newIdx = widget.workspaces.indexWhere(
          (w) => w.workspace == widget.workspace.workspace,
        );
        final dy = newIdx >= oldIdx ? 0.014 : -0.014;
        _switchBegin = Offset(0, dy);
      } else {
        final oldIdx = oldWidget.entries.indexWhere(
          (e) => e.id == oldWidget.selectedId,
        );
        final newIdx = widget.entries.indexWhere(
          (e) => e.id == widget.selectedId,
        );
        final dx = newIdx >= oldIdx ? 0.022 : -0.022;
        _switchBegin = Offset(dx, 0);
      }
      if (!MediaQuery.disableAnimationsOf(context)) {
        _switchController.forward(from: 0.0);
      }
    }
  }

  Animation<Offset> get _switchSlide =>
      Tween<Offset>(begin: _switchBegin, end: Offset.zero).animate(_switchCurve);

  @override
  void dispose() {
    _headerActions.dispose();
    _tabs.dispose();
    _switchCurve.dispose();
    _switchController.dispose();
    super.dispose();
  }

  void _showTabs() {
    if (_tabsVisible || !mounted) return;
    _tabsVisible = true;
    _moveTabs();
  }

  void _hideTabs() {
    if (!_tabsVisible || !mounted) return;
    _tabsVisible = false;
    _moveTabs();
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    // A page that would stop scrolling once the strip gave up its space keeps
    // it: hiding and showing it would chase each other.
    if (notification.metrics.pixels <= 8 ||
        (_tabsVisible &&
            notification.metrics.maxScrollExtent <
                WorkspaceTabs.preferredHeight * 2)) {
      _showTabs();
    } else if (notification is ScrollUpdateNotification &&
        notification.scrollDelta != null) {
      if (notification.scrollDelta! > 2) {
        _hideTabs();
      } else if (notification.scrollDelta! < -2) {
        _showTabs();
      }
    } else if (notification is UserScrollNotification) {
      switch (notification.direction) {
        case ScrollDirection.forward:
          _showTabs();
        case ScrollDirection.reverse:
          _hideTabs();
        case ScrollDirection.idle:
          break;
      }
    }
    return false;
  }

  WorkspaceInfo _shown(bool mobile) =>
      mobile ? AppWorkspaces.onPhone(widget.workspace) : widget.workspace;

  /// The areas for this width, those sharing a place on a phone once.
  List<WorkspaceInfo> _areas(bool mobile) =>
      mobile
          ? {for (final w in widget.workspaces) AppWorkspaces.onPhone(w)}.toList()
          : widget.workspaces;

  void _showMore(BuildContext context) {
    AppDialog.sheet<void>(
      context: context,
      builder:
          (ctx) => SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * .8,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final info in _areas(true))
                      if (!AppWorkspaces.primary.contains(info.workspace))
                        ListTile(
                          leading: Icon(
                            info.icon,
                            color: AreaAccent.colorFor(ctx, info.workspace),
                          ),
                          title: Text(info.label),
                          selected:
                              info.workspace == widget.workspace.workspace,
                          onTap: () {
                            Navigator.pop(ctx);
                            widget.onWorkspaceSelected(info.workspace);
                          },
                        ),
                    const Divider(),
                    if (installOffer() case final how when how.isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.install_mobile_rounded),
                        title: const Text('Install Tabulr'),
                        subtitle: const Text('Opens full screen, from your home screen'),
                        onTap: () {
                          Navigator.pop(ctx);
                          how == 'prompt' ? installTabulr() : WorkspaceFrame.showAppleInstall(context);
                        },
                      ),
                    ListTile(
                      leading: const Icon(Icons.palette_outlined),
                      title: const Text('Appearance'),
                      onTap: () {
                        Navigator.pop(ctx);
                        widget.onTheme();
                      },
                    ),
                    const Center(child: CreatorCredit()),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ),
    );
  }

  /// Room kept for the page's buttons and the account when the tabs sit
  /// beside the title.
  static const double _headerActionsWidth = 200;

  /// The area's name, its pages and the account. One row when they fit, else
  /// the pages go under the name.
  Widget _desktopHeader(BuildContext context, Color area, double width) {
    final scheme = Theme.of(context).colorScheme;
    final titleStyle = Theme.of(context).textTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: -.6,
    );
    final hasTabs = widget.entries.length > 1;
    final name = TextPainter(
      text: TextSpan(text: widget.workspace.label, style: titleStyle),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    // 38 for the icon's tile, 12 after it, then 2 x 16 + 1 around the line.
    final oneRow =
        !hasTabs ||
        _pageInset * 2 + 38 + 12 + name.width + 33 +
                WorkspaceTabs.widthOf(context, widget.entries) +
                _headerActionsWidth <=
            width;
    name.dispose();
    final title = AnimatedSwitcher(
      duration:
          MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : AppDesign.motionFast,
      switchInCurve: AppDesign.curveStandard,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder:
          (currentChild, previousChildren) => Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              // Out of the way, so a longer old name can't push the tabs.
              for (final old in previousChildren)
                Positioned(left: 0, child: old),
              if (currentChild != null) currentChild,
            ],
          ),
      child: Row(
        key: ValueKey(widget.workspace.workspace),
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: area.withValues(alpha: 0.14),
              borderRadius: AppDesign.buttonBorderRadius(context),
            ),
            child: Icon(widget.workspace.icon, size: 22, color: area),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              widget.workspace.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: titleStyle,
            ),
          ),
        ],
      ),
    );
    final tabs = WorkspaceTabs(
      entries: widget.entries,
      selectedId: widget.selectedId,
      onSelected: widget.onEntrySelected,
      inset: oneRow ? 0 : _pageInset,
    );
    return Container(
      // Only the title takes the page inset; a tab strip of its own runs edge
      // to edge, so its scroll doesn't dead-end in a padded box.
      padding: EdgeInsets.only(top: oneRow ? 8 : 20),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          bottom: BorderSide(color: scheme.outline.withValues(alpha: .14)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: _pageInset),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: oneRow ? WorkspaceTabs.preferredHeight : 0,
              ),
              child: Row(
                children: [
                  if (oneRow && hasTabs) ...[
                    title,
                    Container(
                      width: 1,
                      height: 24,
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                      color: scheme.outlineVariant,
                    ),
                    Expanded(child: tabs),
                  ] else
                    Expanded(child: title),
                  ListenableBuilder(
                    listenable: _headerActions,
                    builder:
                        (context, _) => Row(
                          mainAxisSize: MainAxisSize.min,
                          children: _headerActions.all,
                        ),
                  ),
                  if (widget.account != null) widget.account!,
                ],
              ),
            ),
          ),
          if (oneRow) const SizedBox(height: 8) else tabs,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mobile = ResponsiveService.isMobile(context);
    final tablet = ResponsiveService.isTablet(context);
    final area = AreaAccent.colorFor(context, widget.workspace.workspace);
    final primary =
        _areas(mobile)
            .where((w) => AppWorkspaces.primary.contains(w.workspace))
            .toList();
    final workspace = _shown(mobile);
    final entries =
        workspace == widget.workspace ? widget.entries : workspace.visibleEntries;
    final primaryIndex = primary.indexWhere(
      (w) => w.workspace == workspace.workspace,
    );
    final desktopContent = Column(
      children: [
        LayoutBuilder(
          builder: (context, box) => _desktopHeader(context, area, box.maxWidth),
        ),
        Expanded(
          child: PageSelectionArea(
            child: FadeTransition(
              opacity: _switchFade,
              child: SlideTransition(
                position: _switchSlide,
                child: RepaintBoundary(child: widget.child),
              ),
            ),
          ),
        ),
      ],
    );
    final shell = Scaffold(
      body:
          mobile
              ? _WorkspaceScrollBody(
                onNotification: _handleScrollNotification,
                child: FadeTransition(
                  opacity: _switchFade,
                  child: SlideTransition(
                    position: _switchSlide,
                    child: widget.child,
                  ),
                ),
              )
              : Row(
                children: [
                  AppSidebar(
                    currentWorkspace: widget.workspace.workspace,
                    workspaces: widget.workspaces,
                    onWorkspaceSelected: widget.onWorkspaceSelected,
                    collapsed: tablet || widget.collapsed,
                    onToggleCollapse: tablet ? null : widget.onToggleCollapse,
                    onShowCommandPalette: widget.onSearch,
                    onShowTheme: widget.onTheme,
                  ),
                  Expanded(child: desktopContent),
                ],
              ),
      bottomNavigationBar:
          mobile
              ? _WorkspaceDock(
                destinations: primary,
                selectedIndex: primaryIndex < 0 ? primary.length : primaryIndex,
                onSelected:
                    (index) =>
                        index == primary.length
                            ? _showMore(context)
                            : index == primaryIndex
                            ? null
                            : widget.onWorkspaceSelected(
                              primary[index].workspace,
                            ),
              )
              : null,
    );
    return WorkspaceNavigationScope(
      mobile: mobile,
      label: workspace.label,
      entries: entries,
      selectedId: widget.selectedId,
      onEntrySelected: widget.onEntrySelected,
      onSearch: widget.onSearch,
      account: widget.account,
      headerActions: mobile ? null : _headerActions,
      tabVisibility: _tabs,
      child: shell,
    );
  }
}

class _WorkspaceDock extends StatelessWidget {
  const _WorkspaceDock({
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<WorkspaceInfo> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = <(IconData, String, Color)>[
      for (final info in destinations) (
          info.icon,
          info.dockLabel ?? info.label,
          AreaAccent.colorFor(context, info.workspace),
        ),
      (Icons.grid_view_rounded, 'More', scheme.primary),
    ];

    return Material(
      color: scheme.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: AppDesign.navBarHeight +
                (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(0.0, double.infinity),
            child: TileRow(
              selected: selectedIndex,
              color: items[selectedIndex].$3,
              // Behind the icon only, so the name stays on the bar.
              shape: (item) => Rect.fromCenter(
                center: Offset(item.center.dx, item.top + 22),
                width: 52,
                height: 30,
              ),
              children: [
                for (var index = 0; index < items.length; index++)
                  Expanded(
                    child: _WorkspaceDockItem(
                      icon: items[index].$1,
                      label: items[index].$2,
                      color: items[index].$3,
                      selected: selectedIndex == index,
                      onTap: () => onSelected(index),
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

class _WorkspaceDockItem extends StatelessWidget {
  const _WorkspaceDockItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final foreground = selected ? color : scheme.onSurfaceVariant;

    return Semantics(
      container: true,
      selected: selected,
      button: true,
      label: label,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        child: InkWell(
          onTap: onTap,
          borderRadius: AppDesign.buttonBorderRadius(context),
          child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedScale(
                  scale: selected ? 1.05 : 1,
                  duration:
                      reduceMotion ? Duration.zero : AppDesign.motionFast,
                  curve: AppDesign.curveStandard,
                  child: Icon(
                    icon,
                    size: 21,
                    color: selected ? scheme.surface : foreground,
                  ),
                ),
                const SizedBox(height: 7),
                // Shrinks rather than cuts off: a name with no end is hard
                // to find again.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: foreground,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}

class _WorkspaceScrollBody extends StatefulWidget {
  const _WorkspaceScrollBody({
    required this.onNotification,
    required this.child,
  });

  final ValueChanged<ScrollNotification> onNotification;
  final Widget child;

  @override
  State<_WorkspaceScrollBody> createState() => _WorkspaceScrollBodyState();
}

class _WorkspaceScrollBodyState extends State<_WorkspaceScrollBody> {
  ScrollNotificationObserverState? _observer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextObserver = ScrollNotificationObserver.maybeOf(context);
    if (identical(nextObserver, _observer)) return;
    _observer?.removeListener(_onNotification);
    _observer = nextObserver?..addListener(_onNotification);
  }

  void _onNotification(ScrollNotification notification) {
    widget.onNotification(notification);
  }

  @override
  void dispose() {
    _observer?.removeListener(_onNotification);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
