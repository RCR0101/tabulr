import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Lets a class be picked up and dropped on another section: at once with a
/// mouse, after a long press by touch. A press that never moves stays what it
/// was, a click or a long press.
class SectionDrag extends StatefulWidget {
  const SectionDrag({
    super.key,
    required this.sectionKey,
    required this.isShowing,
    required this.onShow,
    required this.onHide,
    required this.onClick,
    required this.feedback,
    required this.child,
  });

  /// What a [DragTarget] of the other sections receives.
  final String sectionKey;

  /// Whether this class's other sections are already on the week.
  final bool isShowing;
  final VoidCallback onShow;
  final VoidCallback onHide;
  final VoidCallback onClick;
  final Widget feedback;
  final Widget child;

  @override
  State<SectionDrag> createState() => _SectionDragState();
}

class _SectionDragState extends State<SectionDrag> {
  /// How far a hand may shake before a click becomes a drag.
  static const _shake = 8.0;

  Offset _moved = Offset.zero;
  bool _wasShowing = false;
  final _scrollers = <Axis, EdgeDraggingAutoScroller>{};

  bool get _isDrag => _moved.distance > _shake;

  void _start({required bool held}) {
    _moved = Offset.zero;
    _wasShowing = widget.isShowing;
    _scrollers.clear();
    for (final axis in Axis.values) {
      final scrollable = Scrollable.maybeOf(context, axis: axis);
      if (scrollable != null) {
        _scrollers[axis] = EdgeDraggingAutoScroller(
          scrollable,
          velocityScalar: 20,
        );
      }
    }
    if (held) widget.onShow();
  }

  void _update(DragUpdateDetails details) {
    final wasDrag = _isDrag;
    _moved += details.delta;
    if (!_isDrag) return;
    if (!wasDrag && !widget.isShowing) widget.onShow();
    // Sections off the edge of the screen can be reached without letting go.
    final near = Rect.fromCenter(
      center: details.globalPosition,
      width: 60,
      height: 60,
    );
    for (final scroller in _scrollers.values) {
      scroller.startAutoScrollIfNecessary(near);
    }
  }

  void _stop() {
    for (final scroller in _scrollers.values) {
      scroller.stopAutoScroll();
    }
  }

  void _cancel({required bool held}) {
    _stop();
    if (_isDrag) return widget.onHide();
    if (!held) return widget.onClick();
    // Holding the same class again puts its sections away.
    if (_wasShowing) widget.onHide();
  }

  @override
  Widget build(BuildContext context) => _MouseDraggable(
    data: widget.sectionKey,
    maxSimultaneousDrags: 1,
    onDragStarted: () => _start(held: false),
    onDragUpdate: _update,
    onDragCompleted: _stop,
    onDraggableCanceled: (_, _) => _cancel(held: false),
    feedback: widget.feedback,
    child: LongPressDraggable<String>(
      data: widget.sectionKey,
      maxSimultaneousDrags: 1,
      // Ahead of the detector inside, which stays for screen readers.
      delay: const Duration(milliseconds: 400),
      onDragStarted: () => _start(held: true),
      onDragUpdate: _update,
      onDragCompleted: _stop,
      onDraggableCanceled: (_, _) => _cancel(held: true),
      feedback: widget.feedback,
      child: widget.child,
    ),
  );
}

class _MouseDraggable extends Draggable<String> {
  const _MouseDraggable({
    required super.data,
    required super.maxSimultaneousDrags,
    required super.onDragStarted,
    required super.onDragUpdate,
    required super.onDragCompleted,
    required super.onDraggableCanceled,
    required super.feedback,
    required super.child,
  });

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) => ImmediateMultiDragGestureRecognizer(
    supportedDevices: const {PointerDeviceKind.mouse},
    allowedButtonsFilter: (buttons) => buttons == kPrimaryButton,
  )..onStart = onStart;
}
