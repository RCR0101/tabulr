import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/all_course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/widgets/cgpa/course_selection_dialog.dart';
import 'package:timetable_maker/widgets/common/app_button.dart';
import 'package:timetable_maker/widgets/common/app_dropdown.dart';

import '../helpers/test_data.dart';

void main() {
  testWidgets(
    'imports each course once and never invents credits for missing courses',
    (t) async {
      Map<String, List<AllCourse>>? result;
      final week = makeTimetable(
        name: 'Autumn',
        courses: [makeCourse(totalCredits: 1.5)],
        selectedSections: [
          makeSelectedSection(),
          makeSelectedSection(sectionId: 'T1'),
          makeSelectedSection(courseCode: 'OLD F111'),
        ],
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder:
                  (context) => TextButton(
                    onPressed: () async {
                      result = await CourseSelectionDialog.open(
                        context,
                        timetables: [week],
                        semesters: ['1-1'],
                      );
                    },
                    child: const Text('Launch'),
                  ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.text('Launch'));
      await tap(find.byType(AppDropdown<Timetable>));
      await tap(find.textContaining('Autumn').last);
      final action = find.widgetWithText(AppButton, 'Import 1');
      expect(t.widget<AppButton>(action).onTap, isNull);
      await tap(find.byType(AppDropdown<String>));
      await tap(find.text('1-1').last);
      expect(find.textContaining('Skipped.'), findsOneWidget);
      await tap(action);
      final course = result!['1-1']!.single;
      expect(course.courseCode, 'CS F111');
      expect(course.creditValue, 1.5);
    },
  );
}
