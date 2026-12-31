import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/cdc_slot.dart';
import 'package:timetable_maker/services/core/degree_auditor.dart';
import 'package:timetable_maker/widgets/degree_wall.dart';

void main() {
  CoreRequirement course(String semester, String code, CoreStatus status) =>
      CoreRequirement(
        semester: semester,
        slot: CdcSlot(code.split('|')),
        status: status,
        clearedBy: status == CoreStatus.cleared ? code : null,
      );

  testWidgets('a narrow wall shows two readable terms at a time', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 280,
              child: DegreeWall(
                audit: DegreeAudit(
                  requirements: [
                    for (var i = 0; i < 8; i++)
                      course(
                        '${i ~/ 2 + 1}-${i % 2 + 1}',
                        'CS F21$i',
                        CoreStatus.pending,
                      ),
                  ],
                ),
                needs: const {},
                current: const {},
                onOpenCourse: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('CS F210'), findsOneWidget);
    expect(find.text('CS F212'), findsNothing);
    await t.tap(find.byTooltip('Next semesters'));
    await t.pumpAndSettle();
    expect(find.text('CS F212'), findsOneWidget);
    expect(find.text('CS F210'), findsNothing);
  });

  testWidgets('a tap says what a course needs and opens up', (tester) async {
    String? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DegreeWall(
              audit: DegreeAudit(
                requirements: [
                  course('1-1', 'CS F111', CoreStatus.cleared),
                  course('2-1', 'CS F211', CoreStatus.pending),
                  course('2-1', 'CS F215|EEE F215', CoreStatus.failed),
                  course('2-2', 'CS F212', CoreStatus.pending),
                ],
              ),
              needs: const {
                'CSF211': [
                  ['CS F111', 'CS F112'],
                ],
                'CSF212': [
                  ['CS F211'],
                ],
              },
              current: const {'CSF211'},
              onOpenCourse: (code) => opened = code,
            ),
          ),
        ),
      ),
    );

    // Every state in use is named, not only coloured.
    for (final word in [
      'Finished',
      'On your timetable',
      'To retake',
      'Still to do',
    ]) {
      expect(find.text(word), findsOneWidget);
    }
    expect(find.text('Course details'), findsNothing);

    await tester.tap(find.bySemanticsLabel('CS F211, On your timetable'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'On your timetable. Needs CS F111 or CS F112. Opens up CS F212',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Course details'));
    expect(opened, 'CS F211');

    // A choice still open shows both courses.
    await tester.tap(find.bySemanticsLabel('CS F215 or EEE F215, To retake'));
    await tester.pumpAndSettle();
    expect(find.text('EEE F215 details'), findsOneWidget);
  });
}
