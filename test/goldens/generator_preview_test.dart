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

  Future<void> pick(WidgetTester tester, String code, {bool optional = false}) async {
    final kind = find.widgetWithText(ChoiceChip, optional ? 'Optional' : 'Must take');
    await tester.ensureVisible(kind);
    await tester.tap(kind);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), code);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, code).first);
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
        await pick(tester, 'CS F211');
        await pick(tester, 'CS F212');
        await pick(tester, 'HSS F222', optional: true);
        expect(find.text('Optional (1)'), findsOneWidget);
        for (final wish in ['Fewer gaps', 'Fri', 'Sat']) {
          await tester.ensureVisible(find.text(wish));
          await tester.tap(find.text(wish));
          await tester.pumpAndSettle();
        }
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 2000));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'generator_${name}_${b.name}');
        await tester.ensureVisible(find.text('Compre time'));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'generator_wants_${name}_${b.name}');
      });
    }
  }
}
