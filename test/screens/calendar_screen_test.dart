import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/academic_calendar_event.dart';
import 'package:timetable_maker/models/campus.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/course_announcement.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/screens/calendar_screen.dart';
import 'package:timetable_maker/services/core/calendar_controller.dart';
import 'package:timetable_maker/services/data/exam_seating_service.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';
import 'package:timetable_maker/widgets/app_destinations.dart';
import 'package:timetable_maker/widgets/calendar/add_event_dialog.dart';
import 'package:timetable_maker/widgets/command_palette.dart';

import '../helpers/test_data.dart';

class _Source extends CalendarSource {
  final loading = Completer<void>();
  final today = DateTime.now();

  @override
  String? get uid => null;

  @override
  Future<CalendarData> fetch() async {
    await loading.future;
    return (
      timetables: <Timetable>[makeTimetable(courses: [makeCourse()])],
      studentId: '',
      exams: const <ExamSeating>[],
      courses: const <Course>[],
      prefs: null,
    );
  }

  @override
  Future<Timetable?> starting(List<Timetable> all, Timetable? saved) async => all.first;

  @override
  Stream<List<CourseAnnouncement>> announcements(List<String> codes, String campus) => Stream.value([
    CourseAnnouncement(
      id: 'quiz', title: 'Quiz 2', courseCode: 'CS F111', campus: Campus.hyderabad.code,
      eventDate: today, startTime: const TimeOfDay(hour: 17, minute: 0),
      authorUid: '', authorName: '', createdAt: today,
    ),
  ]);

  @override
  Future<List<AcademicCalendarEvent>> academicEvents(String campus) async =>
      [AcademicCalendarEvent(date: today, label: 'Founders Day', category: AcademicEventCategory.holiday)];
}

void main() {
  testWidgets('moving through the weeks on a phone keeps the screen reader\'s tree whole', (tester) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final source = _Source()..loading.complete();
    await tester.pumpWidget(MaterialApp(home: CalendarScreen(source: source)));
    await tester.pumpAndSettle();
    final monday = CalendarController.mondayOf(DateTime.now());
    for (final week in [-7, -14]) {
      await tester.tap(find.byTooltip('Previous week'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      for (var i = 0; i < 6; i++) {
        await tester.tap(find.text('${DateUtils.addDaysToDate(monday, week + i).day}').first, warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.takeException(), isNull, reason: '$week $i');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$week $i settled');
      }
    }
    expect(find.text('Test'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Today'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextButton, 'Today'), findsNothing);
    expect(find.text('Today'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a phone shows the day\'s holidays and announcements, and adds nothing until loaded', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final toasts = <String>[];
    ToastService.presenter = ({required message, required type, actionLabel, onAction, onNever}) => toasts.add(message);
    addTearDown(() => ToastService.presenter = null);

    final source = _Source();
    await tester.pumpWidget(MaterialApp(home: CalendarScreen(source: source)));
    await tester.pump();
    void addEvent() => CommandPaletteActions.entriesFor(DrawerScreen.calendar)
        .firstWhere((e) => e.label == 'Add event')
        .onSelect();
    addEvent();
    await tester.pump();
    expect(find.byType(AddEventDialog), findsNothing);
    expect(toasts.single, contains('still loading'));

    source.loading.complete();
    await tester.pumpAndSettle();
    expect(find.text('Founders Day'), findsOneWidget);
    expect(find.text('Quiz 2'), findsOneWidget);
    // Under the day's title, not in the list of timed things.
    expect(find.text('Nothing scheduled'), findsNothing);
    expect(find.text('No classes'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Quiz 2')).dy, lessThan(tester.getTopLeft(find.text('No classes')).dy));

    addEvent();
    await tester.pumpAndSettle();
    expect(find.byType(AddEventDialog), findsOneWidget);
  });
}
