import 'package:flutter/material.dart';

import '../../utils/design_constants.dart';

/// Tabs inside a page. The underlined strip is only for moving between pages.
class AppTabBar extends StatelessWidget implements PreferredSizeWidget {
  const AppTabBar({
    super.key,
    required this.tabs,
    this.controller,
    this.onTap,
    this.scrollable = false,
    this.padding = const EdgeInsets.fromLTRB(16, 4, 16, 8),
  });

  final List<Widget> tabs;
  final TabController? controller;
  final ValueChanged<int>? onTap;

  /// For lists of tabs that can outgrow the page, such as semesters.
  final bool scrollable;
  final EdgeInsets padding;

  static const double _height = 44;

  @override
  Size get preferredSize => Size.fromHeight(_height + padding.vertical);

  @override
  Widget build(BuildContext context) {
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
                labelPadding: EdgeInsets.symmetric(horizontal: scrollable ? 14 : 2),
                // A divider would also stretch scrolling tabs to full width.
                dividerHeight: 0,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: AppDesign.innerBorderRadius(context),
                ),
                splashBorderRadius: AppDesign.innerBorderRadius(context),
                labelColor: scheme.onPrimaryContainer,
                tabs: tabs,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
