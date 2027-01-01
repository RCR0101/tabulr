import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/academic_calendar_event.dart';
import 'package:timetable_maker/models/calendar_event.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/course_announcement.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/calendar_controller.dart';
import 'package:timetable_maker/services/data/config_service.dart';
import 'package:timetable_maker/widgets/calendar/calendar_day_items.dart';
import 'package:timetable_maker/widgets/calendar/calendar_item.dart';

import '../helpers/test_data.dart';

class _Source extends CalendarSource {
  _Source(this.data, this.holidays);
  final CalendarData data;
  final List<AcademicCalendarEvent> holidays;

  @override
  String? get uid => null;
  @override
  Future<CalendarData> fetch() async => data;
  @override
  Future<Timetable?> starting(List<Timetable> all, Timetable? saved) async => all.firstOrNull;
  @override
  Stream<List<CourseAnnouncement>> announcements(List<String> codes, String campus) =>
      const Stream.empty();
  @override
  Future<List<AcademicCalendarEvent>> academicEvents(String campus) async => holidays;
}

void main() {
  test('things on at the same time sit side by side', () {
    CalendarItem at(String title, int hour, int span, [CalendarItemType type = CalendarItemType.customEvent]) =>
        CalendarItem(type: type, title: title, subtitle: '', hour: hour, spanHours: span, color: Colors.red, slotKey: title);
    Map<String, (double, double)> placed(List<CalendarItem> items) =>
        {for (final p in sideBySide(items)) p.item.title: (p.left, p.width)};
    expect(placed([at('talk', 2, 3), at('gym', 3, 1), at('lab', 5, 2)]),
        {'talk': (0, .5), 'gym': (.5, .5), 'lab': (0, 1)});
    // The exam keeps room for its name.
    expect(placed([at('talk', 2, 3), at('gym', 3, 1), at('exam', 3, 2, CalendarItemType.exam)])['exam'], (0, .65));
    expect(placed([at('exam', 3, 2, CalendarItemType.exam)])['exam'], (0, 1));
  });

  test('an event lasting several hours says so', () {
    final talk = CalendarEvent(id: 'e', title: 'Talk', type: 'other', day: DayOfWeek.M, hour: 2, durationHours: 3);
    expect(talk.timeRangeLabel, '9:00-11:50 AM');
  });

  final config = ConfigService();
  // The first Monday after classes start, and the exam week's first day.
  final start = config.semesterStart.add(const Duration(days: 7));
  final monday = DateTime(start.year, start.month, start.day - start.weekday + 1);
  final examDay = config.midsemStart;

  final lab = makeSection(days: [DayOfWeek.M], hours: [2, 3, 5]);
  final course = makeCourse(
    courseCode: 'A F111',
    sections: [lab],
    midSemExam: ExamSchedule(date: examDay, timeSlot: TimeSlot.MS1),
  );
  final tt = makeTimetable(
    courses: [course],
    selectedSections: [
      SelectedSection(courseCode: 'A F111', sectionId: lab.sectionId, section: lab),
    ],
  );
  CalendarEvent gym(DayOfWeek day) =>
      CalendarEvent(id: 'gym', title: 'Gym', type: 'custom', day: day, hour: 9, durationHours: 1);

  Future<CalendarDayItems> open({
    List<AcademicCalendarEvent> holidays = const [],
    List<DayOfWeek> gymOn = const [DayOfWeek.M],
    bool showExams = true,
    bool withTimetable = true,
  }) async {
    final c = CalendarController(
      _Source((
        timetables: [if (withTimetable) tt],
        studentId: '',
        exams: const [],
        courses: [course],
        prefs: {
          'customEvents': [for (final d in gymOn) gym(d).toJson()],
        },
      ), holidays),
    );
    addTearDown(c.dispose);
    await c.load();
    await pumpEventQueue();
    return CalendarDayItems(
      calendar: c,
      config: config,
      showExams: showExams,
      courseColor: (_) => Colors.blue,
      categoryColor: (_) => Colors.red,
      announcementColor: Colors.orange,
      scheme: const ColorScheme.light(),
    );
  }

  List<String> keys(List<CalendarItem> items) => [for (final i in items) i.slotKey];

  // Saved cancellations are stored under these keys, so they must not change.
  test('a class day joins hours in a row, and marks what was cancelled', () async {
    final day = await open();
    day.calendar.weekStart = monday;
    day.calendar.cancelSlot('class-M-3');
    final items = day.forDay(DayOfWeek.M, date: monday);
    expect(keys(items), ['class-M-2', 'class-M-5', 'event-gym-9']);
    expect([for (final i in items) i.spanHours], [2, 1, 1]);
    expect([for (final i in items) i.scrapped], [true, false, false]);
    // That week only: the Monday after, it is back.
    final after = day.forDay(DayOfWeek.M, date: DateUtils.addDaysToDate(monday, 7));
    expect([for (final i in after) i.scrapped], everyElement(isFalse));
  });

  test('a holiday keeps only the student\'s events, under its own banner', () async {
    final day = await open(
      holidays: [
        AcademicCalendarEvent(
          date: monday,
          label: 'Founders Day',
          category: AcademicEventCategory.holiday,
        ),
      ],
    );
    expect(keys(day.forDay(DayOfWeek.M, date: monday)), ['event-gym-9']);
    expect(day.bannersFor(monday).single.title, 'Founders Day');
    expect(day.bannersFor(monday.add(const Duration(days: 1))), isEmpty);
  });

  test('an exam week shows exams in place of classes, and keeps events', () async {
    final weekday = calendarDay(examDay);
    final exam = 'exam-A F111-${examDay.day}';
    expect(
      keys((await open(gymOn: [weekday])).forDay(weekday, date: examDay)),
      [exam, 'event-gym-9'],
    );
    // Exam dates from another campus or term are not this timetable's.
    expect(
      keys((await open(gymOn: [weekday], showExams: false)).forDay(weekday, date: examDay)),
      ['event-gym-9'],
    );
    // Sunday has exams and nothing else.
    expect(keys((await open(gymOn: [weekday])).forDay(null, date: examDay)), [exam]);
  });

  test('Sunday is empty in class weeks, and events show without a timetable', () async {
    final sunday = monday.add(const Duration(days: 6));
    expect((await open()).forDay(null, date: sunday), isEmpty);
    expect(
      keys((await open(withTimetable: false)).forDay(DayOfWeek.M, date: monday)),
      ['event-gym-9'],
    );
  });
}

DayOfWeek calendarDay(DateTime d) => DayOfWeek.values[d.weekday - 1];
