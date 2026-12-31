import '../../models/course.dart';
import '../../utils/course_code.dart';
import '../../utils/branch_constants.dart' as constants;
import 'branch_structure_service.dart';

class DisciplineElectivesService {
  DisciplineElectivesService([BranchStructureService? branches])
      : _branchService = branches ?? BranchStructureService();

  final BranchStructureService _branchService;

  Future<List<BranchInfo>> getAvailableBranches() async {
    final codes = await _branchService.getAvailableBranches();
    return codes
        .map((code) => BranchInfo(
              name: constants.branchCodeToName[code] ?? code,
              code: code,
            ))
        .toList();
  }

  Future<List<DisciplineElective>> getDisciplineElectives(String branchCode) async {
    final dels = await _branchService.getDELs(branchCode);
    final branchName = constants.branchCodeToName[branchCode] ?? branchCode;
    return dels
        .map((code) => DisciplineElective(
              courseCode: code,
              courseName: '',
              branchName: branchName,
            ))
        .toList();
  }

  /// Count unavailable DELs against both branches before filtering by term.
  Future<(List<Course>, int)> offeredDisciplineElectives(
    String primaryBranch,
    String? secondaryBranch,
    List<Course> availableCourses,
  ) async {
    final codes = <String>{
      ...await _branchService.getDELs(primaryBranch),
      if (secondaryBranch != null && secondaryBranch.isNotEmpty)
        ...await _branchService.getDELs(secondaryBranch),
    }.map(normalizeCourseCode).toSet();
    final offered = [
      for (final course in availableCourses)
        if (codes.remove(normalizeCourseCode(course.courseCode))) course,
    ]..sort((a, b) => a.courseCode.compareTo(b.courseCode));
    return (offered, codes.length);
  }
}

class BranchInfo {
  final String name;
  final String code;

  BranchInfo({required this.name, required this.code});

  @override
  String toString() => name;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BranchInfo && other.name == name && other.code == code;
  }

  @override
  int get hashCode => name.hashCode ^ code.hashCode;
}

class DisciplineElective {
  final String courseCode;
  final String courseName;
  final String branchName;

  DisciplineElective({
    required this.courseCode,
    required this.courseName,
    required this.branchName,
  });

  @override
  String toString() => '$courseCode - $courseName';
}
