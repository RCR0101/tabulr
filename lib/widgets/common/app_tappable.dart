import 'package:flutter/material.dart';

import '../../utils/design_constants.dart';
import 'hover_nudge.dart';

/// A tap target with the app's hover tint and a hand cursor, reachable by Tab
/// and pressed with Enter or Space. The tint is drawn over [child], so it shows
/// even where an [InkWell] would be hidden behind the child's own colour. A bare
/// [Text] is underlined instead, like any link.
class AppTappable extends StatefulWidget {
  const AppTappable({
    super.key,
    required this.child,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.behavior = HitTestBehavior.deferToChild,
    this.cursor = SystemMouseCursors.click,
    this.borderRadius,
    this.onColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onLongPress;
  final HitTestBehavior behavior;

  /// Cursor shown on hover. Defaults to the pointer/hand. Falls back to the
  /// ambient cursor when there is nothing to tap.
  final MouseCursor cursor;

  /// Match the child's corners, so the tint stays inside it.
  final BorderRadius? borderRadius;

  /// The icon or text colour of a solid [child], whose own fill would swallow
  /// the usual tint.
  final Color? onColor;

  @override
  State<AppTappable> createState() => _AppTappableState();
}

class _AppTappableState extends State<AppTappable> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    final link = widget.child is Text;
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
      // Not onShowHoverHighlight, which stays off after any touch.
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: widget.behavior,
          onTap: onTap,
          onDoubleTap: widget.onDoubleTap,
          onLongPress: widget.onLongPress,
          child: AnimatedContainer(
            duration:
                MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : AppDesign.motionFast,
            foregroundDecoration: BoxDecoration(
              color:
                  _hovered && onTap != null && !link
                      ? widget.onColor?.withValues(alpha: 0.2) ??
                          Theme.of(context).hoverColor
                      // Faded from its own hue, not from black.
                      : (widget.onColor ?? Theme.of(context).hoverColor)
                          .withValues(alpha: 0),
              borderRadius: widget.borderRadius ?? AppDesign.innerBorderRadius(context),
              border:
                  _focused
                      ? Border.all(
                        color: Theme.of(context).colorScheme.primary,
                        width: 2,
                      )
                      : null,
            ),
            child:
                link
                    ? DefaultTextStyle.merge(
                      style: TextStyle(
                        decoration:
                            _hovered && onTap != null
                                ? TextDecoration.underline
                                : null,
                      ),
                      child: widget.child,
                    )
                    : HoverScope(
                      hovered: _hovered && onTap != null,
                      child: widget.child,
                    ),
          ),
        ),
      ),
    );
  }
}
