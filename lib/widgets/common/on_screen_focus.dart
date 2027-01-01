import 'package:flutter/widgets.dart';

/// Reading order, without what has just left the screen. Chrome can ask for a
/// new place to focus in the middle of a frame, as the focused button goes;
/// others going with it are still listed, and measuring one of those throws.
class OnScreenFocus extends ReadingOrderTraversalPolicy {
  OnScreenFocus();

  @override
  Iterable<FocusNode> sortDescendants(Iterable<FocusNode> descendants, FocusNode currentNode) =>
      super.sortDescendants(
        descendants.where((node) => node == currentNode || onScreen(node.context)),
        currentNode,
      );

  @visibleForTesting
  static bool onScreen(BuildContext? context) {
    if (context is! Element || !context.mounted) return false;
    // Debug builds refuse to look inside one that is going.
    var going = false;
    assert(() {
      going = !context.debugIsActive;
      return true;
    }());
    return !going && (context.findRenderObject()?.attached ?? false);
  }
}
