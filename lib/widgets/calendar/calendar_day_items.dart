import '../../models/calendar_event.dart';
import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../models/academic_calendar_event.dart';
import '../../models/course.dart';
import '../../services/core/calendar_controller.dart';
import '../../services/data/config_service.dart';
import '../../utils/calendar_period.dart';
import '../../utils/datetime_utils.dart';
import 'calendar_item.dart';

/// What the calendar shows on one day: classes, exams, the student's own events
/// and the banners above them.
class CalendarDayItems {
  const CalendarDayItems({
    required this.calendar,
    required this.config,
    required this.showExams,
    required this.courseColor,
    required this.categoryColor,
    required this.announcementColor,
    required this.scheme,
  });

  final CalendarController calendar;
  final ConfigService config;

  /// False when the exam dates on hand are another term's.
  final bool showExams;
  final Color Function(String courseCode) courseColor;
  final Color Function(AcademicEventCategory category) categoryColor;
  final Color announcementColor;
  final ColorScheme scheme;

  /// Day-column items for [day]. Null means Sunday, which only has exams.
  List<CalendarItem> forDay(DayOfWeek? day, {DateTime? date}) {
    final items = <CalendarItem>[];
    if (calendar.selected == null) {
      _addCustomEvents(items, day, date);
      return items;
    }

    final period = date != null ? _periodForDate(date) : CalendarPeriod.classes;

    // During exam periods, show exams instead of recurring classes
    if (period == CalendarPeriod.midsem || period == CalendarPeriod.endsem) {
      if (date != null) {
        items.addAll(_examItemsForDate(date, period));
      }
      // Still show custom events during exam weeks
      _addCustomEvents(items, day, date);
      return items;
    }

    // No classes on Sunday.
    if (day == null) return items;

    // Nor on holidays, "classwork suspended" days, recess, or outside the
    // first-to-last day of classes. Same rule as the .ics export and feed.
    if (date != null &&
        !hasClassOn(
          calendar.academicEvents,
          date,
          semesterStart: config.semesterStart,
          semesterEnd: config.semesterEnd,
        )) {
      _addCustomEvents(items, day, date);
      return items;
    }

    // Collect raw per-hour entries grouped by section identity
    final sectionSlots = <String, RawSlotGroup>{};

    for (final sel in calendar.selected!.selectedSections) {
      for (final entry in sel.section.schedule) {
        if (entry.days.contains(day)) {
          final groupKey = '${sel.courseCode}|${sel.sectionId}';
          sectionSlots.putIfAbsent(
            groupKey,
            () => RawSlotGroup(
              courseCode: sel.courseCode,
              sectionId: sel.sectionId,
              room: sel.section.room,
              instructor: _dedupeInstructor(sel.section.instructor),
              color: courseColor(sel.courseCode),
              hours: [],
            ),
          );
          sectionSlots[groupKey]!.hours.addAll(entry.hours);
        }
      }
    }

    // Merge consecutive hours into spans
    for (final group in sectionSlots.values) {
      final sorted = group.hours.toList()..sort();
      int spanStart = sorted.first;
      int spanEnd = spanStart;

      for (int i = 1; i < sorted.length; i++) {
        if (sorted[i] == spanEnd + 1) {
          spanEnd = sorted[i];
        } else {
          items.add(_makeClassItem(group, day, date, spanStart, spanEnd));
          spanStart = sorted[i];
          spanEnd = spanStart;
        }
      }
      items.add(_makeClassItem(group, day, date, spanStart, spanEnd));
    }

    _addCustomEvents(items, day, date);

    return items;
  }

  List<CalendarItem> bannersFor(DateTime date) {
    final items = <CalendarItem>[];

    // Academic calendar (holidays, add/drop deadlines, exam windows).
    for (final ev in calendar.academicEvents) {
      if (!ev.coversDay(date)) continue;
      items.add(
        CalendarItem(
          type: CalendarItemType.academic,
          title: ev.label,
          subtitle:
              ev.isRange
                  ? 'Academic calendar · multi-day'
                  : 'Academic calendar',
          hour: 0,
          color: categoryColor(ev.category),
          slotKey: 'acad-${ev.category.name}-${ev.label}-${date.day}',
        ),
      );
    }

    for (final ann in calendar.announcements) {
      if (DateUtils.isSameDay(ann.eventDate, date)) {
        items.add(
          CalendarItem(
            type: CalendarItemType.announcement,
            title: ann.title,
            subtitle: [
              ann.courseCode,
              if (ann.startTime case final from?)
                [
                  CalendarEvent.formatTime(from),
                  if (ann.endTime case final to?) CalendarEvent.formatTime(to),
                ].join(' – '),
            ].join(' · '),
            hour: ann.startTime?.hour ?? 0,
            color: announcementColor,
            announcement: ann,
            slotKey: 'ann-${ann.id}',
          ),
        );
      }
    }

    return items;
  }

  void _addCustomEvents(List<CalendarItem> items, DayOfWeek? day, DateTime? date) {
    if (day == null) return; // Custom events are Mon–Sat only.
    for (final event in calendar.events) {
      if (event.day == day) {
        final key = 'event-${event.id}-${event.hour}';
        final anyScrapped = event.occupiedHours.any(
          (h) => calendar.isCancelled('event-${event.id}-$h', on: date),
        );
        items.add(
          CalendarItem(
            type: CalendarItemType.customEvent,
            title: event.title,
            subtitle: event.professorName ?? event.description ?? '',
            hour: event.hour,
            spanHours: event.durationHours,
            color:
                event.type == 'prof_meeting'
                    ? courseColor('_prof_meeting')
                    : courseColor('_custom_event'),
            slotKey: key,
            scrapped: anyScrapped,
            event: event,
          ),
        );
      }
    }
  }

  List<CalendarItem> _examItemsForDate(DateTime date, CalendarPeriod period) {
    final items = <CalendarItem>[];
    if (!showExams) return items;

    final isMidsem = period == CalendarPeriod.midsem;
    final examLabel = isMidsem ? 'Midsem' : 'Compre';

    final processedCourses = <String>{};
    for (final sel in calendar.selected!.selectedSections) {
      if (processedCourses.contains(sel.courseCode)) continue;
      processedCourses.add(sel.courseCode);

      final course = calendar.courses[sel.courseCode];
      if (course == null) continue;

      final exam = isMidsem ? course.midSemExam : course.endSemExam;
      if (exam == null) continue;

      if (exam.date.year != date.year ||
          exam.date.month != date.month ||
          exam.date.day != date.day) {
        continue;
      }

      // Map TimeSlot to grid hours using campus-specific times
      final campusCode = calendar.selected!.campus.code;
      final examTimes =
          ExamSlotConstants.campusExamStartTimes[campusCode] ??
          ExamSlotConstants.campusExamStartTimes['hyderabad']!;
      final examLabels =
          ExamSlotConstants.campusTimeSlotNames[campusCode] ??
          ExamSlotConstants.defaultTimeSlotNames;

      final examStartTime = examTimes[exam.timeSlot]!;
      final examStartHour = examStartTime[0];
      final examStartMin = examStartTime[1];

      // Fractional grid position: hour 1.0 = 8:00 AM, 2.5 = 9:30 AM, etc.
      final fractionalStart = (examStartHour - 8) + 1 + examStartMin / 60.0;
      // Integer hour for mobile list view (floor to nearest hour row)
      final gridHour = (examStartHour - 8) + 1;

      final durationMin =
          isMidsem
              ? ScheduleConstants.midsemExamDuration.inMinutes
              : ScheduleConstants.endsemExamDuration.inMinutes;
      final fractionalDuration = durationMin / 60.0;
      final intSpan = (durationMin / 60).ceil();

      final timeLabel = examLabels[exam.timeSlot] ?? '';

      // Look up exam room if we have student ID
      final roomInfo = calendar.examRooms[sel.courseCode];

      items.add(
        CalendarItem(
          type: CalendarItemType.exam,
          title: '${sel.courseCode} ${examLabel.toLowerCase()}',
          subtitle: timeLabel,
          examRoom: roomInfo?.roomNo,
          courseCode: sel.courseCode,
          hour: gridHour,
          spanHours: intSpan,
          fractionalHour: fractionalStart,
          fractionalSpan: fractionalDuration,
          color:
              isMidsem
                  ? scheme.tertiary
                  : scheme.error,
          slotKey: 'exam-${sel.courseCode}-${date.day}',
          scrapped: false,
          examDate: formatDayMonthYear(date),
        ),
      );
    }
    return items;
  }

  CalendarItem _makeClassItem(
    RawSlotGroup group,
    DayOfWeek day,
    DateTime? date,
    int startHour,
    int endHour,
  ) {
    final span = endHour - startHour + 1;
    final key = 'class-${day.name}-$startHour';
    final anyScrapped = List.generate(
      span,
      (i) => startHour + i,
    ).any((h) => calendar.isCancelled('class-${day.name}-$h', on: date));

    return CalendarItem(
      type: CalendarItemType.classSlot,
      title: group.courseCode,
      courseCode: group.courseCode,
      subtitle: '${group.sectionId}  ·  ${roomLabel(group.room)}',
      hour: startHour,
      spanHours: span,
      color: group.color,
      instructor: group.instructor,
      courseTitle: Course.usableTitle(
        group.courseCode,
        calendar.courses[group.courseCode]?.courseTitle ?? '',
      ),
      sectionId: group.sectionId,
      room: group.room,
      slotKey: key,
      scrapped: anyScrapped,
    );
  }

  CalendarPeriod _periodForDate(DateTime date) => calendarPeriodForDate(
    date,
    midsemStart: config.midsemStart,
    midsemEnd: config.midsemEnd,
    endsemStart: config.endsemStart,
    endsemEnd: config.endsemEnd,
  );

  static String _dedupeInstructor(String raw) {
    final parts = raw
        .split(RegExp(r'[,/]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);
    final seen = <String>{};
    final unique = <String>[];
    for (final p in parts) {
      if (seen.add(p.toLowerCase())) unique.add(p);
    }
    return unique.join(', ');
  }
}
