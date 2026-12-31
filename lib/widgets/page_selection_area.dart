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

  bool _puttingBack = false;

  /// Any click leaves a selection behind, and Flutter puts it back each time the
  /// page's text changes. It does so without [dispatchSelectionEvent], so it
  /// throws for the same reason; [handleSelectionEdgeUpdate] sends it there.
  @override
  void didChangeSelectables() {
    _puttingBack = true;
    try {
      super.didChangeSelectables();
    } finally {
      _puttingBack = false;
    }
  }

  @override
  SelectionResult handleSelectionEdgeUpdate(SelectionEdgeUpdateEvent event) {
    if (!_puttingBack) return super.handleSelectionEdgeUpdate(event);
    _puttingBack = false;
    try {
      return dispatchSelectionEvent(event);
    } on Error {
      // The text it points at has gone.
      return dispatchSelectionEvent(const ClearSelectionEvent());
    } finally {
      _puttingBack = true;
    }
  }

  /// New text inside a selection is caught up here, half-way through adding it.
  /// An error would lose the rest of the page's text; [didChangeSelectables]
  /// runs next and settles the selection.
  @override
  void ensureChildUpdated(Selectable selectable) {
    try {
      super.ensureChildUpdated(selectable);
    } on ConcurrentModificationError {
      return;
    }
  }

  /// A page that loses all its text would leave [SelectionArea]'s own list
  /// part-way through, where nothing here can catch it, so it always claims some.
  @override
  SelectionGeometry getSelectionGeometry() {
    final geometry = super.getSelectionGeometry();
    return geometry.hasContent ? geometry : geometry.copyWith(hasContent: true);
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
