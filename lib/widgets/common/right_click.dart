import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Calls [onMenu] with where the right mouse button was pressed. The browser's
/// own menu is off only while the pointer is over [child], so copying text and
/// opening links in a new tab keep working everywhere else.
class RightClick extends StatefulWidget {
  const RightClick({super.key, required this.onMenu, required this.child});

  final ValueChanged<Offset>? onMenu;
  final Widget child;

  @override
  State<RightClick> createState() => _RightClickState();
}

class _RightClickState extends State<RightClick> {
  bool _over = false;

  void _set(bool over) {
    if (_over == over) return;
    _over = over;
    if (!kIsWeb) return;
    // Not through BrowserContextMenu: SelectionArea builds differently while
    // that says disabled, so the page inside it would be made again.
    unawaited(
      SystemChannels.contextMenu.invokeMethod<void>(
        over ? 'disableContextMenu' : 'enableContextMenu',
      ),
    );
  }

  @override
  void didUpdateWidget(RightClick oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onMenu == null) _set(false);
  }

  @override
  void dispose() {
    _set(false); // a class removed under the pointer never sees it leave
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onMenu = widget.onMenu;
    if (onMenu == null) return widget.child;
    return MouseRegion(
      onEnter: (_) => _set(true),
      onExit: (_) => _set(false),
      child: GestureDetector(
        onSecondaryTapUp: (details) => onMenu(details.globalPosition),
        child: widget.child,
      ),
    );
  }
}
