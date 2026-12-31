import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable_selection_link.dart';
import 'package:timetable_maker/screens/trim_timetable_screen.dart';
import 'package:timetable_maker/widgets/common/app_dropdown.dart';
import '../helpers/test_data.dart';

void main() {
  for (final (count, width, height, scale) in [
    (7, 320.0, 640.0, 1.35),
    (7, 360.0, 740.0, 1.0),
    (10, 320.0, 640.0, 1.4),
  ]) {
    testWidgets('Trim $count courses at $width with $scale text', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, height);
      addTearDown(tester.view.reset);
      final courses = [
        for (var i = 0; i < count; i++)
          makeCourse(
            courseCode: 'CS F${200 + i}',
            practicalCredits: 0,
            sections: [
              makeSection(
                sectionId: 'L1',
                days: [DayOfWeek.M],
                hours: [1 + i % 4],
              ),
            ],
          ),
      ];
      final week = makeTimetable(courses: courses);
      final link = TimetableSelectionLink(
        availableCourses: courses,
        selectedSections: week.selectedSections,
        revision: ValueNotifier(0),
        onSectionToggle: (_, _, _) {},
        timetableName: 'Test',
      );
      await tester.pumpWidget(
        MaterialApp(
          builder:
              (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
          home: TrimTimetableScreen(link: link),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(AppDropdown<int>), findsOneWidget);
      expect(find.text('Keep these').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Pinned courses · 0'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile).first);
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.text('Pinned courses · 1'), findsOneWidget);
      await tester.tap(find.text('Tune'));
      await tester.pumpAndSettle();
      expect(find.text('Apply and re-rank'), findsOneWidget);
    });
  }
}
