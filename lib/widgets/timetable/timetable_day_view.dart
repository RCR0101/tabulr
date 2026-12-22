import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../utils/datetime_utils.dart';
import '../../utils/design_constants.dart';
import '../common/app_tappable.dart';
import 'course_palette.dart';
import 'timetable_agenda.dart';
import 'timetable_blocks.dart';

/// One day at a time, opening on today. Swipe or tap a day to move.
///
/// What a phone gets by default: the week grid has six columns to fit in the
/// width of one, and the question asked on a phone is usually "what's next?".
class TimetableDayView extends StatefulWidget {
  const TimetableDayView({
    super.key,
    required this.slots,
    required this.palette,
    this.incompleteSelectionWarnings = const [],
    this.onSlotTap,
    this.onRemoveSection,
    this.now = DateTime.now,
  });

  final List<TimetableSlot> slots;
  final CoursePalette palette;
  final List<String> incompleteSelectionWarnings;
  final void Function(CourseBlock block)? onSlotTap;
  final void Function(String courseCode, String sectionId)? onRemoveSection;
  final DateTime Function() now;

  @override
  State<TimetableDayView> createState() => _TimetableDayViewState();
}

class _TimetableDayViewState extends State<TimetableDayView> {
  /// Sunday opens on Monday: there are no classes on it to show.
  late int _page = todayOfWeek(widget.now())?.index ?? 0;
  late final _controller = PageController(initialPage: _page);
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    // Keeps "Now" and "Next" true while the screen stays open.
    _ticker = Timer.periodic(
      const Duration(minutes: 1),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _ticker.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(page);
    } else {
      _controller.animateToPage(
        page,
        duration: AppDesign.motionStandard,
        curve: AppDesign.curveStandard,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocks = TimetableBlockMap.fromSlots(widget.slots);
    final now = widget.now();
    final today = todayOfWeek(now);
    return Column(
      children: [
        Row(
          children: [
            for (final day in DayOfWeek.values)
              Expanded(child: _dayTab(day, blocks.blocksFor(day), today)),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: PageView(
            controller: _controller,
            onPageChanged: (page) => setState(() => _page = page),
            children: [
              for (final day in DayOfWeek.values)
                _dayPage(day, blocks.blocksFor(day), day == today ? now : null),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dayTab(DayOfWeek day, List<CourseBlock> classes, DayOfWeek? today) {
    final scheme = Theme.of(context).colorScheme;
    final selected = day.index == _page;
    final color =
        selected
            ? scheme.onPrimaryContainer
            : day == today
            ? scheme.primary
            : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${getDayName(day)}${day == today ? ', today' : ''}, ${_count(classes.length)}',
      excludeSemantics: true,
      onTap: () => _goTo(day.index),
      child: AppTappable(
        behavior: HitTestBehavior.opaque,
        onTap: () => _goTo(day.index),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : null,
            borderRadius: AppDesign.chipBorderRadius(context),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                getDayName(day, abbreviated: true),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight:
                      selected || day == today
                          ? FontWeight.w700
                          : FontWeight.w500,
                  color: color,
                ),
              ),
              Text(
                day == today
                    ? 'Today'
                    : classes.isEmpty
                    ? 'Free'
                    : '${classes.length}',
                style: TextStyle(
                  fontSize: 11,
                  color: color.withValues(alpha: 0.75),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _count(int n) =>
      n == 0
          ? 'no classes'
          : n == 1
          ? '1 class'
          : '$n classes';

  /// [now] is set on today's page only.
  Widget _dayPage(DayOfWeek day, List<CourseBlock> classes, DateTime? now) {
    final theme = Theme.of(context);
    final muted = AppDesign.muted(context);
    if (classes.isEmpty) {
      return Center(
        child: Text(
          'No classes on ${getDayName(day)}',
          style: theme.textTheme.bodyLarge?.copyWith(color: muted),
        ),
      );
    }
    final next =
        now == null
            ? null
            : classes.where((b) => _start(b) > _minutes(now)).firstOrNull;
    return ListView(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
          child: Text(
            '${getDayName(day)} · ${_count(classes.length)}',
            style: theme.textTheme.titleMedium,
          ),
        ),
        for (final (i, block) in classes.indexed) ...[
          if (i > 0 && _gapBefore(classes, i) > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 4, 8),
              child: Text(
                _gapBefore(classes, i) == 1
                    ? '1 hour free'
                    : '${_gapBefore(classes, i)} hours free',
                style: TextStyle(fontSize: 12, color: muted),
              ),
            ),
          AgendaRow(
            block: block,
            accent: widget.palette.colorFor(block.slot.courseCode),
            tag:
                now == null
                    ? null
                    : _start(block) <= _minutes(now) &&
                        _minutes(now) < _end(block)
                    ? 'Now'
                    : identical(block, next)
                    ? 'Next'
                    : null,
            hasWarning: widget.incompleteSelectionWarnings.any(
              (w) => w.startsWith(block.slot.courseCode),
            ),
            onTap:
                widget.onSlotTap == null
                    ? null
                    : () => widget.onSlotTap!(block),
            onRemove:
                widget.onRemoveSection == null
                    ? null
                    : () => widget.onRemoveSection!(
                      block.slot.courseCode,
                      block.slot.sectionId,
                    ),
          ),
        ],
      ],
    );
  }

  /// Free hours before class [i], measured from the latest class to end so far:
  /// with a clash on the day, that is not always the one listed above it.
  static int _gapBefore(List<CourseBlock> classes, int i) {
    final ended = classes
        .take(i)
        .map((b) => b.endHour)
        .reduce((a, b) => a > b ? a : b);
    return classes[i].startHour - ended - 1;
  }

  /// Hour 1 is 8:00 AM, and each runs 50 minutes.
  static int _start(CourseBlock b) => (7 + b.startHour) * 60;
  static int _end(CourseBlock b) => (7 + b.endHour) * 60 + 50;
  static int _minutes(DateTime t) => t.hour * 60 + t.minute;
}
