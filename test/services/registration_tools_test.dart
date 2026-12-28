import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/core/registration.dart';
import 'package:timetable_maker/services/data/student_plan_sync.dart';
import 'package:timetable_maker/widgets/registration_tools.dart';
import '../helpers/test_data.dart';

Registration example() => Registration(
  makeTimetable(
    courses: [
      makeCourse(
        sections: [
          makeSection(),
          makeSection(sectionId: 'L2', hours: [2]),
          makeSection(sectionId: 'L3', hours: [3], instructor: 'Other teacher'),
          makeSection(sectionId: 'L4', hours: [4]),
        ],
      ),
      makeCourse(
        courseCode: 'MATH F111',
        sections: [
          makeSection(hours: [4]),
        ],
      ),
    ],
  ),
)..applySetup(['CS F111 L|L4|L3|L2']);

void main() {
  test('targeted swaps respect full sections without changing marks', () {
    final reg = example()..mark('CS F111 L3', 'full');
    expect(reg.targetedRepair('CS F111 L1', 'L3'), isNull);
    final plan = reg.targetedRepair('CS F111 L1', 'L2');
    expect(plan!.newSections.first.sectionId, 'L2');
    expect(reg.simulate, isEmpty);
    expect(reg.closed, {'CS F111 L3'});
    expect(reg.week.selectedSections.first.sectionId, 'L1');
  });

  test(
    'ranked backups skip conflicts, protect locks and advance after closure',
    () {
      final s =
          example()
            ..mark('MATH F111 L1', 'registered')
            ..mark('CS F111 L1', 'full');
      expect(s.options().first.newSections.first.sectionId, 'L3');
      s.mark('CS F111 L3', 'full');
      expect(s.options().first.newSections.first.sectionId, 'L2');
      s.mark('CS F111 L2', 'full');
      expect(s.options(), isEmpty);
    },
  );
  test(
    'priority keeps stable ties, selected last, without editing the week',
    () {
      final s = example();
      const counts = {'CS F111 L1': 2, 'MATH F111 L1': 0};
      expect(s.priorityOrder(counts).first.courseCode, 'MATH F111');
      s.mark('MATH F111 L1', 'registered');
      expect(s.priorityOrder(counts).first.courseCode, 'CS F111');
      expect(s.week.selectedSections.first.courseCode, 'CS F111');
    },
  );
  test(
    'practice repairs are isolated and review distinguishes replacements from pending',
    () {
      final original = example();
      final p = original.practice()..mark('CS F111 L1', 'full');
      final repaired = p.options().first.newSections;
      p.week.selectedSections
        ..clear()
        ..addAll(repaired);
      p.mark('CS F111 L3', 'registered');
      expect(p.swaps, ['CS F111 · L1 → L3']);
      expect(p.comparison['Selected instead'], {'CS F111 L3'});
      expect(p.comparison['Removed from plan'], {'CS F111 L1'});
      expect(p.comparison['Still pending'], {'MATH F111 L1'});
      expect(original.closed, isEmpty);
      expect(original.locked, isEmpty);
      expect(original.active, original.original);
    },
  );
  test('baseline and independently ranked components merge across devices', () {
    const key = 'registrationSetup.term.week';
    expect(StudentPlanSync.supports(key), isTrue);
    final rows = mergePlanRows(
      key,
      [],
      ['CS F111 L|L3|L2'],
      ['baseline|CS F111 L1', 'CS F111 T|T2'],
    );
    final s = example()..applySetup(rows);
    expect(s.original, {'CS F111 L1'});
    expect(s.chain(s.week.selectedSections.first), ['L3', 'L2']);
    expect(s.fallbacks['CS F111 T'], ['T2']);
  });
  testWidgets('practice closure and repair leave live marks untouched', (
    tester,
  ) async {
    final s = example();
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: RegistrationPractice(source: s))),
    );
    await tester.tap(find.byTooltip('Practise closing CS F111 L1'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('L1 -> L3'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 repair'), findsOneWidget);
    await tester.tap(find.byTooltip('Practise selecting CS F111 L3'));
    await tester.pumpAndSettle();
    expect(s.registered, isEmpty);
    expect(s.closed, isEmpty);
    expect(s.week.selectedSections.first.sectionId, 'L1');
  });

  testWidgets('backup editor returns only the chosen order on a phone', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s = example();
    List<String>? result;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    result = await editFallbacks(
                      context,
                      s,
                      s.week.selectedSections.first,
                    );
                  },
                  child: const Text('Edit'),
                ),
              ),
        ),
      ),
    );
    await t.tap(find.text('Edit'));
    await t.pumpAndSettle();
    await t.tap(find.text('Clear order'));
    await t.pumpAndSettle();
    for (final label in ['L2', 'L3']) {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }
    await t.tap(find.byTooltip('Move L3 up'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save backups'));
    await t.pumpAndSettle();
    expect(result, ['L3', 'L2']);
  });
}
