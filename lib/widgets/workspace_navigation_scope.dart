import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_workspaces.dart';
import 'common/tile_row.dart';
import '../utils/area_accent.dart';
import '../utils/design_constants.dart';
import 'common/sideways_row.dart';

/// Supplies workspace navigation to feature app bars without coupling feature
/// screens to the outer shell.
class WorkspaceNavigationScope extends InheritedWidget {
  const WorkspaceNavigationScope({
    super.key,
    required this.mobile,
    required this.label,
    required this.entries,
    required this.selectedId,
    required this.onEntrySelected,
    required this.onSearch,
    this.account,
    this.headerActions,
    required this.tabVisibility,
    required super.child,
  });

  final bool mobile;

  /// The workspace's name, which phone app bars show over the tab strip.
  final String label;
  final List<WorkspaceEntry> entries;
  final String selectedId;
  final ValueChanged<WorkspaceEntry> onEntrySelected;
  final VoidCallback onSearch;

  /// The shell's account control, appended to phone app bars.
  final Widget? account;

  /// Where a desktop page puts app bar actions that have no title to sit
  /// beside, so they join the frame's header instead of taking a row.
  final HeaderActions? headerActions;

  /// How much of the tab strip shows, 0 to 1. App bars listen to it themselves:
  /// a page rebuilt for each frame of it stutters.
  final ValueListenable<double> tabVisibility;

  static WorkspaceNavigationScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WorkspaceNavigationScope>();

  /// Whether a phone app bar carries the tab strip.
  bool get hasTabs => mobile && entries.length > 1;

  /// The tab strip over the page's own [pageBottom], [shown] of the way out.
  PreferredSizeWidget combineAppBarBottom(
    PreferredSizeWidget? pageBottom,
    double shown,
  ) {
    final tabs = PreferredSize(
      preferredSize: Size.fromHeight(WorkspaceTabs.preferredHeight * shown),
      child: ClipRect(
        child: Align(
          heightFactor: shown,
          // Start, not centre: the strip lines up with the page title.
          alignment: AlignmentDirectional.bottomStart,
          child: WorkspaceTabs(
            entries: entries,
            selectedId: selectedId,
            onSelected: onEntrySelected,
          ),
        ),
      ),
    );
    if (pageBottom == null) return tabs;
    return PreferredSize(
      preferredSize: Size.fromHeight(
        tabs.preferredSize.height + pageBottom.preferredSize.height,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [tabs, pageBottom],
      ),
    );
  }

  @override
  bool updateShouldNotify(WorkspaceNavigationScope oldWidget) =>
      mobile != oldWidget.mobile ||
      label != oldWidget.label ||
      selectedId != oldWidget.selectedId ||
      entries != oldWidget.entries ||
      onEntrySelected != oldWidget.onEntrySelected ||
      onSearch != oldWidget.onSearch ||
      account != oldWidget.account ||
      tabVisibility != oldWidget.tabVisibility;
}

/// The actions pages have lent to the frame's header, by page.
class HeaderActions extends ChangeNotifier {
  final Map<Object, List<Widget>> _byPage = {};
  bool _disposed = false;

  List<Widget> get all => [for (final a in _byPage.values) ...a];

  void _set(Object page, List<Widget>? actions) {
    if (_disposed) return;
    if (actions == null) {
      if (_byPage.remove(page) == null) return;
    } else {
      _byPage[page] = actions;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Lends [actions] to [slot] while its page is the one on screen. Draws
/// nothing itself.
class HeaderActionsLender extends StatefulWidget {
  const HeaderActionsLender({
    super.key,
    required this.slot,
    required this.actions,
  });

  final HeaderActions slot;
  final List<Widget> actions;

  @override
  State<HeaderActionsLender> createState() => _HeaderActionsLenderState();
}

class _HeaderActionsLenderState extends State<HeaderActionsLender> {
  @override
  Widget build(BuildContext context) {
    // The shell keeps visited pages alive with their tickers off.
    final shown = TickerMode.valuesOf(context).enabled;
    // The header is an ancestor that has already been built this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.slot._set(this, shown ? widget.actions : null);
    });
    return const SizedBox.shrink();
  }

  @override
  void dispose() {
    final slot = widget.slot;
    WidgetsBinding.instance.addPostFrameCallback((_) => slot._set(this, null));
    super.dispose();
  }
}

class WorkspaceTabs extends StatefulWidget {
  const WorkspaceTabs({
    super.key,
    required this.entries,
    required this.selectedId,
    required this.onSelected,
    this.inset = 16,
  });

  final List<WorkspaceEntry> entries;
  final String selectedId;
  final ValueChanged<WorkspaceEntry> onSelected;

  static const double preferredHeight = 52;

  /// Page margin the strip lines up on. Defaults to the mobile content margin.
  final double inset;

  /// How wide the tabs are side by side, without [inset].
  static double widthOf(BuildContext context, List<WorkspaceEntry> entries) {
    final style = Theme.of(
      context,
    ).textTheme.labelLarge!.copyWith(fontWeight: FontWeight.w700);
    return entries.fold(0, (sum, entry) {
      final text = TextPainter(
        text: TextSpan(text: entry.label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final width = text.width;
      text.dispose();
      return sum + width.ceil() + _WorkspaceTab.sides;
    });
  }

  @override
  State<WorkspaceTabs> createState() => _WorkspaceTabsState();
}

class _WorkspaceTabsState extends State<WorkspaceTabs> {
  /// Phones build a new strip on every page, so the tile slides in from the
  /// page before.
  static String? _last;
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _revealSelection();
  }

  @override
  void didUpdateWidget(WorkspaceTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedId != widget.selectedId) _revealSelection();
  }

  void _revealSelection() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _selectedKey.currentContext;
      if (mounted && target != null) {
        Scrollable.ensureVisible(
          target,
          alignment: .5,
          duration:
              MediaQuery.disableAnimationsOf(target)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final area = AreaAccent.colorFor(
      context,
      switch (widget.entries.firstOrNull) {
        WorkspaceEntry(:final screen?) => AppWorkspaces.forScreen(screen).workspace,
        WorkspaceEntry(:final tool?) => AppWorkspaces.forTool(tool)?.workspace,
        _ => null,
      },
    );
    final before = widget.entries.indexWhere((e) => e.id == _last);
    _last = widget.selectedId;
    return SizedBox(
      height: WorkspaceTabs.preferredHeight,
      child: SidewaysRow(
        padding: EdgeInsets.symmetric(horizontal: widget.inset),
        child: TileRow(
          selected: widget.entries.indexWhere((e) => e.id == widget.selectedId),
          from: before < 0 ? null : before,
          color: area,
          shape: (tab) => Rect.fromLTRB(
            tab.left + 2,
            tab.center.dy - 18,
            tab.right - 2,
            tab.center.dy + 18,
          ),
          children: [
            for (final entry in widget.entries)
              _WorkspaceTab(
                key:
                    entry.id == widget.selectedId
                        ? _selectedKey
                        : ValueKey(entry.id),
                label: entry.label,
                selected: entry.id == widget.selectedId,
                reduceMotion: reduceMotion,
                onTap: () => widget.onSelected(entry),
              ),
          ],
        ),
      ),
    );
  }
}

class _WorkspaceTab extends StatelessWidget {
  const _WorkspaceTab({
    super.key,
    required this.label,
    required this.selected,
    required this.reduceMotion,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool reduceMotion;
  final VoidCallback onTap;

  /// Space around the name: the gap to the next tab and the padding.
  static const double sides = 2 * (2 + 12);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 160);

    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: Padding(
          // The gap keeps one tab's hover off the next.
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          child: InkWell(
            onTap: onTap,
            borderRadius: AppDesign.innerBorderRadius(context),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: WorkspaceTabs.preferredHeight - 8,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  widthFactor: 1,
                  child: AnimatedDefaultTextStyle(
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    style: Theme.of(context).textTheme.labelLarge!.copyWith(
                      color:
                          selected ? scheme.surface : scheme.onSurfaceVariant,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                    child: Text(label, maxLines: 1),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
