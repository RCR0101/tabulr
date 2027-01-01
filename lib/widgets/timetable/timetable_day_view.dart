import 'swap_highlight.dart';
import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../services/ui/responsive_service.dart';
import '../../utils/datetime_utils.dart';
import '../../utils/design_constants.dart';
import '../common/app_tappable.dart';
import '../day_tiles.dart';
import 'course_colour_scope.dart' show WeekStyle;
import 'course_palette.dart';
import 'schedule_rows.dart';
import 'timetable_agenda.dart';
import 'timetable_blocks.dart';

/// One day at a time, opening on today. The default on phones.
class TimetableDayView extends StatefulWidget {
  const TimetableDayView({
    super.key,
    required this.slots,
    required this.palette,
    this.incompleteSelectionWarnings = const [],
    this.onSlotTap,
    this.onRemoveSection,
    this.onFreeHour,
    this.now = DateTime.now,
    this.hasClassOn,
  });

  final List<TimetableSlot> slots;
  final CoursePalette palette;
  final List<String> incompleteSelectionWarnings;
  final void Function(CourseBlock block)? onSlotTap;
  final void Function(String courseCode, String sectionId)? onRemoveSection;
  /// Opens what can be done with a free hour. Null when only looking.
  final void Function(DayOfWeek day, int hour)? onFreeHour;
  final DateTime Function() now;

  /// Whether classes meet on a date. Only then is today followed hour by hour;
  /// in the holidays, or null, it is a day like the others.
  final bool Function(DateTime date)? hasClassOn;

  @override
  State<TimetableDayView> createState() => _TimetableDayViewState();
}

class _TimetableDayViewState extends State<TimetableDayView> {
  /// Sunday opens on Monday: there are no classes on it to show.
  late int _page = todayOfWeek(widget.now())?.index ?? 0;
  late final _controller = PageController(initialPage: _page);
  late final Timer _ticker;

  /// A phone on its side: the classes need the height more.
  bool get _short => ResponsiveService.isShort(context);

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

  ClashSpot? _spot;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final spot = SwapHighlight.spotOf(context);
    if (spot == _spot) return;
    _spot = spot;
    if (spot == null) return;
    // After this frame: the pages can't turn while they are being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _goTo(spot.day.index);
    });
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
    final lastHour = blocks.occupiedHours.fold(
      ScheduleConstants.classHours.last,
      max,
    );
    return Column(
      children: [
        Row(
          children: [
            for (final day in DayOfWeek.values)
              Expanded(child: _dayTab(day, blocks.blocksFor(day), today, lastHour)),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: PageView(
            controller: _controller,
            onPageChanged: (page) => setState(() => _page = page),
            children: [
              for (final day in DayOfWeek.values)
                _dayPage(
                  day,
                  blocks,
                  day == today && (widget.hasClassOn?.call(now) ?? false)
                      ? now
                      : null,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dayTab(
    DayOfWeek day,
    List<CourseBlock> classes,
    DayOfWeek? today,
    int lastHour,
  ) {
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
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: AppTappable(
        borderRadius: AppDesign.chipBorderRadius(context),
        behavior: HitTestBehavior.opaque,
        onTap: () => _goTo(day.index),
        child: Container(
          constraints: BoxConstraints(minHeight: _short ? 36 : 48),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : null,
            borderRadius: AppDesign.chipBorderRadius(context),
          ),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                day == today ? 'Today' : getDayName(day, abbreviated: true),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.visible,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight:
                      selected || day == today
                          ? FontWeight.w700
                          : FontWeight.w500,
                  color: color,
                ),
              ),
              if (!_short) const SizedBox(height: 4),
              if (!_short) DayTiles(
                spans: [
                  for (final b in classes)
                    (
                      start: b.startHour.toDouble(),
                      hours: b.span.toDouble(),
                      color: widget.palette.colorFor(b.slot.courseCode),
                    ),
                ],
                lastHour: lastHour,
              ),
            ],
          ),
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

  /// [now] is set on today's page only, when it has classes.
  Widget _dayPage(DayOfWeek day, TimetableBlockMap blocks, DateTime? now) {
    final theme = Theme.of(context);
    final muted = AppDesign.muted(context);
    final classes = [...blocks.blocksFor(day)]
      ..sort((a, b) => a.startHour.compareTo(b.startHour));
    if (classes.isEmpty) {
      final none = Text(
        'No classes on ${getDayName(day)}',
        style: theme.textTheme.bodyLarge?.copyWith(color: muted),
      );
      if (widget.onFreeHour == null) return Center(child: none);
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              none,
              const SizedBox(height: 6),
              Text(
                'Pick an hour to see what fits',
                style: theme.textTheme.bodyMedium?.copyWith(color: muted),
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final h in ScheduleConstants.classHours)
                    ActionChip(
                      label: Text(ScheduleConstants.hourLabels[h] ?? ''),
                      onPressed: () => widget.onFreeHour!(day, h),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    final minute = now == null ? -1 : now.hour * 60 + now.minute;
    final next = now == null ? null : CourseBlock.upNext(classes, now);
    final first = classes.first.startHour;
    final last = classes.map((b) => b.endHour).reduce(max);
    return ListView(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
      children: [
        // The strip above already says which day.
        if (!_short) Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Text(
            '${getDayName(day)} · ${_count(classes.length)}',
            style: theme.textTheme.titleMedium,
          ),
        ),
        if (first > 1 && !_short && minute < (7 + first) * 60)
          _freeEdge(day, first - 1, 'Free until ${ScheduleConstants.hourLabels[first]}'),
        for (final (i, block) in classes.indexed) ...[
          if (i > 0)
            if ([
              for (var h = block.startHour - _gapBefore(classes, i); h < block.startHour; h++)
                // An hour already over is no longer free for anything.
                if ((8 + h) * 60 > minute) h,
            ] case final free when free.isNotEmpty)
              FreeHours(
                day: day,
                hours: free,
                kept: WeekStyle.of(context)?.avoid,
                onPick: widget.onFreeHour == null ? null : (h) => widget.onFreeHour!(day, h),
              ),
          identical(block, next)
              ? _upNext(block, minute, clashes: _clashes(block, classes))
              : SizedBox(
                  key: ValueKey('${block.sectionKey}-${block.startHour}'),
                  child: AgendaRow(
                    block: block,
                    filled: true,
                    isOver: block.endMinute <= minute,
                    accent: widget.palette.colorFor(block.slot.courseCode),
                    clashes: _clashes(block, classes),
                    hasWarning: _hasWarning(block),
                    onTap: _tapOf(block),
                    onRemove: _removeOf(block),
                  ),
                ),
        ],
        if (last < ScheduleConstants.classHours.last)
          _freeEdge(day, last + 1, 'Free after ${ScheduleConstants.hourLabels[last + 1]}'),
        if (now != null)
          if (_dayAfter(blocks, now) case (final name, final block))
            DayAfterLine(
              day: name,
              time: ScheduleConstants.hourLabels[block.startHour] ?? '',
              room: roomOf(block.slot.room),
              what: block.slot.courseCode,
            ),
      ],
    );
  }

  /// The next day with classes, by name, and its first one.
  (String, CourseBlock)? _dayAfter(TimetableBlockMap blocks, DateTime now) {
    for (var i = 1; i <= 7; i++) {
      final date = DateTime(now.year, now.month, now.day + i);
      final day = todayOfWeek(date);
      if (day == null || !widget.hasClassOn!(date)) continue;
      final classes = blocks.blocksFor(day);
      if (classes.isEmpty) continue;
      return (
        i == 1 ? 'Tomorrow' : getDayName(day),
        classes.reduce((a, b) => b.startHour < a.startHour ? b : a),
      );
    }
    return null;
  }

  bool _clashes(CourseBlock block, List<CourseBlock> classes) => classes.any(
    (o) =>
        !identical(o, block) &&
        o.startHour <= block.endHour &&
        block.startHour <= o.endHour,
  );
  bool _hasWarning(CourseBlock block) => widget.incompleteSelectionWarnings.any(
    (w) => w.startsWith(block.slot.courseCode),
  );
  VoidCallback? _tapOf(CourseBlock block) =>
      widget.onSlotTap == null ? null : () => widget.onSlotTap!(block);
  VoidCallback? _removeOf(CourseBlock block) =>
      widget.onRemoveSection == null
          ? null
          : () => widget.onRemoveSection!(
            block.slot.courseCode,
            block.slot.sectionId,
          );

  /// The time before the first class or after the last, on one line. Opens the
  /// hour beside the class: that one adds no gap.
  Widget _freeEdge(DayOfWeek day, int hour, String text) =>
      widget.onFreeHour == null
          ? const SizedBox.shrink()
          : Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: EdgeInsets.only(
                left: scheduleTimeWidth(context) - 2,
              ),
              child: TextButton.icon(
                onPressed: () => widget.onFreeHour!(day, hour),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(text),
              ),
            ),
          );

  Widget _upNext(CourseBlock block, int minute, {required bool clashes}) {
    final slot = block.slot;
    final named =
        slot.courseTitle.isNotEmpty && slot.courseTitle != slot.courseCode;
    return SwapHighlight.anchor(context, block, UpNextCard(
      color: widget.palette.colorFor(slot.courseCode),
      start: block.startMinute,
      end: block.endMinute,
      minute: minute,
      range: block.timeRangeLabel,
      room: roomOf(slot.room),
      title: named ? slot.courseTitle : slot.courseCode,
      details: [
        if (named) slot.courseCode,
        sectionLabel(slot.sectionId),
        if (slot.instructor.isNotEmpty) slot.instructor,
      ],
      semanticLabel:
          '${slot.courseCode} ${slot.sectionId}, ${block.timeRangeLabel}, ${slot.instructor}, ${slot.room}',
      clashes: clashes,
      onTap: _tapOf(block),
      onRemove: _removeOf(block),
      removeTooltip: 'Remove ${slot.courseCode} ${slot.sectionId}',
    ));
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
}
