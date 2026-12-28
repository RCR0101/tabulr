import 'package:timetable_maker/widgets/common/accent_panel.dart';
import 'package:timetable_maker/widgets/common/app_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/prerequisite.dart';
import 'package:timetable_maker/screens/semester_scenario_screen.dart';
import 'package:timetable_maker/services/core/semester_plan.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';

void main() {
  testWidgets('phone preview only returns edits on explicit apply', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(340, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final original = [
      ['A', 'B', 'C'],
      <String>[],
    ];
    ScenarioResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    result = await Navigator.push(
                      context,
                      MaterialPageRoute<ScenarioResult>(
                        builder:
                            (_) => SemesterScenarioScreen(
                              original: original,
                              plan: const SemesterPlan(
                                'semesters',
                                'Main',
                                4052,
                              ),
                              label: (i) => 'Semester ${i + 1}',
                              courses: {
                                for (final code in ['A', 'B', 'C'])
                                  code: CourseMasterEntry(
                                    courseCode: code,
                                    title: 'Course $code',
                                    credits: 3,
                                    type: 'Normal',
                                  ),
                              },
                              actual: AcademicRecord.empty,
                              audit: null,
                              requirements: const [
                                CoursePrerequisites(
                                  courseCode: 'C',
                                  groups: [],
                                  hasPrerequisites: false,
                                ),
                              ],
                              forecast: null,
                              minors: Future.value([]),
                              balance: true,
                            ),
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final summary = tester.getRect(find.byType(AccentPanel).first);
    final save = find.widgetWithText(AppButton, 'Save as new');
    final apply = find.widgetWithText(AppButton, 'Apply to plan');
    expect(tester.getTopLeft(save).dx, summary.left);
    expect(tester.getTopRight(apply).dx, summary.right);
    await tester.scrollUntilVisible(
      find.text('Proposed changes'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Proposed changes'), findsOneWidget);
    expect(original.last, isEmpty);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('Proposed changes'), findsNothing);
    await tester.ensureVisible(find.text('Balance workload'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Balance workload'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply to plan'));
    await tester.pumpAndSettle();
    expect(result!.terms.last.length, 1);
    expect(original.last, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
