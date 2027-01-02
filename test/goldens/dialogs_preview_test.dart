import 'package:timetable_maker/models/acad_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable_constraints.dart';
import 'package:timetable_maker/utils/page_info_helper.dart';
import 'package:timetable_maker/utils/guide_content.dart';
import 'package:timetable_maker/services/parsers/performance_sheet_parser.dart';
import 'package:timetable_maker/widgets/acad_tag_editor.dart';
import 'package:timetable_maker/widgets/cgpa/performance_sheet_preview_dialog.dart';
import 'package:timetable_maker/widgets/error_dialog.dart';
import 'package:timetable_maker/widgets/share_timetable_dialog.dart';
import 'package:timetable_maker/widgets/auto_load_cdc_dialog.dart';
import 'package:timetable_maker/widgets/avoid_dialog.dart';
import 'package:timetable_maker/widgets/common/app_dialog.dart';
import 'package:timetable_maker/widgets/common/course_picker.dart';
import 'package:timetable_maker/widgets/export_options_dialog.dart';
import 'package:timetable_maker/widgets/generator/instructor_ranking_dialog.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

Map<String, Map<String, List<String>>> _instructors(String l, String p) => {
  'CS F211': {
    l: ['A Rao', 'B Iyer'],
    p: ['C Menon', 'D Shah', 'E Nair'],
  },
  'MATH F113': {
    l: ['F Gupta'],
  },
};

final _popups = <String, void Function(BuildContext)>{
  'confirm':
      (c) => AppDialog.confirm(
        context: c,
        title: 'Delete this timetable?',
        message: 'This cannot be undone.',
        confirmLabel: 'Delete',
        isDangerous: true,
      ),
  'export': (c) => ExportOptionsDialog.show(c),
  'slots':
      (c) => pickAvoided(
        c,
        title: 'Times to avoid',
        subtitle: 'Keep these hours free of classes',
        icon: Icons.event_busy_outlined,
        hours: {for (final d in DayOfWeek.values) (d, 1), (DayOfWeek.M, 2)},
      ),
  'avoid':
      (c) => pickAvoided(
        c,
        title: 'Instructors to avoid',
        subtitle: 'Weeks with them are ranked lower or left out',
        icon: Icons.person_off_outlined,
        instructors: const ['A Rao'],
        people: teachersOf([
          for (final MapEntry(key: code, value: kinds) in _instructors('L', 'P').entries)
            (code, [
              for (final MapEntry(key: kind, value: names) in kinds.entries)
                for (final (i, name) in names.indexed)
                  makeSection(sectionId: '$kind${i + 1}', instructor: name),
            ]),
        ]),
      ),
  'ranking':
      (c) => AppDialog.open<void>(
        context: c,
        builder:
            (_) => InstructorRankingDialog(
              courseSectionInstructors: _instructors('L', 'P'),
              currentRankings: {
                'CS F211': InstructorRankings(
                  lectureInstructors: const ['B Iyer'],
                ),
              },
            ),
      ),
  'picker':
      (c) => pickCourse(
        c,
        title: 'Add a course',
        subtitle: 'To 2-1',
        allowUnlisted: true,
        search:
            (_) => const [
              (code: 'CS F211', title: 'Data Structures and Algorithms'),
              (code: 'CS F212', title: 'Database Systems'),
            ],
      ),
  'cdc':
      (c) => AppDialog.open<void>(
        context: c,
        builder: (_) => const AutoLoadCDCDialog(),
      ),
  'error': (c) => ErrorDialog.show(c, 'Could not save.', translate: false),
  'import': 
      (c) => AppDialog.open<void>(
        context: c,
        builder: (_) => const ImportTimetableDialog(),
      ),
  'tags':
      (c) => showAcadTagEditor(c, AcadFile.fromJson({
        'name': 'Midsem 2024 solutions.pdf',
        'resource_type': 'pyq',
        'exam': 'midsem',
        'acad_year': 2024,
        'semester': 1,
        'course_codes': ['CS F211'],
        'tags': ['Open book'],
      })),
  'options':
      (c) => AppDialog.adaptive<void>(
        context: c,
        title: 'CS F211',
        icon: Icons.schedule_rounded,
        content: Column(
          children: [
            AppDialogOption(
              icon: Icons.menu_book_outlined,
              title: 'Course details',
              onTap: () {},
            ),
            AppDialogOption(
              icon: Icons.event_busy_outlined,
              title: 'Cancelled this time',
              selected: true,
              onTap: () {},
            ),
            AppDialogOption(
              icon: Icons.delete_outline_rounded,
              color: Theme.of(c).colorScheme.error,
              title: 'Delete this event',
              onTap: () {},
            ),
          ],
        ),
      ),
  'sheet':
      (c) => AppDialog.open<void>(
        context: c,
        builder:
            (_) => PerformanceSheetPreviewDialog(
              parsed: ParsedPerformanceSheet(
                cgpa: 8.12,
                semesters: [
                  ParsedSemester(
                    rawName: '1-1',
                    normalizedName: '1-1',
                    courses: [ParsedCourseEntry(courseCode: 'CS F111', grade: 'A')],
                  ),
                ],
              ),
              allCourses: const [],
            ),
      ),
  'info': (c) => PageInfoHelper.show(c, guideTopics.firstWhere((t) => t.pageInfo != null).pageInfo!),
};

void main() {
  setUpAll(loadPreviewFont);

  for (final (size, width) in [('phone', 410.0), ('desktop', 1000.0)]) {
    for (final (mode, brightness) in previewBrightnesses) {
      for (final MapEntry(key: name, value: open) in _popups.entries) {
        testWidgets('$name $size $mode', (tester) async {
          usePreviewSurface(tester, Size(width * 2, 820 * 2));
          await tester.pumpWidget(
            RepaintBoundary(
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: previewTheme(brightness),
                home: Scaffold(
                  body: Builder(
                    builder:
                        (c) => TextButton(
                          onPressed: () => open(c),
                          child: const Text('open'),
                        ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          if (name == 'picker') {
            await tester.enterText(find.byType(TextField), 'cs f2');
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
          expect(find.byType(AppDialogFrame), findsOneWidget);
          await capturePreview(tester, 'dialog_${name}_${size}_$mode');
        });
      }
    }
  }
}
