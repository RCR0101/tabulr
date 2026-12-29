import 'dart:async';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../utils/design_constants.dart';
import 'timetable_blocks.dart';

/// An hour two or more sections share, and their [CourseBlock.sectionKey]s.
/// A new one each time, so pressing the same clash twice jumps twice.
class ClashSpot {
  ClashSpot(this.day, this.hour, this.sections);
  final DayOfWeek day;
  final int hour;
  final Set<String> sections;

  /// Where [warning] first happens in the week, or null for an exam clash.
  static ClashSpot? of(ClashWarning warning, List<TimetableSlot> slots) {
    // The message names each section, which the course list alone can't.
    final named = [
      for (final s in slots)
        if (warning.conflictingCourses.contains(s.courseCode) &&
            // Not L1 for L10.
            warning.message.contains(
              RegExp('${RegExp.escape('${s.courseCode} ${s.sectionId}')}(?![0-9A-Za-z])'),
            ))
          s,
    ];
    for (final day in DayOfWeek.values) {
      for (var hour = 1; hour <= 12; hour++) {
        final here = {
          for (final s in named)
            if (s.day == day && s.hours.contains(hour))
              '${s.courseCode}-${s.sectionId}',
        };
        if (here.length > 1) return ClashSpot(day, hour, here);
      }
    }
    return null;
  }

  bool isAt(CourseBlock block) =>
      block.day == day &&
      block.startHour <= hour &&
      hour <= block.endHour &&
      block.sectionKey == sections.first;
}

/// One short-lived highlight for the week grid, day and agenda layouts: what
/// just moved, or the clash just asked for, which it also scrolls to.
class SwapHighlight extends StatefulWidget {
  const SwapHighlight({
    super.key,
    required this.slots,
    this.spot,
    required this.child,
  });
  final List<TimetableSlot> slots;
  final ValueListenable<ClashSpot?>? spot;
  final Widget child;

  /// "Moved" or "Clash" while [block] is highlighted.
  static String? tagOf(BuildContext context, CourseBlock block) {
    final lit = context.dependOnInheritedWidgetOfExactType<_Highlights>();
    if (lit == null || !lit.keys.contains(block.sectionKey)) return null;
    return lit.spot == null ? 'Moved' : 'Clash';
  }

  static ClashSpot? spotOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Highlights>()?.spot;

  /// Marks [child] as the place to scroll to when [block] is the clash.
  static Widget anchor(BuildContext context, CourseBlock block, Widget child) {
    final lit = context.dependOnInheritedWidgetOfExactType<_Highlights>();
    return lit?.spot?.isAt(block) == true
        ? KeyedSubtree(key: lit!.anchor, child: child)
        : child;
  }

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
  ClashSpot? _spot;
  final _anchor = GlobalKey();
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
    widget.spot?.addListener(_jump);
  }

  void _light(Set<String> keys, {ClashSpot? spot}) {
    changed = keys;
    _spot = spot;
    _timer?.cancel();
    _timer = Timer(
      const Duration(milliseconds: 1800),
      () => setState(() {
        changed = {};
        _spot = null;
      }),
    );
  }

  Future<void> _jump() async {
    final spot = widget.spot?.value;
    if (spot == null) return;
    setState(() => _light(spot.sections, spot: spot));
    // The day view turns to the day first, so its tile takes a moment to exist.
    for (var tries = 0; tries < 8; tries++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _spot != spot) return;
      final tile = _anchor.currentContext;
      if (tile != null && tile.mounted) {
        await Scrollable.ensureVisible(
          tile,
          alignment: 0.3,
          duration:
              MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : AppDesign.motionStandard,
          curve: AppDesign.curveStandard,
        );
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
  }

  @override
  void didUpdateWidget(SwapHighlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spot != widget.spot) {
      oldWidget.spot?.removeListener(_jump);
      widget.spot?.addListener(_jump);
    }
    final after = snapshot();
    final moved = {
      for (final e in after.entries)
        if (before.containsKey(e.key) && before[e.key] != e.value) e.value,
    };
    before = after;
    if (moved.isEmpty) return;
    _light(moved);
  }

  @override
  void dispose() {
    widget.spot?.removeListener(_jump);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _Highlights(changed, _spot, _anchor, child: widget.child);
}

class _Highlights extends InheritedWidget {
  const _Highlights(this.keys, this.spot, this.anchor, {required super.child});
  final Set<String> keys;
  final ClashSpot? spot;
  final GlobalKey anchor;
  @override
  bool updateShouldNotify(_Highlights oldWidget) => keys != oldWidget.keys || spot != oldWidget.spot;
}
