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
  final opened = <int>[];
  final slots = [
    slot(DayOfWeek.T, [2], 'CS F211', 'Data Structures and Algorithms'),
    slot(DayOfWeek.T, [5], 'MATH F211', 'Mathematics III'),
    slot(DayOfWeek.T, [7, 8], 'PHY F110', 'Physics Laboratory'),
    slot(DayOfWeek.W, [3], 'ECON F211', 'Principles of Economics'),
  ];

  Widget view(DateTime now, {ThemeData? theme, bool Function(DateTime)? classes, List<TimetableSlot>? week}) => RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TimetableDayView(
                slots: week ?? slots,
                palette: CoursePalette.forCourses(
                  context,
                  slots.map((s) => s.courseCode),
                ),
                now: () => now,
                hasClassOn: classes ?? (_) => true,
                onFreeHour: (_, hour) => opened.add(hour),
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
    expect(find.text('Now, ends in 30 min'), findsOneWidget);
    expect(find.textContaining('Next'), findsNothing); // one answer at a time
    expect(find.text('Tomorrow starts at 10AM in F102, ECON F211', findRichText: true), findsOneWidget);
    // Two free hours before maths, one before the lab, each its own button.
    opened.clear();
    for (final hour in ['10AM', '11AM', '1PM']) {
      await tester.tap(find.text(hour));
    }
    expect(opened, [3, 4, 6]);

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1200);
    await tester.pumpAndSettle();
    expect(find.text('Wednesday · 1 class'), findsOneWidget);
    expect(find.textContaining('ends in'), findsNothing); // only today is followed

    await tester.tap(find.text('Sat'));
    await tester.pumpAndSettle();
    expect(find.text('No classes on Saturday'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the ten minutes between classes are not "Now"', (tester) async {
    await tester.pumpWidget(view(DateTime(2026, 12, 22, 9, 55)));
    expect(find.textContaining('Now'), findsNothing);
    expect(find.text('Next, in 2 h 5 min'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a holiday has no current or next class, and is not skipped over', (tester) async {
    final tuesday = DateTime(2026, 12, 22, 9, 20);
    await tester.pumpWidget(view(tuesday, classes: (_) => false));
    expect(find.textContaining(RegExp('Now|Next|Tomorrow')), findsNothing);
    expect(find.text('Data Structures and Algorithms'), findsOneWidget);
    // Wednesday is the holiday: next is the Tuesday after.
    await tester.pumpWidget(view(tuesday, classes: (d) => d.weekday != DateTime.wednesday));
    await tester.scrollUntilVisible(find.textContaining('Tuesday starts', findRichText: true), 200,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('once the last class is over, nothing is next', (tester) async {
    await tester.pumpWidget(view(DateTime(2026, 12, 22, 16)));
    expect(find.textContaining(RegExp('Now|Next')), findsNothing);
    expect(find.text('10AM'), findsNothing); // nor is a past hour free
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('every class says who teaches it, however many they are', (tester) async {
    usePreviewSurface(tester, const Size(780, 1700));
    const many = 'Aruna Malapati, Chittaranjan Hota, Jabez Christopher, Manik Gupta';
    await tester.pumpWidget(view(DateTime(2026, 12, 22, 7), week: [
      ...slots,
      TimetableSlot(day: DayOfWeek.T, hours: [10], courseCode: 'CS F301', courseTitle: 'Principles of Programming Languages',
          sectionId: 'L1', instructor: many, room: 'F102'),
    ]));
    expect(find.textContaining('APURBA DAS'), findsNWidgets(3));
    final names = tester.widget<Text>(find.text(many));
    expect(names.maxLines, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('two classes at one hour both show, and say they clash', (tester) async {
    usePreviewSurface(tester, const Size(820, 1700));
    await tester.pumpWidget(view(DateTime(2026, 12, 22, 9, 20), week: [
      ...slots, slot(DayOfWeek.T, [5], 'HSS F235', 'Introductory Philosophy'),
    ]));
    for (final title in ['Mathematics III', 'Introductory Philosophy']) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.textContaining('Clashes', findRichText: true), findsNWidgets(2));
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
