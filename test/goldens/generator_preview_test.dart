import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/timetable_generator_widget.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

final _courses = [
  for (final (i, c) in const [
    ('CS F211', 'Data Structures and Algorithms'),
    ('CS F212', 'Database Systems'),
    ('CS F213', 'Object Oriented Programming'),
    ('HSS F222', 'Linguistics'),
  ].indexed)
    makeCourse(courseCode: c.$1, courseTitle: c.$2, sections: [
      makeSection(sectionId: 'L1', days: [DayOfWeek.M, DayOfWeek.W], hours: [i + 2]),
      makeSection(sectionId: 'L2', days: [DayOfWeek.T, DayOfWeek.Th], hours: [i + 5]),
    ]),
];

void main() {
  setUpAll(loadPreviewFont);

  Future<void> pick(WidgetTester tester, String code, int field) async {
    final f = find.byType(TextField).at(field);
    await tester.ensureVisible(f);
    await tester.enterText(f, code);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.tap(find.text(code).last);
    await tester.pumpAndSettle();
  }

  for (final (name, size) in [
    ('desktop', const Size(1400, 1000)),
    ('phone', const Size(390, 844)),
  ]) {
    for (final b in Brightness.values) {
      testWidgets('generator $name ${b.name}', (tester) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: b == Brightness.dark
              ? ThemeService().getDarkThemeData(AppTheme.tabulr)
              : ThemeService().getLightThemeData(AppTheme.tabulr),
          home: Scaffold(
            body: TimetableGeneratorWidget(
              availableCourses: _courses,
              currentCourses: const {'CS F211', 'CS F212', 'CS F213'},
              onTimetableSelected: (_) {},
            ),
          ),
        ));
        await tester.pumpAndSettle();
        await pick(tester, 'CS F211', 0);
        await pick(tester, 'CS F212', 0);
        if (name == 'phone') {
          await tester.ensureVisible(find.text('Optional'));
          await tester.tap(find.text('Optional'));
          await tester.pumpAndSettle();
        }
        await pick(tester, 'HSS F222', name == 'phone' ? 0 : 1);
        if (name == 'phone') expect(find.text('Optional (1)'), findsOneWidget);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 2000));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'generator_${name}_${b.name}');
        await tester.ensureVisible(find.text('Exam slots'));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'generator_wants_${name}_${b.name}');
      });
    }
  }
}
