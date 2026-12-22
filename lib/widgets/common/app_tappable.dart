import 'package:flutter/material.dart';

import '../../utils/design_constants.dart';

/// A tap target that shows the pointer (hand) cursor on web/desktop.
///
/// A raw [GestureDetector] does **not** change the mouse cursor on Flutter web,
/// so clickable elements built with one look non-interactive (they keep the
/// default arrow) while [InkWell]s and buttons show a hand. Use [AppTappable]
/// for clickable regions that aren't Material ink surfaces so hover affordances
/// stay consistent across the app.
///
/// Reachable by Tab and pressed with Enter or Space, like a button.
///
/// The constructor mirrors [GestureDetector]'s common parameters — including the
/// same default [HitTestBehavior.deferToChild] — so swapping a plain
/// `GestureDetector` for an `AppTappable` is behavior-preserving.
class AppTappable extends StatefulWidget {
  const AppTappable({
    super.key,
    required this.child,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.behavior = HitTestBehavior.deferToChild,
    this.cursor = SystemMouseCursors.click,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onLongPress;
  final HitTestBehavior behavior;

  /// Cursor shown on hover. Defaults to the pointer/hand. Falls back to the
  /// ambient cursor when there is nothing to tap.
  final MouseCursor cursor;

  @override
  State<AppTappable> createState() => _AppTappableState();
}

class _AppTappableState extends State<AppTappable> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    final interactive =
        onTap != null ||
        widget.onDoubleTap != null ||
        widget.onLongPress != null;
    return FocusableActionDetector(
      enabled: onTap != null,
      mouseCursor: interactive ? widget.cursor : MouseCursor.defer,
      onShowFocusHighlight: (focused) => setState(() => _focused = focused),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onTap?.call(),
        ),
      },
      child: GestureDetector(
        behavior: widget.behavior,
        onTap: onTap,
        onDoubleTap: widget.onDoubleTap,
        onLongPress: widget.onLongPress,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: AppDesign.borderRadiusSm,
            border:
                _focused
                    ? Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: 2,
                    )
                    : null,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
