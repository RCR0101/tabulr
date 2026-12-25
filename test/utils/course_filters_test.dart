import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/utils/course_utils.dart';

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
  });

  test('each filter narrows on its own', () {
    expect(found(const CourseFilters(), query: 'data'), unorderedEquals(['CS F211', 'CS F320']));
    expect(found(const CourseFilters(courseCode: 'econ')), ['ECON F211']);
    expect(found(const CourseFilters(instructor: 'asha')), ['CS F211']);
    expect(found(const CourseFilters(maxCredits: 2)), ['ECON F211']);
    expect(found(const CourseFilters(minCredits: 3)), ['CS F211', 'CS F320']);
    expect(found(const CourseFilters(days: [DayOfWeek.T])), ['ECON F211']);
    expect(found(const CourseFilters(hours: [2])), ['CS F211']);
    expect(found(CourseFilters(midSemDate: DateTime(2027, 3, 10))), ['ECON F211']);
    expect(found(CourseFilters(endSemDate: DateTime(2027, 5, 9))), ['CS F211']);
    expect(found(const CourseFilters(electivePools: {ElectivePool.open})), ['ECON F211']);
    expect(found(const CourseFilters(electivePools: {ElectivePool.discipline})), ['CS F320']);
  });

  test('filters add up', () {
    expect(found(const CourseFilters(instructor: 'asha', days: [DayOfWeek.M]), query: 'data'), ['CS F211']);
    expect(found(const CourseFilters(instructor: 'asha', days: [DayOfWeek.T])), isEmpty);
  });

  test('elective types that never loaded hide nothing', () {
    expect(
      found(const CourseFilters(electivePools: {ElectivePool.open}), p: ElectivePools.empty),
      hasLength(3),
    );
  });
}
