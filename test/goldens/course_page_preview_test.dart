import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/course_history.dart';
import 'package:timetable_maker/models/prerequisite.dart';
import 'package:timetable_maker/screens/course_screen.dart';
import 'package:timetable_maker/services/data/course_history_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';

import 'package:timetable_maker/services/ui/theme_service.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

/// Checks what the course page says, and writes PNGs of it.
void main() {
  setUpAll(loadPreviewFont);

  CoursePrerequisites needs(String code, List<String> first) =>
      CoursePrerequisites(
        courseCode: code,
        hasPrerequisites: first.isNotEmpty,
        groups: [
          for (final c in first)
            PrerequisiteGroup([Prerequisite(courseCode: c, type: 'pre')]),
        ],
      );

  setUp(() {
    CoursesMasterService().seedForTest([
      for (final (code, title) in [
        ('CS F211', 'Data Structures & Algorithms'),
        ('CS F111', 'Computer Programming'),
        ('CS F222', 'Discrete Structures for Computer Science'),
        ('CS F364', 'Design & Analysis of Algorithms'),
        ('CS F999', 'A Course That Is Not Running'),
      ])
        CourseMasterEntry(
          courseCode: code,
          title: title,
          credits: 4,
          type: 'Normal',
        ),
    ]);
    Map<String, dynamic> term(String id, String who) => {
      'term': id,
      'courses': {
        'CS F211': {
          'ic': [who],
          'instructors': [who, 'PROF SECOND NAME'],
          'sections': 6,
        },
      },
    };
    CourseHistoryService().seedForTest(
      CourseHistory.fromBundle([
        term('2024-25-2', 'ASHA RAO'),
        term('2025-26-2', 'VIKRAM SEN'),
      ]),
    );
    CourseScreen.signedInForTest = true;
    CourseScreen.prerequisitesForTest = [
      needs('CS F211', ['CS F111', 'CS F222']),
      needs('CS F364', ['CS F211']),
    ];
    CourseScreen.offeredForTest = [
      makeCourse(
        courseCode: 'CS F211',
        courseTitle: 'Data Structures & Algorithms',
        sections: [
          for (var i = 1; i <= 8; i++)
            makeSection(
              sectionId: 'L$i',
              days: [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F],
              hours: [i],
              instructor: 'VIKRAM SEN',
            ),
          for (var i = 1; i <= 2; i++)
            makeSection(
              sectionId: 'P$i',
              type: SectionType.P,
              days: [DayOfWeek.T],
              hours: [i, i + 1],
              instructor: 'Prof Second Name',
            ),
        ],
        midSemExam: makeExam(
          date: DateTime(2026, 3, 10),
          timeSlot: TimeSlot.MS1,
        ),
      ),
      // Listed without sections, so it is not really running.
      makeCourse(courseCode: 'CS F999', sections: []),
    ];
  });
  tearDown(() {
    CourseScreen.signedInForTest = null;
    CourseScreen.prerequisitesForTest = null;
    CourseScreen.offeredForTest = null;
    CourseHistoryService().seedForTest(CourseHistory.empty);
    CoursesMasterService().resetForTest();
  });

  Future<void> show(
    WidgetTester tester,
    String code,
    Size size, [
    Brightness brightness = Brightness.light,
  ]) async {
    usePreviewSurface(tester, size);
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme:
              brightness == Brightness.dark
                  ? ThemeService().getDarkThemeData(AppTheme.githubDark)
                  : ThemeService().getLightThemeData(AppTheme.githubDark),
          home: CourseScreen(code: code),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openTab(WidgetTester tester, String name) async {
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
  }

  for (final (name, brightness) in previewBrightnesses) {
    for (final (device, size) in [
      ('phone', const Size(820, 2000)),
      ('desktop', const Size(2400, 1500)),
    ]) {
      testWidgets('course page - $device $name', (tester) async {
        await show(tester, 'CS F211', size, brightness);
        expect(find.text('Data Structures & Algorithms'), findsWidgets);
        expect(find.text('Show all 10 sections'), findsOneWidget);
        expect(find.text('Practicals  ·  2'), findsOneWidget);
        await capturePreview(tester, 'course_page_${device}_$name');
        if (device == 'phone') await openTab(tester, 'Prerequisites');
        expect(find.text('What it opens up'), findsOneWidget);
        if (device == 'phone') {
          await capturePreview(tester, 'course_page_needs_$name');
          await openTab(tester, 'Who teaches it');
        }
        expect(find.textContaining('Asha Rao'), findsOneWidget);
        expect(find.text('2 semesters, last in Sem 2 · 2025-26'), findsOneWidget);
        expect(find.text('Ran in 2 of 2 semesters'), findsOneWidget);
        expect(tester.takeException(), isNull);
        if (device == 'phone') {
          await capturePreview(tester, 'course_page_past_$name');
        }
      });
    }
  }

  testWidgets('a course it opens up leads to its own page', (tester) async {
    await show(tester, 'CS F211', const Size(820, 2000));
    await openTab(tester, 'Prerequisites');
    await tester.tap(find.textContaining('CS F364 ·'));
    await tester.pumpAndSettle();
    expect(find.text('Design & Analysis of Algorithms'), findsWidgets);
    expect(find.text('Not running this semester.'), findsOneWidget);
  });

  testWidgets('a name leads to everything that person taught', (tester) async {
    await show(tester, 'CS F211', const Size(820, 2000));
    await openTab(tester, 'Who teaches it');
    await tester.tap(find.text('Prof Second Name').first);
    await tester.pumpAndSettle();
    expect(find.text('1 course over 2 semesters on record'), findsOneWidget);
  });

  testWidgets('a course listed without sections is not running', (
    tester,
  ) async {
    await show(tester, 'CS F999', const Size(820, 2000));
    expect(find.text('Not running this semester.'), findsOneWidget);
    await openTab(tester, 'Prerequisites');
    expect(find.text('No prerequisites listed.'), findsOneWidget);
  });

  testWidgets('a guest sees the semester and is told what needs signing in', (
    tester,
  ) async {
    CourseScreen.signedInForTest = false;
    await show(tester, 'CS F211', const Size(820, 2000));
    expect(find.text('This semester'), findsOneWidget);
    expect(find.textContaining('Sign in with Google to see'), findsOneWidget);
    expect(find.text('Past papers and notes'), findsNothing);
    expect(find.text('What it needs'), findsNothing);
  });
}
