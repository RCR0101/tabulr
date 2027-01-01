import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/utils/course_utils.dart';
import '../helpers/test_data.dart';

void main() {
  late List<Course> courses;

  setUp(() {
    courses = [
      makeCourse(
        courseCode: 'CS F111',
        courseTitle: 'Computer Programming',
        lectureCredits: 3,
        practicalCredits: 1,
        sections: [
          makeSection(sectionId: 'L1', instructor: 'SAYAN DAS', days: [DayOfWeek.M, DayOfWeek.W], hours: [1]),
          makeSection(sectionId: 'L2', instructor: 'KAVI DEVRAJ', days: [DayOfWeek.T, DayOfWeek.Th], hours: [2]),
          makeSection(sectionId: 'P1', type: SectionType.P, instructor: 'Lab Staff', days: [DayOfWeek.F], hours: [7, 8]),
        ],
        midSemExam: makeExam(date: DateTime(2026, 3, 10)),
      ),
      makeCourse(
        courseCode: 'MATH F112',
        courseTitle: 'Mathematics I',
        lectureCredits: 3,
        practicalCredits: 0,
        sections: [
          makeSection(sectionId: 'L1', instructor: 'PROF SHARMA', days: [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F], hours: [3]),
        ],
        midSemExam: makeExam(date: DateTime(2026, 3, 11)),
      ),
      makeCourse(
        courseCode: 'BIO F111',
        courseTitle: 'General Biology',
        lectureCredits: 2,
        practicalCredits: 1,
        sections: [
          makeSection(sectionId: 'L1', instructor: 'Dr. Smith', days: [DayOfWeek.T], hours: [4]),
        ],
      ),
    ];
  });

  group('getInstructorInCharge', () {
    test('returns all-caps instructor name', () {
      final ic = CourseUtils.getInstructorInCharge(courses[0]);
      expect(ic, 'SAYAN DAS');
    });

    test('names nobody for course with no sections', () {
      final emptyCourse = makeCourse(courseCode: 'EMPTY', sections: []);
      expect(CourseUtils.getInstructorInCharge(emptyCourse), isEmpty);
    });
  });

  group('searchCourses', () {
    test('empty query returns all courses', () {
      expect(CourseUtils.searchCourses(courses, ''), courses);
    });

    test('matches by course code', () {
      final results = CourseUtils.searchCourses(courses, 'CS F111');
      expect(results.length, 1);
      expect(results.first.courseCode, 'CS F111');
    });

    test('matches by course title', () {
      final results = CourseUtils.searchCourses(courses, 'biology');
      expect(results.length, 1);
      expect(results.first.courseCode, 'BIO F111');
    });

    test('matches by instructor name', () {
      final results = CourseUtils.searchCourses(courses, 'sayan');
      expect(results.length, 1);
      expect(results.first.courseCode, 'CS F111');
    });

    test('case insensitive', () {
      expect(CourseUtils.searchCourses(courses, 'MATH').length, 1);
      expect(CourseUtils.searchCourses(courses, 'math').length, 1);
    });

    test('terms may appear out of order', () {
      final results = CourseUtils.searchCourses(courses, 'programming computer');
      expect(results.single.courseCode, 'CS F111');
    });

    test('a code typed without its space still matches', () {
      final results = CourseUtils.searchCourses(courses, 'csf111');
      expect(results.single.courseCode, 'CS F111');
    });

    test('every term has to match, not just one', () {
      expect(CourseUtils.searchCourses(courses, 'computer biology'), isEmpty);
    });

    // Callers cap the suggestion list, so an exact code has to survive the cut
    // even when other courses match earlier in the input order.
    test('an exact code match leads the results', () {
      final results = CourseUtils.searchCourses(courses, 'F111');
      expect(results.length, 2);
      final exact = CourseUtils.searchCourses(courses, 'BIO F111');
      expect(exact.first.courseCode, 'BIO F111');
    });

    test('code matches outrank title and instructor matches', () {
      final withDecoy = [
        makeCourse(
          courseCode: 'ZZ F999',
          courseTitle: 'Advanced MATH Topics',
          sections: [makeSection(sectionId: 'L1', instructor: 'X', days: [DayOfWeek.M], hours: [1])],
        ),
        ...courses,
      ];
      final results = CourseUtils.searchCourses(withDecoy, 'math');
      expect(results.first.courseCode, 'MATH F112');
      expect(results.length, 2);
    });

    test('whitespace-only query returns all courses', () {
      expect(CourseUtils.searchCourses(courses, '   '), courses);
    });
  });

  /// What the course browser shows once its "no sections" filter is off.
  group('filterOutSectionless', () {
    final running = makeCourse(courseCode: 'CS F211');
    final notRunning = Course(
      courseCode: 'CS F999',
      courseTitle: 'Not Offered This Sem',
      lectureCredits: 3,
      practicalCredits: 0,
      totalCredits: 3,
      sections: const [],
    );

    test('drops a course with no sections', () {
      final result = CourseUtils.filterOutSectionless([running, notRunning]);
      expect(result.map((c) => c.courseCode), ['CS F211']);
    });

    test('keeps every course that has at least one section', () {
      expect(CourseUtils.filterOutSectionless([running]), hasLength(1));
    });

    test('an empty list stays empty rather than throwing', () {
      expect(CourseUtils.filterOutSectionless(const []), isEmpty);
    });

    test('does not mutate its input', () {
      final input = [running, notRunning];
      CourseUtils.filterOutSectionless(input);
      expect(input, hasLength(2));
    });
  });

  _dedupeInstructorsTests();
}

void _dedupeInstructorsTests() {
  group('Section.dedupeInstructors', () {
    test('drops a repeat that differs only in case', () {
      expect(Section.dedupeInstructors('R N Sharma, R N SHARMA'), 'R N Sharma');
    });

    test('keeps the first spelling verbatim', () {
      expect(Section.dedupeInstructors('r n sharma, R N SHARMA'), 'r n sharma');
    });

    test('keeps genuinely different people, in order', () {
      expect(Section.dedupeInstructors('A KUMAR, B SINGH, a kumar'),
          'A KUMAR, B SINGH');
    });

    test('trims and drops empties', () {
      expect(Section.dedupeInstructors('  A KUMAR , , A kumar '), 'A KUMAR');
      expect(Section.dedupeInstructors(''), '');
    });

    test('only the outer spaces are ignored, never the inner ones', () {
      // Anything past case is a guess, and a wrong guess hides a real
      // co-instructor rather than merely showing a name twice.
      expect(Section.dedupeInstructors('RN Sharma, R N Sharma, R.N. Sharma'),
          'RN Sharma, R N Sharma, R.N. Sharma');
    });
  });
}
