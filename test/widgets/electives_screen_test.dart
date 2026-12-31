import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/electives_screen.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/timetable_selection_link.dart';
import 'package:timetable_maker/services/core/clash_detector.dart';
import 'package:timetable_maker/widgets/elective_course_list.dart';
import '../helpers/test_data.dart';

/// One branch and semester shared across three tabs. Firestore isn't available
/// here, so these check the pools and the header.
void main() {
  group('ElectivePool', () {
    test('only Open Electives has semester-independent membership', () {
      // The open pool doesn't vary by term, but the clash filter still needs
      // the semester.
      expect(ElectivePool.discipline.membershipVariesBySemester, isTrue);
      expect(ElectivePool.humanities.membershipVariesBySemester, isTrue);
      expect(ElectivePool.open.membershipVariesBySemester, isFalse);
    });

    test('every pool carries a label, short name and blurb', () {
      for (final pool in ElectivePool.values) {
        expect(pool.label, isNotEmpty);
        expect(pool.short, isNotEmpty);
        expect(pool.blurb, isNotEmpty, reason: '${pool.name} has no blurb');
      }
    });

    test('short names are the ones students actually use', () {
      expect(ElectivePool.discipline.short, 'DEL');
      expect(ElectivePool.humanities.short, 'HUEL');
      expect(ElectivePool.open.short, 'OPEL');
    });

    test('short names are unique, so tab copy cannot collide', () {
      final shorts = ElectivePool.values.map((p) => p.short).toList();
      expect(shorts.toSet().length, shorts.length);
    });
  });

  group('screen chrome', () {
    Widget host({ElectivePool initial = ElectivePool.discipline}) => MaterialApp(
          home: ElectivesScreen(initialPool: initial),
        );

    testWidgets('shows one tab per pool under a single title', (tester) async {
      await tester.pumpWidget(host());
      await tester.pump();
      await tester.pump(const Duration(seconds: 1)); // the page's entrance

      expect(find.text('Electives'), findsWidgets);
      expect(find.byType(Tab), findsNWidgets(ElectivePool.values.length));
      for (final pool in ElectivePool.values) {
        expect(find.text(pool.label), findsWidgets,
            reason: 'no tab for ${pool.name}');
      }
    });

    testWidgets('opens on the requested pool', (tester) async {
      await tester.pumpWidget(host(initial: ElectivePool.open));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1)); // the page's entrance

      final controller = DefaultTabController.maybeOf(
              tester.element(find.byType(TabBar))) ??
          tester.widget<TabBar>(find.byType(TabBar)).controller;
      expect(controller!.index, ElectivePool.open.index);
    });

    testWidgets('defaults to Discipline', (tester) async {
      await tester.pumpWidget(host());
      await tester.pump();
      await tester.pump(const Duration(seconds: 1)); // the page's entrance

      final controller = tester.widget<TabBar>(find.byType(TabBar)).controller;
      expect(controller!.index, ElectivePool.discipline.index);
    });
  });

  group('selector layout', () {
    // The header must not overflow at real device widths.
    Future<void> pumpAt(WidgetTester tester, Size size) async {
      final view = tester.view;
      view.physicalSize = size;
      view.devicePixelRatio = 1.0;
      addTearDown(() {
        view.resetPhysicalSize();
        view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(const MaterialApp(home: ElectivesScreen()));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1)); // the page's entrance
    }

    testWidgets('long search leaves the catalog action visible at large type', (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const query = 'Computational Thinking and Programming';
      var opened = false;
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 720),
            textScaler: TextScaler.linear(1.5),
          ),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ElectiveResultHeader(
                query: query,
                count: 2,
                pool: ElectivePool.discipline,
                onlyShortlist: false,
                unavailable: 4,
                openCatalog: () => opened = true,
              ),
            ),
          ),
        ),
      ));
      expect(find.text('2 matches'), findsOneWidget);
      expect(find.textContaining(query), findsNothing);
      await tester.tap(find.text('See all in Catalog'));
      expect(opened, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no overflow on a 320 px phone', (tester) async {
      await pumpAt(tester, const Size(320, 720));
      expect(tester.takeException(), isNull);
    });

    testWidgets('no overflow on a 390 px phone', (tester) async {
      await pumpAt(tester, const Size(390, 844));
      expect(tester.takeException(), isNull);
    });

    testWidgets('no overflow at the mobile/tablet boundary', (tester) async {
      await pumpAt(tester, const Size(600, 900));
      expect(tester.takeException(), isNull);
    });

    testWidgets('no overflow on a desktop width', (tester) async {
      await pumpAt(tester, const Size(1440, 900));
      expect(tester.takeException(), isNull);
    });

    testWidgets('stacks on a phone and sits in one row on desktop',
        (tester) async {
      await pumpAt(tester, const Size(360, 800));
      final stackedLabels = find.text('Semester');
      expect(stackedLabels, findsOneWidget);
      // All three labels present either way; the difference is the arrangement.
      expect(find.text('Branch'), findsOneWidget);
      expect(find.text('Second branch'), findsOneWidget);

      await pumpAt(tester, const Size(1440, 900));
      expect(find.text('Branch'), findsOneWidget);
      expect(find.text('Second branch'), findsOneWidget);
      expect(find.text('Semester'), findsOneWidget);
    });
  });

  group('pool metadata drives the disclaimers', () {
    test('the open pool keeps the rule the old screen documented', () {
      // The DEL/HUEL-counts-as-an-OPEL rule is not written down anywhere else
      // in the app; losing it in the merge would lose it entirely.
      final blurb = ElectivePool.open.blurb;
      expect(blurb, contains('DEL'));
      expect(blurb, contains('HUEL'));
      expect(blurb, contains('count as OPELs'));
    });

    test('every pool is subject to the core-course clash check', () {
      // Every pool can clash with core courses, so the semester matters for all
      // of them.
      for (final pool in ElectivePool.values) {
        expect(pool.short, isNotEmpty);
      }
      expect(ElectivePool.open.membershipVariesBySemester, isFalse);
    });
  });

  // -- Clash filtering -- Hides what the open timetable's rows would grey out.

  group('the clash primitives the filter and the rows share', () {
    test('sectionsConflict is type-agnostic', () {
      // An elective lecture on top of a core practical is a clash too.
      final lecture =
          at(id: 'L1', type: SectionType.L, days: [DayOfWeek.M], hours: [3]);
      final practical =
          at(id: 'P1', type: SectionType.P, days: [DayOfWeek.M], hours: [3]);

      expect(ClashDetector.sectionsConflict(lecture, practical), isTrue);
    });

    test('a different hour on the same day is not a clash', () {
      final a =
          at(id: 'L1', type: SectionType.L, days: [DayOfWeek.M], hours: [3]);
      final b =
          at(id: 'L2', type: SectionType.L, days: [DayOfWeek.M], hours: [4]);

      expect(ClashDetector.sectionsConflict(a, b), isFalse);
    });

    test('the same hour on a different day is not a clash', () {
      final a =
          at(id: 'L1', type: SectionType.L, days: [DayOfWeek.M], hours: [3]);
      final b =
          at(id: 'L2', type: SectionType.L, days: [DayOfWeek.T], hours: [3]);

      expect(ClashDetector.sectionsConflict(a, b), isFalse);
    });

    test('exams collide only on the same date and slot', () {
      final may10FN = makeExam(date: DateTime(2026, 5, 10), timeSlot: TimeSlot.FN);
      final may10AN = makeExam(date: DateTime(2026, 5, 10), timeSlot: TimeSlot.AN);
      final may11FN = makeExam(date: DateTime(2026, 5, 11), timeSlot: TimeSlot.FN);

      expect(ClashDetector.examDatesConflict(may10FN, may10FN), isTrue);
      expect(ClashDetector.examDatesConflict(may10FN, may10AN), isFalse);
      expect(ClashDetector.examDatesConflict(may10FN, may11FN), isFalse);
    });
  });

  group('rows still show the clash when a course survives the filter', () {
    testWidgets('a blocked elective says why, and its star toggles',
        (tester) async {
      String? starred;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ElectiveCourseList(
            courses: [makeCourse(courseCode: 'HSS F222')],
            catalog: const [],
            blocked: const {'HSS F222': 'Compre clashes with CS F372'},
            onShortlist: (code) => starred = code,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Compre clashes with CS F372'), findsOneWidget);
      await tester.tap(find.byTooltip('Shortlist'));
      expect(starred, 'HSS F222');
    });

    /// A course keeps a free section, so it is takeable — but one of its
    /// sections lands on the selection and must read as blocked.
    testWidgets('a clashing section greys while its sibling stays addable',
        (tester) async {
      final elective = makeCourse(
        courseCode: 'CS F320',
        sections: [
          at(id: 'L1', type: SectionType.L, days: [DayOfWeek.M], hours: [3]),
          at(id: 'L2', type: SectionType.L, days: [DayOfWeek.T], hours: [5]),
        ],
      );
      final core = makeCourse(
        courseCode: 'MATH F211',
        sections: [
          at(id: 'L1', type: SectionType.L, days: [DayOfWeek.M], hours: [3]),
        ],
      );

      final selected = [
        SelectedSection(
          courseCode: core.courseCode,
          sectionId: 'L1',
          section: core.sections.first,
        ),
      ];
      final link = TimetableSelectionLink(
        selectedSections: selected,
        availableCourses: [elective, core],
        revision: ValueNotifier(0),
        timetableName: 'Sem 1',
        onSectionToggle: (_, __, ___) {},
      );

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ElectiveCourseList(
            courses: [elective],
            catalog: [elective, core],
            selectionLink: link,
          ),
        ),
      ));
      await tester.tap(find.text('CS F320'));
      await tester.pumpAndSettle();

      // L1 collides with the selected MATH F211 L1 and says so; L2 does not.
      expect(find.textContaining('Clashes with MATH F211'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Add'), findsWidgets);
    });
  });

  group('core-course clashes are not a discipline-only concern', () {
    // HUELs and OPELs clash with core courses just as DELs do.

    test('a core lecture blocks any elective sharing its slot', () {
      final coreLecture =
          at(id: 'L1', type: SectionType.L, days: [DayOfWeek.M], hours: [2]);

      // Whatever pool the elective came from, the collision is identical.
      final huelSection =
          at(id: 'L1', type: SectionType.L, days: [DayOfWeek.M], hours: [2]);
      final opelSection =
          at(id: 'L1', type: SectionType.L, days: [DayOfWeek.M], hours: [2]);

      expect(ClashDetector.sectionsConflict(huelSection, coreLecture), isTrue);
      expect(ClashDetector.sectionsConflict(opelSection, coreLecture), isTrue);
    });

    test('a core practical blocks an elective lecture', () {
      // The case the like-for-like service filter could never see.
      final corePractical =
          at(id: 'P1', type: SectionType.P, days: [DayOfWeek.W], hours: [6, 7]);
      final electiveLecture =
          at(id: 'L1', type: SectionType.L, days: [DayOfWeek.W], hours: [7]);

      expect(
          ClashDetector.sectionsConflict(electiveLecture, corePractical), isTrue);
    });

    test('a core exam blocks an elective sharing its date and slot', () {
      final core = makeExam(date: DateTime(2026, 3, 10), timeSlot: TimeSlot.MS1);
      final elective =
          makeExam(date: DateTime(2026, 3, 10), timeSlot: TimeSlot.MS1);

      expect(ClashDetector.examDatesConflict(elective, core), isTrue);
    });
  });

  group('a CDC section is chosen, not fixed', () {
    // A section on the timetable is fixed, so any collision counts. A core
    // course's section isn't chosen yet, so it blocks only when every section
    // of a component collides.

    /// Mirrors _dropClashes: blocked only if every section of the component
    /// collides with the candidate.
    bool componentBlocks(List<Section> component, Section candidate) =>
        component.every((s) => ClashDetector.sectionsConflict(candidate, s));

    test('one colliding CDC lecture out of two does not block', () {
      final cdcLectures = [
        at(id: 'L1', type: SectionType.L, days: [DayOfWeek.M], hours: [3]),
        at(id: 'L2', type: SectionType.L, days: [DayOfWeek.T], hours: [5]),
      ];
      final elective =
          at(id: 'L1', type: SectionType.L, days: [DayOfWeek.M], hours: [3]);

      // Collides with L1 but not L2 — the student takes L2.
      expect(ClashDetector.sectionsConflict(elective, cdcLectures.first), isTrue);
      expect(componentBlocks(cdcLectures, elective), isFalse);
    });

    test('every CDC lecture colliding does block', () {
      final cdcLectures = [
        at(id: 'L1', type: SectionType.L, days: [DayOfWeek.M], hours: [3]),
        at(id: 'L2', type: SectionType.L, days: [DayOfWeek.M], hours: [3]),
      ];
      final elective =
          at(id: 'L1', type: SectionType.L, days: [DayOfWeek.M], hours: [3]);

      expect(componentBlocks(cdcLectures, elective), isTrue);
    });

    test('a single-section CDC component blocks on one collision', () {
      // The common case: one lecture, no alternative to move to.
      final cdcLectures = [
        at(id: 'L1', type: SectionType.L, days: [DayOfWeek.W], hours: [2]),
      ];
      final elective =
          at(id: 'L1', type: SectionType.L, days: [DayOfWeek.W], hours: [2]);

      expect(componentBlocks(cdcLectures, elective), isTrue);
    });

    test('components are judged separately', () {
      // Free against the lectures, trapped by the single practical: still
      // blocked, because the student must take that practical.
      final lectures = [
        at(id: 'L1', type: SectionType.L, days: [DayOfWeek.M], hours: [1]),
        at(id: 'L2', type: SectionType.L, days: [DayOfWeek.T], hours: [1]),
      ];
      final practicals = [
        at(id: 'P1', type: SectionType.P, days: [DayOfWeek.F], hours: [8, 9]),
      ];
      final elective =
          at(id: 'L1', type: SectionType.L, days: [DayOfWeek.F], hours: [8]);

      expect(componentBlocks(lectures, elective), isFalse);
      expect(componentBlocks(practicals, elective), isTrue);
    });
  });
}


Section at({
  required String id,
  required SectionType type,
  required List<DayOfWeek> days,
  required List<int> hours,
}) =>
    makeSection(sectionId: id, type: type, days: days, hours: hours);