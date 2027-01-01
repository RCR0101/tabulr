import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/utils/course_filters.dart';
import 'package:timetable_maker/utils/course_search.dart';
import 'package:timetable_maker/utils/course_utils.dart';
import 'package:timetable_maker/utils/missing_course.dart';
import '../helpers/test_data.dart';

void main() {
  test('a course is found by code, title or what students call it', () {
    bool ml(String q) => courseMatches('BITS F464', 'Machine Learning', q);
    for (final q in ['ml', 'ML ', 'machine', 'bits f46']) {
      expect(ml(q), isTrue, reason: q);
    }
    expect(ml('dsa'), isFalse);
    expect(courseMatches('CS F211', 'Data Structures & Algorithms', 'dsa'), isTrue);
  });

  test('cut-off titles are found by the whole word, and "and" by "&"', () {
    for (final (title, queries) in [
      ('Discr Struc for Comp Sci', ['discrete structures', 'discrete structures for computer science', 'discr struc']),
      ('Microproc & Interfacing', ['microprocessors', 'microprocessors and interfacing', 'microproc']),
      ('Object Oriented Prog', ['object-oriented programming', 'oriented object']),
      ('Mathematics III', ['maths 3', 'mathematics iii', 'math']),
      ('Design & Analysis of Algorithms', ['DESIGN & ANAL OF ALGO', 'design and analysis of algorithms', 'analysis algorithms']),
    ]) {
      for (final q in queries) {
        expect(courseMatches('XX F111', title, q), isTrue, reason: '$q in $title');
      }
    }
    for (final q in ['XX-F111', 'xxf111', 'XX F111 Mathematics III', '  ']) {
      expect(courseMatches('XX F111', 'Mathematics III', q), isTrue, reason: q);
    }
    expect(courseMatches('CS F212', 'Database Systems', 'data mining'), isFalse);
    expect(courseMatches('CS F212', 'Database Systems', 'and'), isFalse);
  });

  group('the course browser', () {
    Course course(String code, String title, {CreditBasis basis = CreditBasis.units, bool running = true}) => Course(
      courseCode: code, courseTitle: title, lectureCredits: 3, practicalCredits: 0, totalCredits: 3,
      variants: [CourseVariant(comCode: 0, credits: basis == CreditBasis.units ? 3 : 0, creditHours: basis == CreditBasis.hours ? 9 : 0)],
      sections: running ? [makeSection()] : const [],
    );
    final running = [
      course('CS F212', 'Database Systems'),
      course('CS F363', 'Compiler Construction'),
      course('CHEM U101', 'General Chemistry', basis: CreditBasis.hours),
      course('BITS E593', 'Reading Course I', running: false),
    ];

    test('forgives a slip only when nothing matched as typed', () {
      List<String> found(String q) => [for (final c in CourseUtils.searchCourses(running, q)) c.courseCode];
      expect(found('databse'), ['CS F212']);
      expect(found('complier construction'), ['CS F363']);
      expect(found('database'), ['CS F212']);
      expect(found('xyzzy'), isEmpty);
    });

    test('says why nothing is shown', () {
      String why(String q, {CourseFilters filters = const CourseFilters()}) => explainNoCourses(
        query: q, filters: filters, running: running, basis: CreditBasis.units, pools: ElectivePools.empty,
        everyCourse: [...running, course('CS F241', 'Microproc & Interfacing', running: false)],
      ).title;
      expect(why('microprocessors'), 'Not running this semester');
      expect(why('database', filters: CourseFilters(units: {5.0})), 'Hidden by your filters');
      expect(why('chemistry'), 'Counted in credit hours');
      expect(why('reading'), 'No sections listed yet');
      expect(why('xyzzy'), 'No courses found');
    });
  });
}
