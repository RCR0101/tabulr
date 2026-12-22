import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/cgpa_data.dart';
import 'package:timetable_maker/models/course_type.dart';
import 'package:timetable_maker/screens/grade_planner_screen.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';

import '../helpers/preview_harness.dart';

void main() {
  setUpAll(loadPreviewFont);

  CourseEntry course(String code, String title, double units, [String? grade]) =>
      CourseEntry(
        courseCode: code,
        courseTitle: title,
        credits: units,
        courseType: CourseType.normal,
        grade: grade,
      );
  SemesterData sem(String name, List<CourseEntry> courses) =>
      SemesterData(semesterName: name, courses: courses);

  final data = CGPAData(
    semesters: {
      '1-1': sem('1-1', [
        course('MATH F111', 'Mathematics I', 3, 'B'),
        course('PHY F111', 'Mechanics, Oscillations and Waves', 3, 'A-'),
        course('CS F111', 'Computer Programming', 4, 'B'),
      ]),
      '1-2': sem('1-2', [
        course('MATH F112', 'Mathematics II', 3),
        course('EEE F111', 'Electrical Sciences', 3),
        course('CHEM F111', 'General Chemistry', 3),
        course('BITS F112', 'Technical Report Writing', 2, 'A'),
      ]),
    },
  );

  Widget screen([ThemeData? theme]) => RepaintBoundary(
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: GradePlannerScreen(cgpaData: data),
    ),
  );

  testWidgets('opens on the ungraded semester and plans around known grades', (
    tester,
  ) async {
    usePreviewSurface(tester, const Size(2600, 1800));
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.text('MATH F112'), findsOneWidget);
    expect(find.byTooltip('Fixed at A'), findsOneWidget);
    expect(find.textContaining('your 3 open courses'), findsOneWidget);

    await tester.tap(find.byTooltip('Fix the MATH F112 grade'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('B · 8 points'));
    await tester.pumpAndSettle();
    expect(find.textContaining('your 2 open courses'), findsOneWidget);
  });

  for (final (name, brightness) in previewBrightnesses) {
    for (final (kind, size) in [
      ('desktop', const Size(2600, 1700)),
      ('phone', const Size(820, 2000)),
    ]) {
      testWidgets('grade planner $kind — $name', (tester) async {
        usePreviewSurface(tester, size);
        await tester.pumpWidget(
          screen(
            brightness == Brightness.dark
                ? ThemeService().getDarkThemeData(AppTheme.githubDark)
                : ThemeService().getLightThemeData(AppTheme.githubDark),
          ),
        );
        await tester.pumpAndSettle();
        await capturePreview(tester, 'grade_planner_${kind}_$name');
      });
    }
  }
}
