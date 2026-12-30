import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/prerequisite.dart';
import 'package:timetable_maker/models/minor_programme.dart';
import 'package:timetable_maker/models/minor_progress.dart';
import 'package:timetable_maker/services/core/degree_auditor.dart';
import 'package:timetable_maker/services/core/semester_forecast.dart';
import 'package:timetable_maker/services/core/semester_scenario.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import '../models/academic_record_test.dart' show recordOf;

void main() {
  final actual = recordOf({
    'CS F211': (grade: 'C', credits: 3),
    'MATH F111': (grade: 'B', credits: 3),
  });
  final courses = {
    for (final key in ['CSF211', 'CSF212', 'CSF213'])
      key: CourseMasterEntry(
        courseCode: key,
        title: key,
        credits: 3,
        type: 'Normal',
      ),
  };
  test(
    'a repeat supersedes its earlier letter grade only inside the preview',
    () {
      final result = SemesterScenario(
        terms: [
          ['CS F211', 'CS F212'],
        ],
        courses: courses,
        actual: actual,
        grades: {'CSF211': 'A'},
      );
      expect(result.cgpa, 9);
      expect(result.record.hasPassed('CS F212'), isTrue);
      expect(actual.gradeFor('CS F211'), 'C');
      expect(actual.hasPassed('CS F212'), isFalse);
    },
  );
  for (final grade in ['E', 'NC', 'US']) {
    test('a repeat with $grade blocks dependent courses in later terms', () {
    final warnings = forecastRequirements(
      terms: [
        ['CS F211'],
        ['CS F212'],
      ],
      record: actual,
      grades: {'CSF211': grade},
      prerequisites: [
        CoursePrerequisites(
          courseCode: 'CS F212',
          hasPrerequisites: true,
          groups: [
            PrerequisiteGroup([
              Prerequisite(courseCode: 'CS F211', type: 'pre'),
            ]),
          ],
        ),
      ],
    );
    expect(warnings['CS F212'], isNotEmpty);
    });
  }
  test(
    'elective overlap respects actual allocation and missing minor cores',
    () {
      const minor = MinorProgramme(
        id: 'm',
        name: 'Test',
        minCourses: 2,
        groups: [
          MinorCourseGroup(
            name: 'Core',
            required: 1,
            courses: [MinorCourse(code: 'CS F211')],
          ),
          MinorCourseGroup(
            name: 'Choice',
            courses: [
              MinorCourse(code: 'CS F212'),
              MinorCourse(code: 'CS F213'),
            ],
          ),
        ],
      );
      final result = SemesterScenario(
        terms: [
          ['CS F212', 'CS F213'],
        ],
        courses: courses,
        actual: AcademicRecord.empty,
        audit: (
          primaryBranch: 'A7',
          secondaryBranch: null,
          batch: 2024,
          record: AcademicRecord.empty,
          cores: {},
          audit: const DegreeAudit(requirements: []),
          dels: {'CS F212'},
          huels: {},
          electiveReq: null,
        ),
      );
      expect(result.overlap(minor), {'CS F212': 'DEL', 'CS F213': 'OPEL'});
      expect(MinorProgress.of(minor, result.record).countedCourses, 1);
    },
  );
}
