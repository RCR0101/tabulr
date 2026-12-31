import '../constants/app_constants.dart';
import '../utils/course_code.dart';
import 'cgpa_data.dart';

/// What the student has already completed, from their CGPA record. Often empty
/// (never filled in, signed out, unreadable); hide progress UI on [isEmpty].
class AcademicRecord {
  /// The attempt that decides each course's standing, letter-graded or not,
  /// keyed by [normalizeCode]. See [CGPAData.completionAttempts].
  final Map<String, CourseAttempt> attempts;
  final double cgpa;

  /// The full semester history is distinct from the attempt used for standing.
  /// Projected records can contain just the latter.
  final Map<String, SemesterData> semesters;

  const AcademicRecord({
    required this.attempts,
    required this.cgpa,
    this.semesters = const {},
  });

  factory AcademicRecord.fromData(CGPAData data) => AcademicRecord(
    semesters: data.semesters,
    attempts: {
      for (final e in data.completionAttempts().entries)
        normalizeCode(e.key): e.value,
    },
    cgpa: data.cgpa,
  );

  static const AcademicRecord empty = AcademicRecord(attempts: {}, cgpa: 0);

  /// Includes courses still awaiting a grade.
  bool get hasCourses =>
      attempts.isNotEmpty || semesters.values.any((s) => s.courses.isNotEmpty);

  bool get isEmpty => attempts.isEmpty;
  bool get isNotEmpty => attempts.isNotEmpty;

  /// Sources space course codes differently, so every lookup goes through this.
  /// See [normalizeCourseCode].
  static String normalizeCode(String code) => normalizeCourseCode(code);

  CourseAttempt? attemptFor(String code) => attempts[normalizeCode(code)];

  String? gradeFor(String code) => attemptFor(code)?.entry.grade;

  /// Cleared it. `E` is a letter grade but a failing one (clause 5.02), so it
  /// counts as attempted, not completed; NC and US likewise.
  bool hasPassed(String code) => gradeFor(code) != null && !hasFailed(code);

  /// Attempted and failed — worth showing differently from "not taken yet".
  bool hasFailed(String code) {
    final grade = gradeFor(code);
    return grade == GradeConstants.failingGrade ||
        GradeConstants.failingReports.contains(grade);
  }

  /// CGPA across just [codes], for a minor's 4.50 floor (clause 5.02(iv)). Null
  /// when none of them has been graded.
  double? cgpaAcross(Iterable<String> codes) {
    double points = 0;
    double credits = 0;
    for (final code in codes) {
      final entry = attemptFor(code)?.entry;
      // A GD or SA clears the course but carries no grade points.
      if (entry == null || !entry.countsTowardCgpa) continue;
      points += entry.totalGradePoints;
      credits += entry.credits;
    }
    if (credits <= 0) return null;
    return points / credits;
  }
}
