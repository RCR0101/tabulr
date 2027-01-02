import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/core/registration.dart';
import 'package:timetable_maker/services/core/timetable_repair_service.dart';
import 'package:timetable_maker/services/data/student_plan_sync.dart';
import 'package:timetable_maker/widgets/registration_practice.dart';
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

/// CS F111 with one other section, and three courses that could replace it.
Registration hot() => Registration(
  makeTimetable(
    courses: [
      makeCourse(sections: [makeSection(), makeSection(sectionId: 'L2', hours: [2])]),
      makeCourse(courseCode: 'MATH F111', sections: [makeSection(hours: [4])]),
      makeCourse(courseCode: 'HSS F330', courseTitle: 'Appreciation of Art', sections: [
        makeSection(hours: [4]),
        makeSection(sectionId: 'L2', hours: [6]),
      ]),
      makeCourse(courseCode: 'HSS F222', courseTitle: 'Linguistics', sections: [makeSection(hours: [4])]),
      makeCourse(courseCode: 'GS F211', courseTitle: 'Politics', sections: [makeSection(hours: [7])]),
    ],
    selectedSections: [
      makeSelectedSection(courseCode: 'CS F111', sectionId: 'L1', section: makeSection()),
      makeSelectedSection(courseCode: 'MATH F111', sectionId: 'L1', section: makeSection(hours: [4])),
    ],
  ),
)
  ..applySetup(['CS F111 L|L2'])
  ..courseBackups = const {
    'CS F111': ['HSS F222', 'HSS F330', 'GS F211', 'BIO F999'],
  };

void main() {
  group('avoiding', () {
    test('an instructor or hour to avoid comes last everywhere, and is kept', () {
      final s = example();
      final item = s.week.selectedSections.first;
      expect(s.chain(item), ['L4', 'L3', 'L2']);
      s.avoidInstructors.add('OTHER TEACHER');
      expect(s.chain(item), ['L4', 'L2', 'L3']);
      s.avoidHours.add('${item.section.schedule.first.days.first.name} 2');
      expect(s.chain(item), ['L4', 'L3', 'L2'], reason: 'both avoided: their own order stays');
      s.mark('CS F111 L1', 'full');
      // L4 meets when maths does, so only the avoided two are left: still offered.
      expect([for (final p in s.options()) p.avoided], everyElement(1));
      s.avoidHours.clear();
      String to(TimetableRepairPlan p) => p.changes.firstWhere((c) => c.requested).toSectionId!;
      expect([for (final p in s.options()) to(p)], ['L2', 'L3']);
      expect([for (final w in s.sectionSwaps(item)) w.section], ['L2', 'L3']);
      expect(s.sectionSwaps(item).last.detail, contains('Avoiding Other Teacher'));
      expect(s.hotSwaps('CS F111 L1').last.section, 'L3');
      expect(s.sectionSwaps(item).last.lines, contains('Other teacher'));
      final copy = Registration(s.week)..applySetup(s.setupRows);
      expect(copy.avoidInstructors, {'OTHER TEACHER'});
      expect(copy.fallbacks, s.fallbacks, reason: 'the saved order is left alone');
      expect(s.practice().chain(item), ['L4', 'L2', 'L3']);
    });
  });

  group('hot swaps', () {
    test('sections come first, then courses, each with a week or a reason', () {
      final s = hot()..mark('CS F111 L1', 'full');
      final swaps = s.hotSwaps('CS F111 L1');
      expect([for (final h in swaps) h.label], ['L2', 'HSS F222', 'HSS F330', 'GS F211', 'BIO F999']);
      expect(swaps[1].why, 'Its only lecture clashes with MATH F111');
      expect(swaps.last.why, 'Not offered this semester');
      final art = swaps[2];
      expect(art.taken.single.sectionId, 'L2');
      expect(art.plan!.newSections.map(Registration.id).toSet(), {'MATH F111 L1', 'HSS F330 L2'});
      expect(s.allowsSwap(art.plan!.newSections), isTrue);
      expect(s.active, contains('CS F111 L1'), reason: 'nothing changes until it is taken');
    });

    test('full sections and courses are passed over', () {
      final s = hot()
        ..mark('CS F111 L1', 'full')
        ..mark('CS F111 L2', 'full')
        ..mark('HSS F330 L2', 'full')
        ..mark('GS F211 L1', 'full');
      expect(
        [for (final h in s.hotSwaps('CS F111 L1')) h.why],
        ['Full', 'Its only lecture clashes with MATH F111', 'Its only lecture clashes with MATH F111',
          'Every lecture is marked full', 'Not offered this semester'],
      );
    });

    test('works while another course is full too, and leaves that one alone', () {
      final s = hot()..mark('CS F111 L1', 'full')..mark('MATH F111 L1', 'full');
      expect(s.options(), isEmpty, reason: 'MATH F111 has no other section');
      final swaps = s.hotSwaps('CS F111 L1');
      for (final swap in [swaps[0], swaps[2]]) {
        expect(swap.plan!.newSections.map(Registration.id), contains('MATH F111 L1'));
        expect(s.allowsSwap(swap.plan!.newSections), isTrue);
      }
    });

    test('never drops or moves what the student already has on ERP', () {
      final s = hot()..mark('MATH F111 L1', 'registered')..mark('CS F111 L1', 'full');
      for (final swap in s.hotSwaps('CS F111 L1')) {
        if (swap.plan case final plan?) {
          expect(plan.newSections.map(Registration.id), contains('MATH F111 L1'));
        }
      }
      s.mark('CS F111 L1', 'registered');
      expect(s.courseSwap('CS F111', 'GS F211').why, 'Unlock CS F111 L1 first');
      expect(s.courseSwap('CS F111', 'MATH F111').why, 'Already on your timetable');
    });

    test('the window beside ERP is told the swap', () {
      final s = hot()..mark('CS F111 L1', 'full');
      final rows = s.companionData(busy: false, undo: null, sync: '', theme: {},
          swaps: {'CS F111 L1': s.hotSwaps('CS F111 L1')[2]})['rows'] as List;
      expect(rows.first['swap'], containsPair('label', 'HSS F330'));
      expect(rows.first['swap'], containsPair('id', 'HSS F330 L2'));
      expect(rows.last, isNot(contains('swap')));
    });

    for (final width in [320.0, 1000.0]) {
      testWidgets('are ranked with sections, and offered in order, at $width px', (t) async {
        t.view.physicalSize = Size(width, 900);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final s = hot()..courseBackups = const {'CS F111': ['HSS F222']};
        Backups? result;
        HotSwap? taken;
        await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => ListView(children: [
          TextButton(
            onPressed: () async => result = await editFallbacks(context, s, s.week.selectedSections.first, shortlist: {'GS F211', 'MATH F111'}),
            child: const Text('Edit'),
          ),
          HotSwapList({'CS F111 L1': (hot()..mark('CS F111 L1', 'full')).hotSwaps('CS F111 L1')}, onSwap: (_, swap) => taken = swap),
        ])))));
        expect(find.text('Swap'), findsNWidgets(3));
        await t.tap(find.bySemanticsLabel('Swap to HSS F330'));
        expect(taken!.code, 'HSS F330');

        await t.tap(find.text('Edit'));
        await t.pumpAndSettle();
        expect(find.text('From your shortlist'), findsOneWidget);
        expect(find.textContaining('MATH F111 ·'), findsNothing, reason: 'it is on the week');
        final list = find.ancestor(of: find.textContaining('Other sections'), matching: find.byType(Scrollable)).first;
        Future<void> show(Finder what, double by) async {
          await t.dragUntilVisible(what, list, Offset(0, by));
          await t.pumpAndSettle();
        }

        await show(find.textContaining('GS F211 ·'), -60);
        await t.tap(find.textContaining('GS F211 ·'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField), 'art');
        await t.pumpAndSettle();
        await show(find.textContaining('HSS F330 ·'), -60);
        await t.tap(find.textContaining('HSS F330 ·'));
        await t.pumpAndSettle();
        await show(find.byTooltip('Move HSS F330 up'), 60);
        await t.tap(find.byTooltip('Move HSS F330 up'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.tap(find.text('Save backups'));
        await t.pumpAndSettle();
        expect(result!.sections, ['L2']);
        expect(result!.courses, ['HSS F222', 'HSS F330', 'GS F211']);
      });
    }
  });

  test('a switch the student asks for ignores marks on its own two sections', () {
    final reg = example()
      ..mark('CS F111 L1', 'registered')
      ..mark('CS F111 L3', 'full');
    expect(reg.targetedRepair('CS F111 L1', 'L3')!.newSections.first.sectionId, 'L3');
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
  test('course groups stay together in the checklist and companion', () {
    final week = makeTimetable(selectedSections: [
      makeSelectedSection(sectionId: 'P2', section: makeSection(sectionId: 'P2', type: SectionType.P)),
      makeSelectedSection(courseCode: 'MATH F111'),
      makeSelectedSection(sectionId: 'T3', section: makeSection(sectionId: 'T3', type: SectionType.T)),
      makeSelectedSection(),
    ]);
    final session = Registration(week);
    final groups = session.courseGroups();
    expect(groups.keys, ['CS F111', 'MATH F111']);
    expect(groups.values.first.map((s) => s.sectionId), ['L1', 'T3', 'P2']);
    const counts = {'CS F111 P2': 0, 'MATH F111 L1': 1, 'CS F111 L1': 4};
    expect(session.courseGroups(priority: counts).keys.first, 'CS F111');
    session.mark('CS F111 P2', 'registered');
    expect(session.courseGroups(priority: counts).keys.first, 'MATH F111');
    final rows = session.companionData(busy: false, undo: null, sync: 'Local', theme: {})['rows'] as List;
    expect(rows.map((r) => r['id']), ['CS F111 L1', 'CS F111 T3', 'CS F111 P2', 'MATH F111 L1']);
    expect(week.selectedSections.first.sectionId, 'P2');
  });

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
      expect(p.comparison['Got instead'], {'CS F111 L3'});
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
    // One section at a time, and the student's own first backup leads.
    expect(find.text('CS F111 L1'), findsOneWidget);
    expect(find.text('MATH F111 L1'), findsNothing);
    await tester.tap(find.text('Full'));
    await tester.pumpAndSettle();
    expect(find.text('Take L4 · your backup'), findsNothing); // clashes with MATH F111
    await tester.tap(find.text('Take L3 · your backup'));
    await tester.pumpAndSettle();
    expect(find.text('CS F111 L3'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    // Nothing can replace this one, so it goes.
    await tester.tap(find.text('Full'));
    await tester.pumpAndSettle();
    expect(find.textContaining('your backup'), findsNothing);
    await tester.tap(find.text('Drop course'));
    await tester.pumpAndSettle();
    expect(find.text("That's all of it"), findsOneWidget);
    expect(find.text('1'), findsNWidgets(3)); // selected, swapped, dropped
    await tester.tap(find.text('Practise again'));
    await tester.pumpAndSettle();
    expect(find.text('CS F111 L1'), findsOneWidget);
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
    Backups? result;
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
      await t.tap(find.textContaining('$label · '));
      await t.pumpAndSettle();
    }
    await t.tap(find.byTooltip('Move L3 up'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save backups'));
    await t.pumpAndSettle();
    expect(result!.sections, ['L3', 'L2']);
    expect(result!.courses, isEmpty);
  });
}
