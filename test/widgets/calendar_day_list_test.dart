import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/calendar_event.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/calendar/calendar_day_list.dart';
import 'package:timetable_maker/widgets/calendar/calendar_item.dart';

import '../helpers/preview_harness.dart';

void main() {
  setUpAll(loadPreviewFont);

  CalendarItem lesson(String code, String title, String section, int hour, {int span = 1, bool cancelled = false, Color color = const Color(0xff00881a)}) =>
      CalendarItem(
        type: CalendarItemType.classSlot, title: code, courseTitle: title, sectionId: section, subtitle: '',
        room: 'F10$hour', instructor: 'Chittaranjan Hota', hour: hour, spanHours: span, color: color,
        slotKey: '$code $hour', scrapped: cancelled,
      );
  final event = CalendarItem(
    type: CalendarItemType.customEvent, title: 'Gym', subtitle: '', hour: 11, color: const Color(0xff745100), slotKey: 'gym',
    event: CalendarEvent(id: 'gym', title: 'Gym', type: 'custom', day: DayOfWeek.F, hour: 11,
        startTime: const TimeOfDay(hour: 18, minute: 0), endTime: const TimeOfDay(hour: 19, minute: 15)),
  );
  final friday = [
    lesson('CS F212', 'Database Systems', 'T1', 1),
    lesson('CS F211', 'Data Structures and Algorithms', 'L1', 4, color: const Color(0xff5d338e)),
    lesson('HSS F235', 'Introductory Philosophy', 'L1', 5, cancelled: true, color: const Color(0xffb23176)),
    lesson('CS F241', 'Microprocessors and Interfacing', 'P1', 8, span: 2, color: const Color(0xff1365c4)),
    event,
  ];
  // 15 January 2027 is a Friday.
  final date = DateTime(2027, 1, 15);
  final pressed = <String>[];

  Widget list(DateTime now, {List<CalendarItem>? items, Brightness brightness = Brightness.light}) => RepaintBoundary(
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.light
          ? ThemeService().getLightThemeData(AppTheme.githubDark)
          : ThemeService().getDarkThemeData(AppTheme.githubDark),
      home: Scaffold(
        body: CalendarDayList(
          date: date,
          now: () => now,
          itemsOn: (on) => on.day == 15 ? [...(items ?? friday)] : on.weekday == DateTime.monday ? [lesson('CS F212', 'Database Systems', 'L1', 2)] : [],
          banners: const [],
          empty: const Text('Nothing scheduled'),
          onItem: (i) => pressed.add(i.slotKey),
          onFreeHour: (h) => pressed.add('free $h'),
        ),
      ),
    ),
  );

  for (final (name, brightness) in previewBrightnesses) {
    testWidgets('today starts from what is next, in its room - $name', (tester) async {
      usePreviewSurface(tester, const Size(780, 1500));
      pressed.clear();
      await tester.pumpWidget(list(DateTime(2027, 1, 15, 10, 18), brightness: brightness));
      expect(find.text('Next, in 42 min'), findsOneWidget);
      expect(find.text('F104'), findsOneWidget);
      expect(find.textContaining('Chittaranjan Hota'), findsNWidgets(2)); // not for the one over, or the one cancelled
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('Monday starts at 9AM in F102, CS F212', findRichText: true), findsOneWidget);
      // 9 AM is gone, and the cancelled class still has its hour.
      expect(find.text('9AM'), findsNothing);
      for (final hour in ['10AM', '1PM', '2PM', '5PM']) {
        await tester.tap(find.text(hour));
      }
      await tester.tap(find.text('Gym'));
      expect(pressed, ['free 3', 'free 6', 'free 7', 'free 10', 'gym']);
      expect(tester.takeException(), isNull);
      await capturePreview(tester, 'calendar_day_$name');
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('an event is on until its own end, and another day has no "Now"', (tester) async {
    await tester.pumpWidget(list(DateTime(2027, 1, 15, 19, 5)));
    expect(find.text('Now, ends in 10 min'), findsOneWidget);
    await tester.pumpWidget(list(DateTime(2027, 1, 14, 10)));
    expect(find.textContaining(RegExp('Now|Next')), findsNothing);
    expect(find.text('Database Systems'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an exam shows its room, and what overlaps it says so', (tester) async {
    await tester.pumpWidget(list(DateTime(2027, 1, 15, 7), items: [
      CalendarItem(type: CalendarItemType.exam, title: 'CS F211 midsem', subtitle: '9:30 AM - 11:00 AM', examRoom: 'C-101',
          courseCode: 'CS F211', hour: 2, fractionalHour: 2.5, fractionalSpan: 1.5, spanHours: 2, color: Colors.teal, slotKey: 'x'),
      lesson('CS F212', 'Database Systems', 'L1', 3),
    ]));
    expect(find.text('Next, in 2 h 30 min'), findsOneWidget);
    expect(find.text('C-101'), findsOneWidget);
    expect(find.textContaining('Clashes', findRichText: true), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox());
  });
}
