import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/screens/timetable_comparison_screen.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/demo_data.dart';
import 'package:timetable_maker/widgets/week_print.dart';

import '../helpers/preview_harness.dart';

/// [DemoData]'s week with one course dropped and one lecture moved.
Timetable _changed() {
  final base = DemoData.timetable;
  final was = base.selectedSections.first;
  final dropped = base.selectedSections.last.courseCode;
  return Timetable(
    id: 'other',
    name: 'Plan B',
    createdAt: base.createdAt,
    updatedAt: base.updatedAt,
    campus: base.campus,
    availableCourses: base.availableCourses,
    clashWarnings: const [],
    selectedSections: [
      SelectedSection(
        courseCode: was.courseCode,
        sectionId: 'L2',
        section: Section(
          sectionId: 'L2',
          type: was.section.type,
          instructor: 'Dr. S Iyer',
          room: 'F105',
          schedule: [
            ScheduleEntry(days: const [DayOfWeek.T, DayOfWeek.Th], hours: const [6]),
          ],
        ),
      ),
      ...base.selectedSections.skip(1).where((s) => s.courseCode != dropped),
    ],
  );
}

void main() {
  setUpAll(loadPreviewFont);

  test('only sections that are not the same count as differences', () {
    final a = DemoData.timetable;
    expect(compareSections(a, a).every((d) => d.isSame), isTrue);
    final rows = compareSections(a, _changed());
    expect(rows.first.isSame, isFalse);
    expect(rows.where((d) => d.second == null), isNotEmpty);
    expect(rows.where((d) => d.isSame), isNotEmpty);
  });

  for (final (name, size) in [
    ('desktop', const Size(2400, 1700)),
    ('phone', const Size(780, 1688)),
  ]) {
    testWidgets('shows what differs on $name', (tester) async {
      usePreviewSurface(tester, size);
      await tester.pumpWidget(
        RepaintBoundary(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeService().getLightThemeData(AppTheme.tabulr),
            home: TimetableComparisonScreen(
              presetTimetables: [DemoData.timetable, _changed()],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('differ'), findsWidgets);
      expect(find.text('Not in this one'), findsWidgets);
      final prints = tester.widgetList<WeekPrint>(find.byType(WeekPrint)).toList();
      expect(prints, hasLength(2));
      expect(prints.first.comparisonPalette, isNotNull);
      expect(prints.first.comparisonPalette, same(prints.last.comparisonPalette));
      expect(prints.first.compareWith, prints.last.sections);
      expect(prints.last.compareWith, prints.first.sections);
      await capturePreview(tester, 'compare_$name');
      if (name == 'desktop') {
        await tester.tap(find.text('Both weeks'));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'compare_weeks_$name');
      }
      expect(tester.takeException(), isNull);
    });
  }
}
