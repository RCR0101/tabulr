import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable_constraints.dart';
import 'package:timetable_maker/services/core/timetable_generator.dart';
import 'package:timetable_maker/services/core/timetable_ranker.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/utils/app_routes.dart';
import 'package:timetable_maker/utils/app_scroll_behavior.dart';
import 'package:timetable_maker/utils/course_filters.dart';
import 'package:timetable_maker/utils/course_utils.dart';
import 'package:timetable_maker/utils/name_utils.dart';
import 'package:timetable_maker/widgets/timetable/timetable_ghosts.dart';
import 'package:timetable_maker/widgets/tutorial_service.dart';
import 'package:timetable_maker/widgets/week_hours_picker.dart';

import '../helpers/test_data.dart';

/// What test students ran into on 1 January 2027.
void main() {
  test('an instructor to avoid is avoided where someone else teaches then', () async {
    final course = makeCourse(sections: [
      makeSection(instructor: 'ASHA RAO, Ben Lee'),
      makeSection(sectionId: 'L2', instructor: 'Chitra Nair'),
      makeSection(sectionId: 'L3', instructor: 'asha rao'),
    ]);
    final wishes = TimetableConstraints(
      mandatoryCourses: [course.courseCode],
      avoidedInstructors: const ['Asha Rao'],
    );
    final options = await TimetableGenerator.generateTimetables([course], wishes);
    final ranked = TimetableRanker.rank(options, wishes, [course]).ranked;
    expect(ranked.first.timetable.sections.single.sectionId, 'L2');
    expect(ranked.first.timetable.cons, isEmpty);
    expect(ranked.last.timetable.cons, contains('Taught by Asha Rao'));
  });

  test('an optional course left out is named', () async {
    final core = makeCourse(sections: [makeSection()]);
    final extra = makeCourse(courseCode: 'EE F111', sections: [makeSection()]);
    final options = await TimetableGenerator.generateTimetables([core, extra],
        TimetableConstraints(mandatoryCourses: [core.courseCode], optionalCourses: const ['EE F111']));
    expect(options.single.cons, contains('Without EE F111'));
  });

  test('a new name or course list does not change which timetable pages open on', () {
    final edited = DateTime(2027, 1, 1, 9);
    expect(notAnEdit(edited).isAfter(edited), isTrue, reason: 'or the saved copy loses');
    expect(notAnEdit(edited).isBefore(edited.add(const Duration(seconds: 1))), isTrue);
  });

  test('a section its course no longer has is marked', () {
    final now = makeCourse(sections: [makeSection(sectionId: 'L2')]);
    final picked = [makeSelectedSection(courseCode: now.courseCode, section: makeSection())];
    expect(TimetableService().getIncompleteSelectionWarnings(picked, [now]),
        ['${now.courseCode} L1 is no longer offered']);
    expect(TimetableService.goneSections(picked, const []), isEmpty,
        reason: 'the course list may not have loaded');
  });

  testWidgets('hours are painted down a list that a mouse can drag', (tester) async {
    var closed = <(DayOfWeek, int)>{};
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(MaterialApp(
      scrollBehavior: const AppScrollBehavior(),
      home: Scaffold(body: ListView(controller: scroll, children: [
        StatefulBuilder(builder: (_, set) => WeekHoursPicker(
          closed: closed, onChanged: (next) => set(() => closed = next))),
        const SizedBox(height: 2000),
      ])),
    ));
    final box = tester.getRect(find.byType(RawGestureDetector).last);
    final at = Offset(box.left + 10, box.bottom - 8);
    final mouse = await tester.startGesture(at, kind: PointerDeviceKind.mouse);
    for (var i = 1; i <= 8; i++) {
      await mouse.moveTo(at - Offset(0, 10.0 * i));
      await tester.pump();
    }
    await mouse.up();
    await tester.pumpAndSettle();
    expect(closed.length, greaterThan(3));
    expect(closed.map((c) => c.$1).toSet(), {DayOfWeek.M});
    expect(scroll.offset, 0);
  });

  testWidgets('sections too many for an hour are counted, not squeezed', (tester) async {
    var more = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
      child: SizedBox(width: 80, height: 60, child: GhostTiles(
        onMore: () => more++,
        children: [for (var i = 1; i <= 20; i++) Text('L$i')],
      )),
    ))));
    expect(find.byWidgetPredicate((w) => w is Text && w.data!.startsWith('L')), findsNWidgets(5));
    await tester.tap(find.text('+15'));
    expect(more, 1);
  });

  testWidgets('a question opened meanwhile is not under the tour', (tester) async {
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
      navigatorObservers: [AppRoutes.history],
      home: Scaffold(body: Builder(builder: (context) {
        page = context;
        return SizedBox(key: TutorialKeys.newTimetableBtn, width: 90, height: 40);
      })),
    ));
    TutorialService().showTimetableListTutorial(page, force: true);
    await tester.pumpAndSettle();
    expect(find.text('Create a timetable').hitTestable(), findsOneWidget);

    showDialog<void>(context: page, builder: (context) => Center(
      child: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Move it'))));
    await tester.pumpAndSettle();
    expect(find.text('Create a timetable'), findsNothing);
    await tester.tap(find.text('Move it'));
    await tester.pumpAndSettle();
    expect(find.text('Create a timetable').hitTestable(), findsOneWidget);
  });

  test('an hour turned off hides only courses that need it', () {
    final saturday = CourseFilters(closedHours: {(DayOfWeek.S, 12)});
    final project = makeCourse(sections: [makeSection(days: const [], hours: const [])]);
    expect(saturday.isClearOfClosed(project), isTrue);
    expect(saturday.isClearOfClosed(makeCourse(sections: [makeSection(days: const [DayOfWeek.S], hours: const [12])])), isFalse);
  });

  test('a name is written one way, and capitals still say who runs the course', () {
    final section = makeSection(instructor: 'RAGHUNATH REDDY MADIREDDY, Molli Tulasi Mohan, Raghunath Reddy Madireddy');
    expect(section.instructor, 'Raghunath Reddy Madireddy, Molli Tulasi Mohan');
    expect(Section.fromJson(section.toJson()).instructor, section.instructor);
    final course = makeCourse(sections: [makeSection(instructor: 'Molli Tulasi Mohan'), section]);
    expect(CourseUtils.getInstructorInCharge(course), 'Raghunath Reddy Madireddy');
    expect(titleCaseName('ABHIJITH VJ'), 'Abhijith VJ');
    expect(titleCaseName("DR. R D'SOUZA (RS)"), "Dr. R D'Souza (RS)");
    expect(titleCaseName('Rahul McDonald'), 'Rahul McDonald');
    expect(titleCaseName('Dr. Cj Kiran'), 'Dr. CJ Kiran');
  });
}
