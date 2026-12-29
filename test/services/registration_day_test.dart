import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/registration.dart';
import 'package:timetable_maker/services/core/schedule_clashes.dart';
import 'package:timetable_maker/services/core/timetable_repair_service.dart';

import '../helpers/test_data.dart';

/// Courses with nothing arranged to fit: any section may clash with any other.
List<Course> _campus(Random r, int count) => [
  for (var c = 0; c < count; c++)
    makeCourse(
      courseCode: 'CS F${200 + c}',
      endSemExam: makeExam(
        date: DateTime(2027, 5, 1 + r.nextInt(14)),
        timeSlot: r.nextBool() ? TimeSlot.FN : TimeSlot.AN,
      ),
      sections: [
        for (final (type, most) in [
          (SectionType.L, 4),
          (SectionType.T, 6),
          (SectionType.P, 5),
        ])
          if (type == SectionType.L || r.nextBool())
            for (var n = 1, last = 1 + r.nextInt(most); n <= last; n++)
              _section(r, type, n),
      ],
    ),
];

Section _section(Random r, SectionType type, int n) {
  final hour = 1 + r.nextInt(9);
  return makeSection(
    sectionId: '${type.name}$n',
    type: type,
    instructor: 'Teacher ${r.nextInt(40)}',
    days:
        (List.of(DayOfWeek.values)
          ..shuffle(r)).take(type == SectionType.L ? 3 : 1).toList(),
    hours: [hour, if (type == SectionType.P) hour + 1],
  );
}

bool _clashes(List<SelectedSection> week, List<Course> courses) =>
    ScheduleClashes.detectClashes(
      week,
      courses,
    ).any((c) => c.severity == ClashSeverity.error);

/// A week with no clashes, from as many of [courses] as fit.
List<SelectedSection> _week(Random r, List<Course> courses) {
  var week = <SelectedSection>[];
  course:
  for (final c in courses) {
    final next = [...week];
    for (final type in {for (final s in c.sections) s.type}) {
      final fits = [
        for (final s in c.sections)
          if (s.type == type)
            makeSelectedSection(
              courseCode: c.courseCode,
              sectionId: s.sectionId,
              section: s,
            ),
      ]..removeWhere((s) => _clashes([...next, s], courses));
      if (fits.isEmpty) continue course;
      next.add(fits[r.nextInt(fits.length)]);
    }
    week = next;
  }
  return week;
}

List<String> _parts(List<SelectedSection> week) =>
    week.map(TimetableRepairPreferences.component).toList()..sort();

void main() {
  test('300 random registration days never lose a seat or offer a clash', () {
    var repaired = 0, stuck = 0;
    for (var seed = 0; seed < 300; seed++) {
      final r = Random(seed);
      final courses = _campus(r, 7);
      final s = Registration(
        makeTimetable(courses: courses, selectedSections: _week(r, courses)),
      );
      final wanted = _parts(s.week.selectedSections);

      while (s.locked.length < s.active.length) {
        final open = s.active.difference(s.locked).toList();
        final id = open[r.nextInt(open.length)];
        if (r.nextDouble() < .6) {
          s.mark(id, 'registered');
          continue;
        }
        s.mark(id, 'full');
        final before = [...s.week.selectedSections];
        final plans = s.options();
        expect(s.week.selectedSections, before, reason: 'seed $seed: preview');
        for (final plan in plans) {
          final why = 'seed $seed, $id full: ${plan.changes.map((c) => c.summary)}';
          final ids = plan.newSections.map(Registration.id).toSet();
          expect(_clashes(plan.newSections, courses), isFalse, reason: why);
          expect(ids, containsAll(s.locked), reason: why);
          expect(ids.intersection(s.closed), isEmpty, reason: why);
          expect(_parts(plan.newSections), wanted, reason: why);
          expect(plan.collateralChanges.length, lessThan(3), reason: why);
          expect(s.allows(plan.newSections), isTrue, reason: why);
        }
        if (plans.isEmpty) {
          // Nothing fits: the student gives this course up.
          stuck++;
          final code = id.substring(0, id.lastIndexOf(' '));
          s.week.selectedSections.removeWhere((x) => x.courseCode == code);
          s.registered.removeWhere((x) => x.startsWith('$code '));
          wanted
            ..clear()
            ..addAll(_parts(s.week.selectedSections));
        } else {
          repaired++;
          s.week.selectedSections
            ..clear()
            ..addAll(plans[r.nextInt(plans.length)].newSections);
        }
      }
      expect(_clashes(s.week.selectedSections, courses), isFalse);
    }
    // Both endings must really happen, or the checks above prove nothing.
    expect(repaired, greaterThan(300));
    expect(stuck, greaterThan(50));
  });

  test('a section selected on ERP but since dropped does not rule out every change', () {
    final courses = [
      makeCourse(courseCode: 'CS F211', sections: [makeSection(), makeSection(sectionId: 'L2', hours: [2])]),
      makeCourse(courseCode: 'CS F212', sections: [makeSection(hours: [5])]),
    ];
    final s = Registration(makeTimetable(courses: courses, selectedSections: [
      makeSelectedSection(courseCode: 'CS F211', section: courses.first.sections.first),
    ]));
    s.mark('CS F212 L1', 'registered'); // then taken off in the editor
    s.mark('CS F211 L1', 'full');
    final plan = s.options().single;
    expect(s.allows(plan.newSections), isTrue);
    s.mark('CS F211 L1', 'registered');
    expect(s.allows(plan.newSections), isFalse, reason: 'one still in the week is kept');
  });

  test('every swap that fits is found, and none that does not', () {
    var swaps = 0;
    for (var seed = 1000; seed < 1200; seed++) {
      final r = Random(seed);
      final courses = _campus(r, 7);
      final week = _week(r, courses);
      final tt = makeTimetable(courses: courses, selectedSections: week);
      for (final item in week) {
        final id = Registration.id(item);
        final fits = {
          for (final x
              in courses
                  .firstWhere((c) => c.courseCode == item.courseCode)
                  .sections)
            if (x.type == item.section.type &&
                x.sectionId != item.sectionId &&
                !_clashes([
                  for (final w in week)
                    if (w != item) w,
                  makeSelectedSection(
                    courseCode: item.courseCode,
                    sectionId: x.sectionId,
                    section: x,
                  ),
                ], courses))
              x.sectionId,
        };
        final found = TimetableRepairService.planClosures(
          tt,
          TimetableRepairPreferences(closed: {id}, maxAdditionalChanges: 0),
          maxPlans: 200,
        ).map((p) => p.changes.single.toSectionId);
        expect(found.toSet(), fits, reason: 'seed $seed, $id');
        swaps += fits.length;
        // The screen's own search must not say "no backup" when one exists.
        final session = Registration(tt)..mark(id, 'full');
        if (fits.isNotEmpty) {
          expect(session.options().first.isDirect, isTrue, reason: '$seed $id');
        } else if (session.options().isEmpty) {
          expect(() => session.explainFailure(), returnsNormally);
        }
      }
    }
    expect(swaps, greaterThan(200));
  });

  test('a crowded first-year week still answers at once', () {
    // The biggest courses run about 30 tutorials and 20 labs.
    final r = Random(7);
    final courses = [
      for (var c = 0; c < 8; c++)
        makeCourse(
          courseCode: 'MATH F${110 + c}',
          sections: [
            for (var n = 1; n <= 6; n++) _section(r, SectionType.L, n),
            for (var n = 1; n <= 30; n++) _section(r, SectionType.T, n),
            if (c.isEven)
              for (var n = 1; n <= 20; n++) _section(r, SectionType.P, n),
          ],
        ),
    ];
    final s = Registration(
      makeTimetable(courses: courses, selectedSections: _week(r, courses)),
    );
    final clock = Stopwatch()..start();
    for (final id in s.active.toList()) {
      s.mark(id, 'full');
      s.options();
      s.mark(id, 'open');
    }
    final each = clock.elapsedMilliseconds / s.active.length;
    // Generous: phones are slower than this, but CI machines are too.
    expect(each, lessThan(250), reason: '$each ms per closure');
  });
}
