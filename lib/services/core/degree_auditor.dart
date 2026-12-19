import '../../models/academic_record.dart';
import '../../models/cdc_slot.dart';
import '../../models/cgpa_data.dart';
import '../../models/elective_requirements.dart';
import '../../utils/course_code.dart';

/// Where the student stands on one core (CDC) requirement.
enum CoreStatus {
  /// An option of the slot has been passed.
  cleared,

  /// Every option attempted so far was failed, and none passed — needs a retake.
  failed,

  /// Not attempted yet.
  pending,
}

/// One core requirement of the degree and the student's standing on it.
class CoreRequirement {
  final String semester; // e.g. '3-1'
  final CdcSlot slot; // choices intact
  final CoreStatus status;

  /// For a choice slot that's cleared, which option actually satisfied it.
  final String? clearedBy;

  const CoreRequirement({
    required this.semester,
    required this.slot,
    required this.status,
    this.clearedBy,
  });
}

/// One elective course the student has cleared, with its transcript details.
class ClearedElective {
  final String courseCode;
  final String courseTitle;
  final String semester;
  final String? grade;
  final double credits;

  /// Non-null when an extra elective overflowed from another pool (e.g. `'DEL'`
  /// counting as `'OPEL'` once the DEL requirement is met).
  final String? overflowFrom;

  const ClearedElective({
    required this.courseCode,
    required this.courseTitle,
    required this.semester,
    required this.grade,
    required this.credits,
    this.overflowFrom,
  });

  factory ClearedElective.fromAttempt(
    CourseAttempt attempt, {
    String? overflowFrom,
  }) => ClearedElective(
        courseCode: attempt.entry.courseCode,
        courseTitle: attempt.entry.courseTitle,
        semester: attempt.semester,
        grade: attempt.entry.grade,
        credits: attempt.entry.credits,
        overflowFrom: overflowFrom,
      );

  ClearedElective asOverflowFrom(String pool) => ClearedElective(
        courseCode: courseCode,
        courseTitle: courseTitle,
        semester: semester,
        grade: grade,
        credits: credits,
        overflowFrom: pool,
      );
}

/// A student's standing against their degree's core requirements, plus the
/// electives they've already cleared.
class DegreeAudit {
  final List<CoreRequirement> requirements; // semester order, then listed order
  final int clearedDels;
  final int clearedHuels;
  final int clearedOpels;
  final List<ClearedElective> delCourses;
  final List<ClearedElective> huelCourses;
  final List<ClearedElective> opelCourses;

  const DegreeAudit({
    required this.requirements,
    this.clearedDels = 0,
    this.clearedHuels = 0,
    this.clearedOpels = 0,
    this.delCourses = const [],
    this.huelCourses = const [],
    this.opelCourses = const [],
  });

  double get delUnitsCleared =>
      delCourses.fold(0, (sum, e) => sum + e.credits);
  double get huelUnitsCleared =>
      huelCourses.fold(0, (sum, e) => sum + e.credits);
  double get opelUnitsCleared =>
      opelCourses.fold(0, (sum, e) => sum + e.credits);

  Iterable<CoreRequirement> _where(CoreStatus s) =>
      requirements.where((r) => r.status == s);

  int get total => requirements.length;
  int get cleared => _where(CoreStatus.cleared).length;
  int get failed => _where(CoreStatus.failed).length;
  int get pending => _where(CoreStatus.pending).length;

  List<CoreRequirement> get failedRequirements => _where(CoreStatus.failed).toList();
  List<CoreRequirement> get pendingRequirements =>
      _where(CoreStatus.pending).toList();

  bool get coreComplete => total > 0 && cleared == total;
  double get fractionCleared => total == 0 ? 0 : cleared / total;

  /// Requirements grouped by semester, in the order semesters first appear.
  Map<String, List<CoreRequirement>> get bySemester {
    final out = <String, List<CoreRequirement>>{};
    for (final r in requirements) {
      (out[r.semester] ??= []).add(r);
    }
    return out;
  }
}

/// Diffs a transcript against a degree's core requirements — the P1 graduation
/// audit engine. Pure and offline: the screen fetches the branch data and record,
/// this decides the standing.
class DegreeAuditor {
  const DegreeAuditor._();

  /// Practice School and Thesis codes are separate graduation components, not
  /// open electives.
  static const Set<String> _nonElectiveCodes = {
    'BITSF221', // PS-I
    'BITSF412', // PS-II
    'BITSF421T', // Thesis
    'BITSF422T',
    'BITSF423T',
    'BITSF424T',
    'BITSF425T',
    'BITSF413',
    'BITSF414',
  };

  static DegreeAudit audit({
    required Map<String, List<CdcSlot>> cdcsBySemester,
    required AcademicRecord record,
    Iterable<String> dels = const [],
    Iterable<String> huels = const [],
    ElectiveRequirement? electiveReq,
  }) {
    final reqs = <CoreRequirement>[];
    final coreCodes = <String>{};
    for (final entry in cdcsBySemester.entries) {
      for (final slot in entry.value) {
        for (final opt in slot.options) {
          coreCodes.add(normalizeCourseCode(opt));
        }
        final passed = slot.options.where(record.hasPassed).toList();
        final CoreStatus status;
        String? clearedBy;
        if (passed.isNotEmpty) {
          status = CoreStatus.cleared;
          clearedBy = passed.first;
        } else if (slot.options.any(record.hasFailed)) {
          status = CoreStatus.failed;
        } else {
          status = CoreStatus.pending;
        }
        reqs.add(CoreRequirement(
          semester: entry.key,
          slot: slot,
          status: status,
          clearedBy: clearedBy,
        ));
      }
    }

    final delNorm = <String>{for (final c in dels) normalizeCourseCode(c)};
    final huelNorm = <String>{for (final c in huels) normalizeCourseCode(c)};
    final delCourses = <ClearedElective>[];
    final huelCourses = <ClearedElective>[];
    final opelCourses = <ClearedElective>[];
    final seenDel = <String>{};
    final seenHuel = <String>{};
    final seenOpel = <String>{};

    for (final entry in record.attempts.entries) {
      final norm = normalizeCourseCode(entry.key);
      if (!record.hasPassed(norm)) continue;
      if (coreCodes.contains(norm) || _nonElectiveCodes.contains(norm)) {
        continue;
      }
      final cleared = ClearedElective.fromAttempt(entry.value);
      if (delNorm.contains(norm)) {
        if (seenDel.add(norm)) delCourses.add(cleared);
      } else if (huelNorm.contains(norm)) {
        if (seenHuel.add(norm)) huelCourses.add(cleared);
      } else {
        if (seenOpel.add(norm)) opelCourses.add(cleared);
      }
    }

    int byCode(ClearedElective a, ClearedElective b) =>
        a.courseCode.compareTo(b.courseCode);
    int bySemesterThenCode(ClearedElective a, ClearedElective b) {
      final s = a.semester.compareTo(b.semester);
      return s != 0 ? s : byCode(a, b);
    }

    delCourses.sort(bySemesterThenCode);
    huelCourses.sort(byCode);

    // Extra DELs beyond the branch's requirement overflow into OPELs.
    var keptDels = delCourses;
    if (electiveReq != null) {
      final minUnits = electiveReq.totalDelUnitsMin;
      final minCourses = electiveReq.isDual ? null : electiveReq.delCoursesMin;
      final filled = <ClearedElective>[];
      double units = 0;
      for (final course in delCourses) {
        final metUnits = units >= minUnits;
        final metCourses = minCourses == null || filled.length >= minCourses;
        if (metUnits && metCourses) {
          opelCourses.add(course.asOverflowFrom('DEL'));
        } else {
          filled.add(course);
          units += course.credits;
        }
      }
      keptDels = filled;
    }

    keptDels.sort(byCode);
    opelCourses.sort(byCode);

    return DegreeAudit(
      requirements: reqs,
      clearedDels: keptDels.length,
      clearedHuels: huelCourses.length,
      clearedOpels: opelCourses.length,
      delCourses: keptDels,
      huelCourses: huelCourses,
      opelCourses: opelCourses,
    );
  }
}
