import '../../models/academic_record.dart';
import '../../models/cgpa_data.dart';
import '../../models/course_type.dart';
import '../../models/minor_programme.dart';
import '../../utils/course_code.dart';
import '../data/courses_master_service.dart';
import 'degree_audit_loader.dart';
import 'degree_auditor.dart';
import 'semester_load.dart';

/// A temporary grade book. An unspecified grade means a pass for coursework
/// only. Only explicit grade assumptions contribute to the projected CGPA.
class SemesterScenario {
  final AcademicRecord record;
  final DegreeAudit? degree;
  final double? cgpa;
  final List<SemesterLoad> loads;
  SemesterScenario._(this.record, this.degree, this.cgpa, this.loads);

  factory SemesterScenario({
    required List<List<String>> terms,
    required Map<String, CourseMasterEntry> courses,
    required AcademicRecord actual,
    LoadedDegreeAudit? audit,
    Map<String, String> grades = const {},
  }) {
    final attempts = {...actual.attempts};
    final loads = <SemesterLoad>[];
    final graded = <CourseEntry>[];
    var missingWeight = false;
    for (final (i, term) in terms.indexed) {
      loads.add(
        SemesterLoad.of(term.map((c) => courses[normalizeCourseCode(c)])),
      );
      for (final code in term) {
        final key = normalizeCourseCode(code);
        final course = courses[key];
        final previous = actual.attemptFor(code)?.entry;
        final assumed = grades[key];
        if (assumed == null && actual.hasPassed(code)) continue;
        final entry = CourseEntry(
          courseCode: code,
          courseTitle: course?.title ?? previous?.courseTitle ?? code,
          credits: course?.effectiveCredits ?? previous?.credits ?? 0,
          isInCreditHours:
              course?.isInCreditHours ?? previous?.isInCreditHours ?? false,
          grade: assumed ?? 'SA',
          courseType:
              course?.type == 'ATC'
                  ? CourseType.atc
                  : previous?.courseType ?? CourseType.normal,
        );
        if (assumed != null) {
          graded.add(entry);
          if (entry.credits <= 0) missingWeight = true;
        }
        attempts[key] = (
          semester: 'planned-${i.toString().padLeft(3, "0")}',
          entry: entry,
        );
      }
    }
    final book = CGPAData(
      semesters: {
        'record': SemesterData(
          semesterName: 'record',
          courses: actual.attempts.values.map((a) => a.entry).toList(),
        ),
        'scenario': SemesterData(semesterName: 'scenario', courses: graded),
      },
    );
    final weights =
        book
            .latestAttempts()
            .values
            .map((a) => a.entry.isInCreditHours)
            .toSet();
    final cgpa = missingWeight || weights.length != 1 ? null : book.cgpa;
    final projected = AcademicRecord(
      attempts: attempts,
      cgpa: cgpa ?? actual.cgpa,
    );
    return SemesterScenario._(
      projected,
      audit == null ? null : auditProjection(audit, projected, courses),
      cgpa,
      loads,
    );
  }

  /// Actual allocation after overflow rules, not just catalogue membership.
  Map<String, String> overlap(MinorProgramme minor) {
    final keys = {
      for (final group in minor.groups)
        for (final course in group.courses)
          for (final code in course.codes) normalizeCourseCode(code),
    };
    final d = degree;
    if (d == null) return {};
    return {
      for (final (pool, list) in [
        ('DEL', d.delCourses),
        ('HUEL', d.huelCourses),
        ('OPEL', d.opelCourses),
      ])
        for (final c in list)
          if (keys.contains(normalizeCourseCode(c.courseCode)))
            c.courseCode: pool,
    };
  }
}

DegreeAudit auditProjection(
  LoadedDegreeAudit data,
  AcademicRecord projected,
  Map<String, CourseMasterEntry> courses,
) {
  final cores = {
    for (final slots in data.cores.values)
      for (final slot in slots) ...slot.options.map(normalizeCourseCode),
  };
  final attempts = <String, CourseAttempt>{};
  for (final e in projected.attempts.entries) {
    final attempt = e.value;
    if (!attempt.semester.startsWith('planned-')) {
      attempts[e.key] = attempt;
    } else if (cores.contains(e.key) || courses.containsKey(e.key)) {
      // Contact hours cannot be added to elective unit targets.
      attempts[e.key] = (
        semester: attempt.semester,
        entry: attempt.entry.copyWith(
          credits: attempt.entry.isInCreditHours ? 0 : attempt.entry.credits,
        ),
      );
    }
  }
  return DegreeAuditor.audit(
    cdcsBySemester: data.cores,
    record: AcademicRecord(attempts: attempts, cgpa: projected.cgpa),
    dels: data.dels,
    huels: data.huels,
    electiveReq: data.electiveReq,
  );
}
