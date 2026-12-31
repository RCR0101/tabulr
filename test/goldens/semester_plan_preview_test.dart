import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/services/core/degree_auditor.dart';
import 'package:timetable_maker/widgets/semester_outlook.dart';
import 'package:flutter/material.dart';
import 'package:timetable_maker/models/prerequisite.dart';
import 'package:timetable_maker/services/core/semester_forecast.dart';
import 'package:timetable_maker/services/core/semester_plan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/cdc_slot.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/area_accent.dart';
import 'package:timetable_maker/utils/course_code.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/semester_plan_board.dart';

import '../helpers/preview_harness.dart';

final _courses = {
  for (final (code, title, units) in [
    ('CS F211', 'Data Structures and Algorithms', 4.0),
    ('CS F213', 'Object Oriented Programming', 4.0),
    ('MATH F211', 'Mathematics III', 3.0),
    ('CS F214', 'Logic in Computer Science', 3.0),
    ('CS F372', 'Operating Systems', 4.0),
    ('CS F301', 'Principles of Programming Languages', 3.0),
    ('BITS F464', 'Machine Learning', 3.0),
    ('TEST F001', 'Hours only', 0.0),
    ('TEST F002', 'Large course', 22.0),
  ])
    normalizeCourseCode(code): CourseMasterEntry(
      courseCode: code,
      title: title,
      credits: units,
      creditHours: units == 0 ? 12 : 0,
      type: 'Normal',
    ),
};

void main() {
  setUpAll(loadPreviewFont);
  final events = <String>[];
  setUp(events.clear);
  Future<void> show(
    WidgetTester tester,
    List<List<String>> terms, {
    double width = 390,
    bool dark = false,
    bool connected = false,
    bool passed = false,
  }) async {
    final audit = DegreeAudit(
      requirements: List.generate(
        32,
        (i) => CoreRequirement(
          semester: '1-1',
          slot: CdcSlot(['CS F$i']),
          status: CoreStatus.cleared,
        ),
      ),
    );
    usePreviewSurface(tester, Size(width * 2, 2100));
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme:
              dark
                  ? ThemeService().getDarkThemeData(AppTheme.draculaDark)
                  : ThemeService().getLightThemeData(AppTheme.githubDark),
          home: AreaAccent(
            workspace: AppWorkspace.degree,
            child: Scaffold(
              appBar: AppBar(title: const Text('Semester planner')),
              body: SemesterPlanBoard(
                terms: terms,
                label:
                    connected
                        ? (i) => const SemesterPlan(
                          'semesters',
                          'Main',
                          4052,
                        ).label(i, 2024)
                        : null,
                links:
                    connected
                        ? PlanLinks([
                          CoursePrerequisites(
                            courseCode: 'CS F372',
                            hasPrerequisites: true,
                            groups: [
                              PrerequisiteGroup([
                                Prerequisite(
                                  courseCode: 'CS F211',
                                  type: 'pre',
                                ),
                              ]),
                            ],
                          ),
                        ], terms.expand((t) => t))
                        : null,
                estimates:
                    connected
                        ? const {'CSF211': 'Likely · ran in 3 of 4 Sem 1 terms'}
                        : const {},
                planName: 'Main plan',
                onChoosePlan: () => events.add('switch plan'),
                outlook:
                    passed
                        ? SemesterOutlook(
                          data: (
                            primaryBranch: 'A7',
                            secondaryBranch: null,
                            batch: 2024,
                            record: AcademicRecord.empty,
                            cores: const {},
                            dels: const {},
                            huels: const {},
                            audit: audit,
                            electiveReq: null,
                          ),
                          projected: audit,
                          checks: 0,
                          unknown: false,
                        )
                        : null,
                onPlanCore: (slot) => events.add(slot.options.first),
                courses: _courses,
                offered: const {'CSF211': 'Sem 1, 2026–27'},
                warnings: const {
                  'CS F372': ['Check before · CS F342'],
                },
                outstanding:
                    passed
                        ? const []
                        : const [
                          CdcSlot(['CS F211']),
                          CdcSlot(['CS F342']),
                          CdcSlot(['CS F301']),
                        ],
                syncStatus: const Text('Hyderabad · Synced'),
                tools: [
                  (label: 'What if?', icon: Icons.science_outlined, run: () {}),
                  (
                    label: 'Degree Audit',
                    icon: Icons.fact_check_outlined,
                    run: () {},
                  ),
                  (
                    label: 'Minors',
                    icon: Icons.workspace_premium_outlined,
                    run: () {},
                  ),
                ],
                onAddCourse: (i) => events.add('add $i'),
                onMove: (from, code, to) => events.add('$code $from $to'),
                onBuild: (i) => events.add('build $i'),
                onOpenCourse: (code) => events.add(code),
                onAddSemester: () => events.add('add term'),
                onRemoveSemester: () => events.add('remove term'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  for (final (width, name) in [(390.0, 'phone'), (1024.0, 'desktop')]) {
    testWidgets('semester plan $name', (tester) async {
      await show(
        tester,
        [
          ['CS F211', 'CS F213', 'MATH F211', 'CS F214'],
          ['CS F372', 'CS F301', 'BITS F464'],
          [],
          [],
        ],
        width: width,
        dark: width > 720,
      );
      expect(find.text('7 courses planned'), findsOneWidget);
      expect(find.text('2 of 3 remaining cores planned'), findsOneWidget);
      expect(find.text('14 / 25 units'), findsOneWidget);
      expect(find.text('Check before · CS F342'), findsOneWidget);
      await capturePreview(tester, 'semester_plan_$name');
      await tester.tap(find.text('CS F211'));
      await tester.tap(find.byTooltip('Move or remove CS F211'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to semester 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Build this semester').first);
      expect(events, ['CS F211', 'CS F211 0 1', 'build 0']);
      await tester.tap(find.text('2 of 3 remaining cores planned'));
      await tester.pumpAndSettle();
      expect(find.text('CS F342'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Unplanned')), findsOneWidget);
    });
  }

  testWidgets(
    'connected planner shows dates and lets touch users trace dependencies',
    (tester) async {
      await show(
        tester,
        [
          ['CS F211'],
          ['CS F372'],
        ],
        width: 320,
        connected: true,
      );
      expect(find.text('Y3 · Sem 1 · 2026–27'), findsOneWidget);
      expect(find.textContaining('Likely'), findsOneWidget);
      await tester.tap(find.byTooltip('Move or remove CS F211'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Highlight dependencies'));
      await tester.pumpAndSettle();
      expect(find.text('Downstream course'), findsOneWidget);
      await tester.tap(find.text('1 of 3 remaining cores planned'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Plan CS F342'));
      expect(events, ['CS F342']);
    },
  );

  testWidgets('drag a course between semester cards', (tester) async {
    await show(tester, [
      ['CS F211'],
      [],
    ], width: 1024);
    final handle = find.byIcon(Icons.drag_indicator);
    final delta =
        tester.getCenter(find.text('Semester 2')) - tester.getCenter(handle);
    await tester.drag(handle, delta);
    await tester.pumpAndSettle();
    expect(events, ['CS F211 0 1']);
  });

  testWidgets('completed cores appear once and timeline actions align', (
    tester,
  ) async {
    await show(
      tester,
      [[], [], [], []],
      connected: true,
      width: 998,
      passed: true,
      dark: true,
    );
    expect(find.text('32/32 cores passed'), findsOneWidget);
    expect(find.text('All core requirements passed'), findsNothing);
    final actions = find.text('Add course');
    expect(actions, findsNWidgets(4));
    expect(
      tester.getCenter(actions.first).dx,
      tester.getCenter(actions.last).dx,
    );
    expect(
      tester.getTopLeft(find.text('Main plan')).dx,
      tester.getTopLeft(find.text('Semesters')).dx,
    );
    await capturePreview(tester, 'semester_plan_complete');
    await tester.tap(find.text('Graduation outlook'));
    await tester.pumpAndSettle();
    expect(find.textContaining('0 planned'), findsNothing);
    expect(find.text('Elective targets unavailable'), findsOneWidget);
  });

  testWidgets('empty plan on a small phone', (tester) async {
    await show(tester, [[], [], [], []], width: 320);
    await capturePreview(tester, 'semester_plan_empty');
    await tester.tap(find.byTooltip('Add course to semester 2'));
    await tester.ensureVisible(find.text('Add semester'));
    await tester.tap(find.text('Add semester'));
    await tester.tap(find.byTooltip('Remove empty semester'));
    expect(events, ['add 1', 'add term', 'remove term']);
  });

  testWidgets(
    'mixed loads, missing credits and over-cap amounts remain visible',
    (tester) async {
      await show(tester, [
        ['CS F211', 'TEST F001', 'TEST F002', 'OLD F111'],
      ], width: 320);
      for (final text in [
        '26 / 25 units · Over cap',
        '12 / 70 credit hours',
        'Mixed credit systems',
        '1 without credits',
        'Outside the current catalogue',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      expect(find.byTooltip('Remove empty semester'), findsNothing);
    },
  );
}
