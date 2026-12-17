import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/course_history.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/screens/course_catalog_screen.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';

void main() {
  tearDown(() {
    CourseCatalogScreen.poolsForTest = null;
    CourseCatalogScreen.historyForTest = null;
    CourseCatalogScreen.recordForTest = null;
    CoursesMasterService().clear();
  });

  testWidgets(
    'shows full master catalog with last-offered history and filters by pool & offering',
    (tester) async {
      CoursesMasterService().seedForTest([
        CourseMasterEntry(
          courseCode: 'CS F211',
          title: 'Data Structures & Algorithms',
          credits: 4,
          type: 'Normal',
        ),
        CourseMasterEntry(
          courseCode: 'CS F320',
          title: 'Foundations of Data Science',
          credits: 3,
          type: 'Normal',
        ),
        CourseMasterEntry(
          courseCode: 'BITS F499',
          title: 'Rare Special Topics',
          credits: 3,
          type: 'Normal',
        ),
      ]);

      CourseCatalogScreen.historyForTest = CourseHistory.fromBundle([
        {
          'term': '2025-26-2',
          'courses': {
            'CS F320': {
              'ic': ['ALICE'],
              'instructors': ['ALICE'],
              'sections': 1,
            },
          },
        },
        {
          'term': '2026-27-1',
          'courses': {
            'CS F211': {
              'ic': ['BOB'],
              'instructors': ['BOB'],
              'sections': 2,
            },
          },
        },
      ]);

      CourseCatalogScreen.poolsForTest = (_) async => const ElectivePools(
        cdcs: {'CS F211'},
        dels: {'CS F320'},
        huels: {},
      );
      CourseCatalogScreen.recordForTest = AcademicRecord.empty;

      await tester.pumpWidget(
        const MaterialApp(
          home: CourseCatalogScreen(initialBranch: 'A7'),
        ),
      );
      await tester.pumpAndSettle();

      // All three catalogue courses are visible regardless of the live timetable.
      expect(find.text('CS F211'), findsOneWidget);
      expect(find.text('CS F320'), findsOneWidget);
      expect(find.text('BITS F499'), findsOneWidget);
      expect(find.text('3 courses · ignores active timetable'), findsOneWidget);

      // History badges show current vs past vs never recorded.
      expect(find.textContaining('Offered this sem'), findsOneWidget);
      expect(find.textContaining('Last offered: Last semester'), findsOneWidget);
      expect(find.text('Never recorded (2 tracked sems)'), findsOneWidget);

      // Filter by DEL pool hides CDC and OPEL entries.
      await tester.tap(find.widgetWithText(ChoiceChip, 'DEL'));
      await tester.pumpAndSettle();
      expect(find.text('CS F320'), findsOneWidget);
      expect(find.text('CS F211'), findsNothing);
      expect(find.text('BITS F499'), findsNothing);

      // Tapping a course opens its offering history detail sheet/dialog.
      await tester.tap(find.text('CS F320'));
      await tester.pumpAndSettle();
      expect(find.text('Offering History'), findsOneWidget);
      expect(find.text('Sem 2 · 2025-26'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Reset to All pool and filter by "Never recorded".
      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Never recorded'));
      await tester.pumpAndSettle();
      expect(find.text('BITS F499'), findsOneWidget);
      expect(find.text('CS F211'), findsNothing);
      expect(find.text('CS F320'), findsNothing);
    },
  );
}
