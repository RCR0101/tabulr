import 'package:flutter/material.dart';

import '../../utils/area_accent.dart';
import '../../utils/design_constants.dart';

/// Tabs inside a page: a tile sliding along a track. Tabs between pages have no
/// track.
class AppTabBar extends StatelessWidget implements PreferredSizeWidget {
  const AppTabBar({
    super.key,
    required this.tabs,
    this.controller,
    this.onTap,
    this.scrollable = false,
    this.fitLabels = false,
    this.padding = const EdgeInsets.fromLTRB(16, 4, 16, 8),
  });

  final List<Widget> tabs;
  final TabController? controller;
  final ValueChanged<int>? onTap;

  /// For lists of tabs that can outgrow the page, such as semesters.
  final bool scrollable;

  /// Scroll text tabs when equal slots would cut off a label.
  final bool fitLabels;
  final EdgeInsets padding;

  static const double _height = 44;

  @override
  Size get preferredSize => Size.fromHeight(_height + padding.vertical);

  @override
  Widget build(BuildContext context) {
    if (fitLabels && !scrollable) {
      return LayoutBuilder(
        builder: (context, bounds) {
          final slot = (bounds.maxWidth - padding.horizontal - 6) / tabs.length;
          final style = Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700);
          final needsScroll = tabs.whereType<Tab>().any(
            (tab) =>
                tab.text != null &&
                TextPainter.computeWidth(
                          text: TextSpan(text: tab.text, style: style),
                          textDirection: Directionality.of(context),
                          textScaler: MediaQuery.textScalerOf(context),
                        ) +
                        4 >
                    slot,
          );
          return _buildBar(context, needsScroll);
        },
      );
    }
    return _buildBar(context, scrollable);
  }

  Widget _buildBar(BuildContext context, bool scrollable) {
    final scheme = Theme.of(context).colorScheme;
    final radius = AppDesign.buttonBorderRadius(context);
    return Padding(
      padding: padding,
      child: Align(
        // Scrolling tabs are only as wide as they need to be.
        widthFactor: scrollable ? 1 : null,
        heightFactor: 1,
        child: ConstrainedBox(
          // Full width on a phone, but not stretched across a desktop.
          constraints: BoxConstraints(
            maxWidth: scrollable ? double.infinity : tabs.length * 220,
          ),
          child: Container(
            height: _height,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: radius,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: TabBar(
                controller: controller,
                onTap: onTap,
                isScrollable: scrollable,
                tabAlignment: scrollable ? TabAlignment.start : null,
                labelPadding: EdgeInsets.symmetric(
                  horizontal: scrollable ? 14 : 2,
                ),
                // A divider would also stretch scrolling tabs to full width.
                dividerHeight: 0,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: AreaAccent.of(context),
                  borderRadius: AppDesign.innerBorderRadius(context),
                ),
                splashBorderRadius: AppDesign.innerBorderRadius(context),
                labelColor: scheme.surface,
                tabs: tabs,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
