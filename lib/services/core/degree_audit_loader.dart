import '../../models/academic_record.dart';
import '../../models/cdc_slot.dart';
import '../../models/elective_pool.dart';
import '../../models/elective_requirements.dart';
import '../../utils/course_code.dart';
import '../data/academic_record_service.dart';
import '../data/branch_structure_service.dart';
import '../data/profile_service.dart';
import '../data/student_batch.dart';
import 'degree_auditor.dart';

typedef LoadedDegreeAudit = ({
  String primaryBranch,
  String? secondaryBranch,
  int? batch,
  AcademicRecord record,
  Map<String, List<CdcSlot>> cores,
  Set<String> dels,
  Set<String> huels,
  DegreeAudit audit,
  ElectiveRequirement? electiveReq,
});

/// The signed-in student's record against their degree, or null when their
/// profile names no branch. Throws when either can't be read.
Future<LoadedDegreeAudit?> loadDegreeAudit() async {
  final profile = await ProfileService().loadOrThrow();
  final primary = profile.primaryBranch;
  if (primary == null || primary.isEmpty) return null;
  final batch = clampedStudentBatch();
  final secondary =
      (profile.secondaryBranch?.isEmpty ?? true)
          ? null
          : profile.secondaryBranch;

  final record = await AcademicRecordService().load(orThrow: true);
  final service = BranchStructureService();
  final cores = await service.coreSlotsBySemester(
    primary,
    secondaryBranch: secondary,
    batch: batch,
  );
  Set<String> dedupeNormalized(Iterable<String> codes) {
    final seen = <String>{};
    return {
      for (final code in codes)
        if (seen.add(normalizeCourseCode(code))) code,
    };
  }

  final dels = dedupeNormalized([
    ...await service.getDELs(primary),
    if (secondary != null) ...await service.getDELs(secondary),
  ]);
  final huels = dedupeNormalized([
    ...await service.getHUELs(primary),
    if (secondary != null) ...await service.getHUELs(secondary),
  ]);
  final electiveReq = electiveRequirementFor(
    primaryBranch: primary,
    secondaryBranch: secondary,
    batch: batch,
  );
  return (
    primaryBranch: primary,
    secondaryBranch: secondary,
    batch: batch,
    record: record,
    cores: cores,
    dels: dels,
    huels: huels,
    audit: DegreeAuditor.audit(
      cdcsBySemester: cores,
      record: record,
      dels: dels,
      huels: huels,
      electiveReq: electiveReq,
    ),
    electiveReq: electiveReq,
  );
}

/// What is left of one elective pool, in the words the Electives page shows.
String electivesLeft(ElectivePool pool, DegreeAudit audit, ElectiveRequirement req) {
  final (double unitsDone, int coursesDone, int unitsMin, int? coursesMin) =
      switch (pool) {
        ElectivePool.discipline => (
          audit.delUnitsCleared,
          audit.clearedDels,
          req.totalDelUnitsMin,
          req.delCoursesMin,
        ),
        ElectivePool.humanities => (
          audit.huelUnitsCleared,
          audit.clearedHuels,
          req.huelUnitsMin,
          req.huelCoursesMin,
        ),
        ElectivePool.open => (
          audit.opelUnitsCleared,
          audit.clearedOpels,
          req.opelUnitsMin,
          req.opelCoursesMin,
        ),
      };
  if (unitsMin == 0) return 'Your degree needs no extra ones of these.';
  final units = (unitsMin - unitsDone).clamp(0, double.infinity).ceil();
  final courses = ((coursesMin ?? 0) - coursesDone).clamp(0, 99);
  if (units == 0 && courses == 0) {
    return 'You have cleared all of these your degree needs.';
  }
  final parts = [
    if (courses > 0) 'at least $courses more course${courses == 1 ? '' : 's'}',
    if (units > 0) '$units more unit${units == 1 ? '' : 's'}',
  ];
  return 'Your degree still needs ${parts.join(' and ')} of these.';
}
