import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/material.dart';

import '../../models/app_theme.dart' show readableAccent;
import '../../models/calendar_event.dart';
import '../../models/course.dart';
import '../../utils/calendar_period.dart';
import '../../utils/datetime_utils.dart';
import '../../utils/design_constants.dart';
import '../common/app_tappable.dart';
import '../timetable/schedule_rows.dart';
import 'calendar_item.dart';

/// One date of the calendar on a phone: classes, exams and events in order.
/// Today starts from what is on now.
class CalendarDayList extends StatefulWidget {
  const CalendarDayList({
    super.key,
    required this.date,
    required this.itemsOn,
    required this.banners,
    required this.empty,
    required this.onItem,
    this.onFreeHour,
    this.now = DateTime.now,
  });

  final DateTime date;
  final List<CalendarItem> Function(DateTime date) itemsOn;

  /// Holidays, deadlines and posts, which have no hour.
  final List<CalendarItem> banners;
  final Widget empty;
  final ValueChanged<CalendarItem> onItem;

  /// Null while nothing can be added.
  final ValueChanged<int>? onFreeHour;
  final DateTime Function() now;

  @override
  State<CalendarDayList> createState() => _CalendarDayListState();
}

class _CalendarDayListState extends State<CalendarDayList> {
  // Keeps "Now" and "Next" true while the page stays open.
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  static int _start(CalendarItem i) => switch (i.event?.startTime) {
    final t? => t.hour * 60 + t.minute,
    null => ((i.effectiveHour + 7) * 60).round(),
  };

  /// A class ends ten minutes before its last hour does.
  static int _end(CalendarItem i) => switch (i.event?.endTime) {
    final t? => t.hour * 60 + t.minute,
    null =>
      ((i.effectiveHour + i.effectiveSpan + 7) * 60).round() -
          (i.type == CalendarItemType.exam ? 0 : 10),
  };

  /// "9AM", or "9:30AM" for what starts part way through an hour.
  static String _time(CalendarItem i) {
    final minute = _start(i);
    final label = CalendarEvent.formatTime(
      TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
    );
    return label.replaceFirst(':00', '').replaceFirst(' ', '');
  }

  static String _range(CalendarItem i) => switch (i.type) {
    CalendarItemType.exam => i.subtitle,
    CalendarItemType.customEvent => i.event?.timeRangeLabel ?? '',
    _ => TimeSlotInfo.getHourRangeName(
      [for (var h = 0; h < i.spanHours; h++) i.hour + h],
    ),
  };

  static String? _room(CalendarItem i) => switch (i.type) {
    CalendarItemType.classSlot => roomOf(i.room ?? ''),
    CalendarItemType.exam => i.examRoom,
    _ => null,
  };

  static String _title(CalendarItem i) =>
      i.type == CalendarItemType.classSlot ? i.courseTitle ?? i.title : i.title;

  static String? _code(CalendarItem i) =>
      i.type == CalendarItemType.classSlot && i.courseTitle != null
          ? i.title
          : null;

  static List<String> _details(CalendarItem i, {bool ranged = false}) => [
    if (i.type == CalendarItemType.classSlot) ...[
      sectionLabel(i.sectionId ?? ''),
      if (i.spanHours > 1 && !ranged) 'until ${_range(i).split('-').last}',
    ] else ...[
      if (!ranged) _range(i),
      if (i.type == CalendarItemType.customEvent && i.subtitle.isNotEmpty)
        i.subtitle,
    ],
  ];

  static String _label(CalendarItem i) => [
    [i.title, if (i.sectionId != null) i.sectionId!].join(' '),
    _range(i),
    i.instructor ?? '',
    if (_room(i) case final room? when room.isNotEmpty) room,
  ].where((s) => s.isNotEmpty).join(', ');

  List<CalendarItem> _sorted(DateTime date) =>
      widget.itemsOn(date)..sort((a, b) => _start(a).compareTo(_start(b)));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = widget.now();
    final isToday = DateUtils.isSameDay(now, widget.date);
    final minute = isToday ? now.hour * 60 + now.minute : -1;
    final items = _sorted(widget.date);
    final on = [for (final i in items) if (!i.scrapped) i];
    final first =
        isToday ? on.where((i) => _end(i) > minute).firstOrNull : null;
    // An exam is what to be at, whatever else was put over it.
    final next =
        first == null
            ? null
            : on
                    .where(
                      (i) =>
                          i.type == CalendarItemType.exam &&
                          _end(i) > minute &&
                          _start(i) < _end(first),
                    )
                    .firstOrNull ??
                first;
    final day = calendarDayForIndex(widget.date.weekday - 1);

    final rows = <Widget>[];
    var ended = 0;
    for (final item in items) {
      final start = _start(item);
      // Whole hours with nothing in them. Hour 1 is 8 AM.
      final free = [
        if (ended > 0 && day != null)
          for (var h = (ended / 60).ceil() - 7; (h + 8) * 60 <= start; h++)
            if ((h + 8) * 60 > minute) h,
      ];
      if (free.isNotEmpty) {
        rows.add(FreeHours(day: day!, hours: free, onPick: widget.onFreeHour));
      }
      // A cancelled class leaves its hour taken: it can still be restored.
      ended = max(ended, _end(item));
      final clashes =
          !item.scrapped &&
          on.any(
            (o) =>
                !identical(o, item) && _start(o) < _end(item) && start < _end(o),
          );
      rows.add(
        identical(item, next)
            ? UpNextCard(
              color: readableAccent(item.color, theme.colorScheme.surface),
              start: start,
              end: _end(item),
              minute: minute,
              range: _range(item),
              room: _room(item),
              title: _title(item),
              details: [
                if (_code(item) case final code?) code,
                ..._details(item, ranged: true),
                if (item.instructor case final who? when who.isNotEmpty) who,
              ],
              semanticLabel: _label(item),
              clashes: clashes,
              onTap: () => widget.onItem(item),
              onLongPress: () => widget.onItem(item),
            )
            : ScheduleRow(
              time: _time(item),
              accent: item.color,
              title: _title(item),
              code: _code(item),
              details: _details(item),
              instructor: item.instructor ?? '',
              room: _room(item),
              hours: item.effectiveSpan,
              semanticLabel: _label(item),
              clashes: clashes,
              filled: true,
              isOver: _end(item) <= minute,
              isCancelled: item.scrapped,
              onTap: () => widget.onItem(item),
              onLongPress: () => widget.onItem(item),
            ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8, left: 4),
          child: Row(
            spacing: AppDesign.spacingSm,
            children: [
              Text(
                day == null ? 'Sunday' : getDayName(day),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                formatDayMonth(widget.date),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        for (final banner in widget.banners)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: AppTappable(
              onTap: () => widget.onItem(banner),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: banner.color.withValues(alpha: 0.15),
                  borderRadius: AppDesign.borderRadiusSm,
                ),
                child: Text(
                  banner.title,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: banner.color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        if (items.isEmpty) widget.empty else ...rows,
        if (isToday && items.isNotEmpty)
          if (_dayAfter(now) case (final name, final first))
            DayAfterLine(
              day: name,
              time: _time(first),
              room: _room(first) ?? '',
              what: first.title,
            ),
      ],
    );
  }

  /// The next day with anything on it, by name, and its first thing.
  (String, CalendarItem)? _dayAfter(DateTime now) {
    for (var i = 1; i <= 7; i++) {
      final date = DateTime(now.year, now.month, now.day + i);
      final first = _sorted(date).where((i) => !i.scrapped).firstOrNull;
      if (first == null) continue;
      final day = calendarDayForIndex(date.weekday - 1);
      return (
        i == 1 ? 'Tomorrow' : day == null ? 'Sunday' : getDayName(day),
        first,
      );
    }
    return null;
  }
}
