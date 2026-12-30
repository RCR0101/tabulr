import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/clash_detector.dart';
import 'package:timetable_maker/services/core/elective_finder.dart';
import 'package:timetable_maker/services/core/elective_fit.dart';
import 'package:timetable_maker/services/core/week_options.dart';

import '../helpers/test_data.dart';

void main() {
  Section sec(String id, List<DayOfWeek> days, List<int> hours,
          [SectionType type = SectionType.L]) =>
      makeSection(sectionId: id, days: days, hours: hours, type: type);
  Course course(String code, List<Section> sections, {ExamSchedule? compre}) =>
      makeCourse(courseCode: code, sections: sections, endSemExam: compre);
  SelectedSection pick(Course c, [int i = 0]) => makeSelectedSection(
    courseCode: c.courseCode,
    sectionId: c.sections[i].sectionId,
    section: c.sections[i],
  );
  ElectiveFit fitOf({
    List<Course> core = const [],
    List<SelectedSection> selected = const [],
    List<Course> catalog = const [],
  }) => ElectiveFit(core: [for (final c in core) [c]], selected: selected, catalog: catalog);

  const m = [DayOfWeek.M];

  test('an elective that fits each core course but not both is blocked', () {
    // A and B each have hours 1 and 2, so together they fill both.
    final a = course('CS F211', [sec('L1', m, [1]), sec('L2', m, [2])]);
    final b = course('CS F212', [sec('L1', m, [1]), sec('L2', m, [2])]);
    final elective = course('HSS F222', [sec('L1', m, [1])]);

    expect(fitOf(core: [a]).blockedBy(elective), isNull);
    expect(fitOf(core: [b]).blockedBy(elective), isNull);
    expect(
      fitOf(core: [a, b]).blockedBy(elective),
      'No mix of sections leaves room for this and all your core courses',
    );
  });

  test('a core course does not clash with itself', () {
    final a = course('CS F211', [sec('L1', m, [1])]);
    expect(fitOf(core: [a]).blockedBy(a), isNull);
  });

  test('says what is in the way', () {
    final os = course(
      'CS F372',
      [sec('L1', m, [3])],
      compre: makeExam(date: DateTime(2026, 5, 10)),
    );
    final sameExam = course(
      'HSS F222',
      [sec('L1', m, [5])],
      compre: makeExam(date: DateTime(2026, 5, 10)),
    );
    final oneLecture = course('GS F211', [sec('L1', m, [3])]);
    final onTimetable = fitOf(selected: [pick(os)], catalog: [os]);
    expect(onTimetable.blockedBy(sameExam), 'Compre clashes with CS F372');
    expect(
      onTimetable.blockedBy(oneLecture),
      'Its only lecture clashes with CS F372',
    );
    expect(
      fitOf(core: [os]).blockedBy(oneLecture),
      'Its only lecture clashes with every lecture of CS F372',
    );
    expect(onTimetable.blockedBy(os), isNull, reason: 'it is already on there');
  });

  test('a component not chosen yet still needs room', () {
    final dsa = course('CS F211', [
      sec('L1', m, [1]),
      sec('T1', m, [2], SectionType.T),
    ]);
    final fit = fitOf(selected: [pick(dsa)], catalog: [dsa]);
    expect(fit.blockedBy(course('HSS F222', [sec('L1', m, [2])])), isNotNull);
    expect(fit.weeks([]).single, hasLength(2));
  });

  test('core courses that cannot sit together do not block everything', () {
    final a = course('CS F211', [sec('L1', m, [1])]);
    final b = course('CS F212', [sec('L1', m, [1])]);
    final fit = fitOf(core: [a, b]);
    expect(fit.leftOut, [b]);
    expect(fit.blockedBy(course('HSS F222', [sec('L1', m, [2])])), isNull);
  });

  test('an either-or core course only needs one of the two', () {
    final a = course('CS F211', [sec('L1', m, [1])]);
    final b = course('IS F211', [sec('L1', m, [2])]);
    final fit = ElectiveFit(core: [[a, b]], selected: const [], catalog: [a, b]);
    final elective = course('HSS F222', [sec('L1', m, [1])]);
    expect(fit.blockedBy(elective), isNull);
    expect(
      {for (final s in fit.weeks([elective]).single) s.courseCode},
      {'IS F211', 'HSS F222'},
    );
    expect(fit.blockedBy(course('HSS F2', [sec('L1', m, [1]), sec('T1', m, [2], SectionType.T)])), isNotNull);
  });

  test('weeks leaves out a core choice whose exam is at the same time', () {
    final day = makeExam(date: DateTime(2026, 5, 10));
    final a = course('CS F211', [sec('L1', m, [1])], compre: day);
    final b = course('CS F212', [sec('L1', m, [2])]);
    final elective = course('HSS F222', [sec('L1', m, [5])], compre: day);
    final weeks = ElectiveFit(core: [[a, b]], selected: const [], catalog: const []).weeks([elective], limit: 9);
    expect(weeks, isNotEmpty);
    expect([for (final w in weeks) ...w.map((s) => s.courseCode)], isNot(contains('CS F211')));
  });

  test('agrees with trying every combination', () {
    final random = Random(3);
    Course any(String code) => course(code, [
      for (var i = 0; i < 1 + random.nextInt(3); i++)
        sec('L$i', [DayOfWeek.values[random.nextInt(2)]], [1 + random.nextInt(3)]),
      if (random.nextBool())
        for (var i = 0; i < 1 + random.nextInt(2); i++)
          sec('T$i', [DayOfWeek.values[random.nextInt(2)]],
              [1 + random.nextInt(3)], SectionType.T),
    ]);
    bool possible(List<Course> courses) {
      var weeks = <List<Section>>[const []];
      for (final c in courses) {
        for (final type in SectionType.values) {
          final options = c.sections.where((s) => s.type == type);
          if (options.isEmpty) continue;
          weeks = [
            for (final w in weeks)
              for (final s in options)
                if (!w.any((o) => ClashDetector.sectionsConflict(o, s))) [...w, s],
          ];
        }
      }
      return weeks.isNotEmpty;
    }

    var blocked = 0;
    for (var i = 0; i < 400; i++) {
      final core = [any('A'), any('B')];
      final elective = any('E');
      if (!possible(core)) continue;
      final fits = fitOf(core: core).blockedBy(elective) == null;
      expect(fits, possible([...core, elective]), reason: 'case $i');
      if (!fits) blocked++;
    }
    expect(blocked, greaterThan(20));
  });

  group('finder', () {
    final core = course('CS F211', [sec('L1', m, [1])]);
    final huels = [
      course('HSS F1', [sec('L1', [DayOfWeek.T], [1])]),
      course('HSS F2', [sec('L1', [DayOfWeek.F], [9])]),
      course('HSS F3', [sec('L1', m, [1])]), // on top of the core course
    ];
    final dels = [
      course('CS F1', [sec('L1', [DayOfWeek.T], [2])]),
      course('CS F2', [sec('L1', [DayOfWeek.T], [1])]), // same hour as HSS F1
    ];
    Future<ElectiveSearch?> find({
      int huel = 1,
      int del = 1,
      double load = 0,
      Set<WeekWish> wishes = const {},
      Set<String> shortlist = const {},
      bool Function()? cancelled,
    }) => ElectiveFinder.find(
      fit: fitOf(core: [core]),
      pools: {ElectivePool.humanities: huels, ElectivePool.discipline: dels},
      want: {ElectivePool.humanities: huel, ElectivePool.discipline: del},
      catalog: [core, ...huels, ...dels],
      basis: CreditBasis.units,
      load: load,
      wishes: wishes,
      shortlist: shortlist,
      cancelled: cancelled ?? () => false,
    );
    Set<String> names(ElectiveSearch s) => {
      for (final w in s.weeks)
        ([for (final (_, c) in w.electives) c.courseCode]..sort()).join('+'),
    };

    test('gives every mix that fits, with the core course placed', () async {
      final found = (await find())!;
      expect(names(found), {'CS F1+HSS F1', 'CS F1+HSS F2', 'CS F2+HSS F2'});
      for (final w in found.weeks) {
        expect(w.sections.map((s) => s.courseCode), contains('CS F211'));
        expect(w.shape.doubleBooked, 0);
      }
    });

    test('wishes and the shortlist decide the order', () async {
      final free = (await find(wishes: {WeekWish.freeDays}))!;
      expect(names(free).first, 'CS F1+HSS F1');
      final starred = (await find(shortlist: {'CS F2'}))!;
      expect(names(starred).first, 'CS F2+HSS F2');
    });

    test('says why there is nothing', () async {
      expect((await find(huel: 3))!.problem, 'Only 2 HUELs fit your week.');
      expect((await find(load: 20))!.problem, contains('limit'));
      expect((await find(huel: 0, del: 0))!.problem, contains('how many'));
      expect(await find(cancelled: () => true), isNull);
    });

    test('a big request stays quick and offers a spread', () async {
      final many = [
        for (var i = 0; i < 60; i++)
          course('HSS F$i', [
            sec('L1', [DayOfWeek.values[i % 6]], [2 + i % 7]),
          ]),
      ];
      final clock = Stopwatch()..start();
      final found = (await ElectiveFinder.find(
        fit: fitOf(core: [core]),
        pools: {ElectivePool.humanities: many},
        want: {ElectivePool.humanities: 3},
        catalog: [core, ...many],
        basis: CreditBasis.units,
        load: 0,
        wishes: {WeekWish.freeDays, WeekWish.fewerGaps},
        cancelled: () => false,
      ))!;
      expect(clock.elapsed, lessThan(const Duration(seconds: 5)));
      expect(found.weeks, hasLength(ElectiveFinder.shown));
      final uses = <String, int>{};
      for (final w in found.weeks) {
        for (final (_, c) in w.electives) {
          uses.update(c.courseCode, (n) => n + 1, ifAbsent: () => 1);
        }
      }
      expect(uses.values.reduce(max), lessThanOrEqualTo(4));
    });
  });
}
