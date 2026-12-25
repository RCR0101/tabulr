import 'package:flutter/material.dart';

/// Lets a page's text be selected with the mouse.
///
/// Select all throws in Flutter 3.44 and 3.47 when the first or last text on the page was
/// scrolled away but kept alive (selectable_region.dart,
/// `_updateLastSelectionEdgeLocationsFromGeometries`). The text is selected by
/// then, so only the error is dropped. Text fields run through here too.
class PageSelectionArea extends StatelessWidget {
  const PageSelectionArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Actions(
        actions: {SelectAllTextIntent: _SelectAll()},
        child: SelectionArea(child: child),
      );
}

class _SelectAll extends Action<SelectAllTextIntent> {
  @override
  bool get isActionEnabled => callingAction?.isActionEnabled ?? false;

  @override
  bool consumesKey(SelectAllTextIntent intent) =>
      callingAction?.consumesKey(intent) ?? false;

  @override
  Object? invoke(SelectAllTextIntent intent) {
    try {
      return callingAction?.invoke(intent);
    } on TypeError {
      return null;
    }
  }
}
