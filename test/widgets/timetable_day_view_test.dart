import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/timetable_display.dart';
import 'package:timetable_maker/models/user_settings.dart';
import 'package:timetable_maker/widgets/timetable/course_palette.dart';
import 'package:timetable_maker/widgets/timetable/timetable_day_view.dart';

import '../helpers/preview_harness.dart';

void main() {
  setUpAll(loadPreviewFont);

  TimetableSlot slot(DayOfWeek day, List<int> hours, String code, String title) =>
      TimetableSlot(
        day: day,
        hours: hours,
        courseCode: code,
        courseTitle: title,
        sectionId: 'L1',
        instructor: 'APURBA DAS',
        room: 'F102',
      );
  final slots = [
    slot(DayOfWeek.T, [2], 'CS F211', 'Data Structures and Algorithms'),
    slot(DayOfWeek.T, [5], 'MATH F211', 'Mathematics III'),
    slot(DayOfWeek.T, [7, 8], 'PHY F110', 'Physics Laboratory'),
    slot(DayOfWeek.W, [3], 'ECON F211', 'Principles of Economics'),
  ];

  Widget view(DateTime now, {ThemeData? theme}) => RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TimetableDayView(
                slots: slots,
                palette: CoursePalette.forCourses(
                  context,
                  slots.map((s) => s.courseCode),
                ),
                now: () => now,
              ),
            ),
          ),
        ),
      );

  // 22 December 2026 is a Tuesday.
  testWidgets('opens on today with what is on now and next', (tester) async {
    usePreviewSurface(tester, const Size(820, 1700));
    await tester.pumpWidget(view(DateTime(2026, 12, 22, 9, 20)));
    expect(find.text('Tuesday · 3 classes'), findsOneWidget);
    expect(find.text('Now'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('2 hours free'), findsOneWidget);
    expect(find.text('1 hour free'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1200);
    await tester.pumpAndSettle();
    expect(find.text('Wednesday · 1 class'), findsOneWidget);
    expect(find.text('Next'), findsNothing); // only today has a next

    await tester.tap(find.text('Sat'));
    await tester.pumpAndSettle();
    expect(find.text('No classes on Saturday'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the ten minutes between classes are not "Now"', (tester) async {
    await tester.pumpWidget(view(DateTime(2026, 12, 22, 9, 55)));
    expect(find.text('Now'), findsNothing);
    expect(find.text('Next'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Sunday opens on Monday', (tester) async {
    await tester.pumpWidget(view(DateTime(2026, 12, 20, 12)));
    expect(find.text('No classes on Monday'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('the phone layout is stored apart from the computer one', () {
    const settings = TimetableSettings(
      size: TimetableSize.medium,
      layout: TimetableLayout.vertical,
    );
    expect(settings.toJson().containsKey('phoneLayout'), isFalse);
    final picked = settings.copyWith(phoneLayout: TimetableLayout.agenda);
    final restored = TimetableSettings.fromJson(picked.toJson());
    expect(restored.phoneLayout, TimetableLayout.agenda);
    expect(restored.layout, TimetableLayout.vertical);
  });

  for (final (name, brightness) in previewBrightnesses) {
    testWidgets('renders — $name', (tester) async {
      usePreviewSurface(tester, const Size(820, 1700));
      await tester.pumpWidget(
        view(DateTime(2026, 12, 22, 9, 20), theme: previewTheme(brightness)),
      );
      await capturePreview(tester, 'day_view_$name');
      await tester.pumpWidget(const SizedBox());
    });
  }
}
