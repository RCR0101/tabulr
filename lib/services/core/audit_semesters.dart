import '../../constants/app_constants.dart';
import '../../models/academic_record.dart';
import '../../models/cgpa_data.dart';
import '../../utils/course_code.dart';
import 'degree_auditor.dart';
import '../../models/audit_group.dart';

/// One semester row. An unfilled core has no transcript entry, and a
/// non-core or earlier attempt has no requirement to plan.
class AuditCourse {
  const AuditCourse({this.entry, this.core, this.category})
    : assert(entry != null || core != null);

  final CourseEntry? entry;
  final CoreRequirement? core;
  final String? category;

  /// Semester results describe that attempt. Degree progress still uses
  /// the single deciding attempt in AcademicRecord.
  bool get cleared {
    final course = entry;
    if (course == null) return core!.status == CoreStatus.cleared;
    return GradeConstants.clearingReports.contains(course.grade) ||
        (course.countsTowardCgpa &&
            course.grade != GradeConstants.failingGrade);
  }

  /// The one filter it is under, so that the filters add up to all of them.
  AuditGroup get group => cleared
      ? AuditGroup.cleared
      : switch (core?.status) {
          CoreStatus.failed => AuditGroup.retake,
          CoreStatus.pending => AuditGroup.todo,
          _ =>
            (entry?.grade ?? '').isEmpty
                ? AuditGroup.todo
                : AuditGroup.notPassed,
        };
}

/// Place courses in the semesters in which they were actually taken. Only
/// outstanding slots without a recorded attempt need a curriculum row.
Map<String, List<AuditCourse>> auditSemesters(
  DegreeAudit audit,
  AcademicRecord record,
) {
  final categories = {
    for (final r in audit.requirements)
      for (final code in r.slot.options) normalizeCourseCode(code): 'CDC',
    for (final c in audit.delCourses) normalizeCourseCode(c.courseCode): 'DEL',
    for (final c in audit.huelCourses)
      normalizeCourseCode(c.courseCode): 'HUEL',
    // Without a core list, the audit's catch-all pool also contains CDCs.
    if (audit.total > 0)
      for (final c in audit.opelCourses)
        normalizeCourseCode(c.courseCode): 'OPEL',
  };
  final terms = record.semesters.keys.toList()..sort(SemesterConstants.compare);
  final history = <(String, String), CourseEntry>{
    if (terms.isEmpty)
      for (final a in record.attempts.values)
        (a.semester, normalizeCourseCode(a.entry.courseCode)): a.entry
    else
      for (final term in terms)
        for (final c in record.semesters[term]!.courses)
          (term, normalizeCourseCode(c.courseCode)): c,
  };
  final latest = {for (final key in history.keys) key.$2: key.$1};
  final result = <String, List<AuditCourse>>{};
  void add(String term, AuditCourse row) => (result[term] ??= []).add(row);

  for (final r in audit.requirements) {
    final code = switch (r.status) {
      CoreStatus.cleared => r.clearedBy,
      CoreStatus.failed => r.slot.options.where(record.hasFailed).firstOrNull,
      CoreStatus.pending =>
        r.slot.options
            .where((c) => latest.containsKey(normalizeCourseCode(c)))
            .firstOrNull,
    };
    final key = normalizeCourseCode(code ?? '');
    final term = record.attempts[key]?.semester ?? latest[key];
    final course = term == null ? null : history.remove((term, key));
    add(
      course == null ? r.semester : term!,
      AuditCourse(core: r, entry: course),
    );
  }
  for (final e in history.entries) {
    add(e.key.$1, AuditCourse(entry: e.value, category: categories[e.key.$2]));
  }
  final ordered = result.keys.toList()..sort(SemesterConstants.compare);
  return {for (final term in ordered) term: result[term]!};
}
