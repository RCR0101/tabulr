import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/prerequisite.dart';
import 'package:timetable_maker/services/core/semester_balance.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';

void main() {
  final courses = {
    for (final c in ['A', 'B', 'C', 'D', 'H'])
      c: CourseMasterEntry(
        courseCode: c,
        title: c,
        credits: c == 'H' ? 0 : 4,
        creditHours: c == 'H' ? 10 : 0,
        type: 'Normal',
      ),
  };
  final requirements = [
    CoursePrerequisites(
      courseCode: 'D',
      hasPrerequisites: true,
      groups: [
        PrerequisiteGroup([Prerequisite(courseCode: 'A', type: 'pre')]),
      ],
    ),
  ];
  List<List<String>> run(
    List<List<String>> t, {
    Set<String> pinned = const {},
  }) => balancePlan(
    terms: t,
    courses: courses,
    requirements: requirements,
    start: 4052,
    record: AcademicRecord.empty,
    pinned: pinned,
  );
  test('balances a copy while respecting prerequisites and pins', () {
    final terms = [
      ['A', 'B', 'C'],
      ['D'],
    ];
    expect(run(terms, pinned: {'B'}), [
      ['A', 'B'],
      ['D', 'C'],
    ]);
    expect(terms.first, ['A', 'B', 'C']);
    expect(run(terms, pinned: {'B', 'C'}), terms);
  });
  test('keeps incompatible, unknown and placement terms separate', () {
    for (final target in ['H', '?', 'BITS F412']) {
      final terms = [
        ['A', 'B', 'C'],
        [target],
      ];
      expect(run(terms), terms);
    }
  });
  test('uses empty semesters without changing course membership', () {
    final result = run([
      ['A', 'B', 'C', 'D'],
      [],
    ]);
    expect(result.map((t) => t.length), [2, 2]);
    expect(result.expand((t) => t), unorderedEquals(['A', 'B', 'C', 'D']));
  });
}
