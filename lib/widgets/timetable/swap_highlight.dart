import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/timetable.dart';
import 'timetable_blocks.dart';

/// One short-lived highlight for the week grid, day and agenda layouts.
class SwapHighlight extends StatefulWidget {
  const SwapHighlight({super.key, required this.slots, required this.child});
  final List<TimetableSlot> slots;
  final Widget child;

  static bool contains(BuildContext context, CourseBlock block) =>
      context.dependOnInheritedWidgetOfExactType<_Highlights>()?.keys.contains(
        block.sectionKey,
      ) ??
      false;

  @override
  State<SwapHighlight> createState() => _SwapHighlightState();
}

class _SwapHighlightState extends State<SwapHighlight> {
  Timer? _timer;
  Set<String> changed = {};
  late Map<String, String> before;

  Map<String, String> snapshot() => {
    for (final slot in widget.slots)
      if (slot.sectionId.isNotEmpty)
        '${slot.courseCode}-${slot.sectionId[0]}':
            '${slot.courseCode}-${slot.sectionId}',
  };

  @override
  void initState() {
    super.initState();
    before = snapshot();
  }

  @override
  void didUpdateWidget(SwapHighlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    final after = snapshot();
    final moved = {
      for (final e in after.entries)
        if (before.containsKey(e.key) && before[e.key] != e.value) e.value,
    };
    before = after;
    if (moved.isEmpty) return;
    changed = moved;
    _timer?.cancel();
    _timer = Timer(
      const Duration(milliseconds: 1800),
      () => setState(() => changed = {}),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _Highlights(changed, child: widget.child);
}

class _Highlights extends InheritedWidget {
  const _Highlights(this.keys, {required super.child});
  final Set<String> keys;
  @override
  bool updateShouldNotify(_Highlights oldWidget) => keys != oldWidget.keys;
}
