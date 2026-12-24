import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/week_options.dart';

import '../helpers/test_data.dart';

void main() {
  Course course(String code, List<Section> sections) =>
      makeCourse(courseCode: code, sections: sections);
  Section sec(
    String id,
    List<DayOfWeek> days,
    List<int> hours, {
    String prof = 'Prof X',
  }) => makeSection(sectionId: id, days: days, hours: hours, instructor: prof);
  List<SelectedSection> firsts(List<Course> courses) => [
    for (final c in courses)
      makeSelectedSection(
        courseCode: c.courseCode,
        sectionId: c.sections.first.sectionId,
        section: c.sections.first,
      ),
  ];

  test('every free hour between classes is a gap, lunchtime included', () {
    // 10 AM and 3 PM: 11, 12, 1 and 2 are between.
    final week = WeekShape.of([
      sec('L1', [DayOfWeek.M], [3]),
      sec('L2', [DayOfWeek.M], [8]),
    ]);
    expect(week.gapHours, 4);
    expect(week.noLunchDays, isEmpty);
    expect(
      WeekShape.of([sec('L1', [DayOfWeek.T], [5, 6])]).noLunchDays,
      {DayOfWeek.T},
    );
  });

  test('states what changes as facts, days with the same change together', () {
    final courses = [
      course('CS F211', [
        sec('L1', [DayOfWeek.M, DayOfWeek.W], [1]),
        sec('L2', [DayOfWeek.M, DayOfWeek.W], [5], prof: 'Prof Y'),
      ]),
      course('MATH F211', [sec('L1', [DayOfWeek.M, DayOfWeek.W], [2])]),
    ];
    final option = WeekOptions.find(firsts(courses), courses).single;
    expect(option.changes, [
      'Mon and Wed: 9 AM to 1 PM (was 8 AM to 10 AM)',
      'Gaps: 4 hours (was 0)',
      'Instructor: Prof Y (was Prof X)',
    ]);
  });

  test('leaves out sections that clash or have no hours yet', () {
    final courses = [
      course('CS F211', [
        sec('L1', [DayOfWeek.M], [1]),
        sec('L2', [DayOfWeek.M], [2]), // on top of MATH
        Section(
          sectionId: 'L3',
          type: SectionType.L,
          instructor: '',
          room: '',
          schedule: [],
        ),
      ]),
      course('MATH F211', [sec('L1', [DayOfWeek.M], [2])]),
    ];
    expect(WeekOptions.find(firsts(courses), courses), isEmpty);
  });

  test('a clash elsewhere does not hide the options, and clearing one is said',
      () {
    final courses = [
      course('CS F211', [
        sec('L1', [DayOfWeek.M], [2]),
        sec('L2', [DayOfWeek.M], [3]),
      ]),
      course('MATH F211', [sec('L1', [DayOfWeek.M], [2])]),
      course('EEE F111', [
        sec('L1', [DayOfWeek.F], [1]),
        sec('L2', [DayOfWeek.F], [2]),
      ]),
    ];
    final options = WeekOptions.find(firsts(courses), courses);
    expect(options.map((o) => o.course.courseCode), ['CS F211', 'EEE F111']);
    expect(options.first.changes, contains('Clash: gone'));
  });

  group('ranking', () {
    // CS at 8, MATH at 9. L2 closes the day up later, L3 spreads it out.
    final courses = [
      course('CS F211', [
        sec('L1', [DayOfWeek.M], [1]),
        sec('L2', [DayOfWeek.M], [4]),
        sec('L3', [DayOfWeek.M], [8], prof: 'Prof Y'),
      ]),
      course('MATH F211', [sec('L1', [DayOfWeek.M], [3])]),
    ];
    final options = WeekOptions.find(firsts(courses), courses);
    List<String> ids(Set<WeekWish> wishes) => [
      for (final o in WeekOptions.matching(options, wishes)) o.to.sectionId,
    ];

    test('opposite wishes give opposite answers', () {
      expect(ids({WeekWish.fewerGaps}), ['L2']);
      final spread = [
        course('CS F211', [
          sec('L1', [DayOfWeek.M], [2]),
          sec('L2', [DayOfWeek.M], [5]),
        ]),
        course('MATH F211', [sec('L1', [DayOfWeek.M], [3])]),
      ];
      final both = WeekOptions.find(firsts(spread), spread);
      expect(WeekOptions.matching(both, {WeekWish.moreBreaks}), hasLength(1));
      expect(WeekOptions.matching(both, {WeekWish.fewerGaps}), isEmpty);
    });

    test('one that also goes against a wish comes after one that does not', () {
      expect(ids({WeekWish.startLater}), ['L2', 'L3']);
      final wishes = {WeekWish.startLater, WeekWish.sameInstructor};
      expect(ids(wishes), ['L2', 'L3']);
      final last = WeekOptions.matching(options, wishes).last;
      expect(last.against(wishes), [WeekWish.sameInstructor]);
    });

    test('a free day given up counts against wanting free days', () {
      final free = [
        course('CS F211', [
          sec('L1', [DayOfWeek.M], [1]),
          sec('L2', [DayOfWeek.T], [1]),
        ]),
        course('MATH F211', [sec('L1', [DayOfWeek.M], [3])]),
      ];
      final o = WeekOptions.find(firsts(free), free).single;
      expect(o.effect[WeekWish.freeDays], -1);
    });
  });
}
