import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Lets a page's text be selected with the mouse.
///
/// Select all throws in Flutter 3.44 and 3.47 when the first or last text on the page was
/// scrolled away but kept alive (selectable_region.dart,
/// `_updateLastSelectionEdgeLocationsFromGeometries`). The text is selected by
/// then, so only the error is dropped. Text fields run through here too.
class PageSelectionArea extends StatefulWidget {
  const PageSelectionArea({super.key, required this.child});

  final Widget child;

  @override
  State<PageSelectionArea> createState() => _PageSelectionAreaState();
}

class _PageSelectionAreaState extends State<PageSelectionArea> {
  final _text = _PageText();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Actions(
        actions: {SelectAllTextIntent: _SelectAll()},
        child: SelectionArea(
          child: SelectionContainer(delegate: _text, child: widget.child),
        ),
      );
}

/// Clearing a selection, or starting another, throws in Flutter 3.47 when text
/// that has since gone from a list drops out part-way through. It is gone by
/// the next try.
class _PageText extends StaticSelectionContainerDelegate {
  @override
  SelectionResult dispatchSelectionEvent(SelectionEvent event) {
    for (int i = 0; i < 5; i++) {
      try {
        return super.dispatchSelectionEvent(event);
      } on ConcurrentModificationError {
        continue;
      }
    }
    return SelectionResult.none;
  }

  /// Text on a page not drawn yet has no place to sort by, and throws.
  @override
  Comparator<Selectable> get compareOrder => (a, b) {
        try {
          return super.compareOrder(a, b);
        } on StateError {
          return 0;
        }
      };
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
