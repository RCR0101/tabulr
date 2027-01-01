import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/utils/course_filters.dart';

import '../helpers/test_data.dart';

void main() {
  final dsa = makeCourse(
    courseCode: 'CS F211',
    courseTitle: 'Data Structures',
    sections: [makeSection(instructor: 'ASHA RAO', days: [DayOfWeek.M], hours: [2])],
    midSemExam: makeExam(date: DateTime(2027, 3, 9)),
    endSemExam: makeExam(date: DateTime(2027, 5, 9)),
  );
  final econ = makeCourse(
    courseCode: 'ECON F211',
    courseTitle: 'Principles of Economics',
    lectureCredits: 2,
    practicalCredits: 0,
    sections: [makeSection(instructor: 'Ravi', days: [DayOfWeek.T], hours: [5])],
    midSemExam: makeExam(date: DateTime(2027, 3, 10)),
  );
  final bare = makeCourse(
    courseCode: 'CS F320',
    courseTitle: 'Foundations of Data Science',
    sections: [],
  );
  const pools = ElectivePools(cdcs: {'CS F211'}, dels: {'CS F320'}, huels: {});

  List<String> found(CourseFilters f, {String query = '', ElectivePools p = pools}) =>
      [for (final c in f.apply([dsa, econ, bare], query, p)) c.courseCode];

  test('no filter keeps every course, those without sections included', () {
    expect(found(const CourseFilters()), ['CS F211', 'ECON F211', 'CS F320']);
    expect(const CourseFilters().includeSectionless, isTrue);
  });

  test('each filter narrows on its own', () {
    expect(found(const CourseFilters(), query: 'data'), unorderedEquals(['CS F211', 'CS F320']));
    // The search covers code, name and teacher.
    expect(found(const CourseFilters(), query: 'econ'), ['ECON F211']);
    expect(found(const CourseFilters(), query: 'asha'), ['CS F211']);
    expect(found(CourseFilters(units: {2.0})), ['ECON F211']);
    expect(found(CourseFilters(units: {2.0, 4.0})), hasLength(3));
    expect(found(const CourseFilters(closedHours: {(DayOfWeek.M, 2)})), unorderedEquals(['ECON F211', 'CS F320']), reason: 'one has no class times');
    expect(found(const CourseFilters(fitsWeek: true)), hasLength(3), reason: 'nothing to fit yet');
    expect(found(CourseFilters(midSemDate: DateTime(2027, 3, 10))), ['ECON F211']);
    expect(found(CourseFilters(endSemDate: DateTime(2027, 5, 9))), ['CS F211']);
    expect(found(const CourseFilters(electivePools: {ElectivePool.open})), ['ECON F211']);
    expect(found(const CourseFilters(electivePools: {ElectivePool.discipline})), ['CS F320']);
  });

  test('filters add up', () {
    expect(found(CourseFilters(units: {4.0}, closedHours: {(DayOfWeek.T, 5)}), query: 'data'), unorderedEquals(['CS F211', 'CS F320']));
    expect(found(CourseFilters(units: {2.0}, closedHours: {(DayOfWeek.T, 5)})), isEmpty);
  });

  test('a closed hour is never in what is shown', () {
    List<String> open(List<Section> sections, Set<(DayOfWeek, int)> closed) => [
      for (final c in CourseFilters(closedHours: closed).apply([makeCourse(sections: sections)], '', ElectivePools.empty))
        c.courseCode,
    ];
    final eight = {for (final d in DayOfWeek.values) (d, 1)};
    final early = makeSection(sectionId: 'L1', days: [DayOfWeek.M, DayOfWeek.W], hours: [1]);
    final tutorial = makeSection(sectionId: 'T1', type: SectionType.T, days: [DayOfWeek.T], hours: [3]);
    // It used to pass for its tutorial at ten.
    expect(open([early, tutorial], eight), isEmpty);
    expect(open([early, makeSection(sectionId: 'L2', days: [DayOfWeek.Th], hours: [4]), tutorial], eight), hasLength(1));
    // Ten on a Monday is not ten on the Tuesday it meets.
    expect(open([tutorial], {(DayOfWeek.M, 3)}), hasLength(1));
  });

  test('elective types that never loaded hide nothing', () {
    expect(
      found(const CourseFilters(electivePools: {ElectivePool.open}), p: ElectivePools.empty),
      hasLength(3),
    );
  });
}
