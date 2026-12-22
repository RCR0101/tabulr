import '../../models/course.dart';
import '../../utils/branch_constants.dart' as constants;
import 'branch_structure_service.dart';

class DisciplineElectivesService {
  final BranchStructureService _branchService = BranchStructureService();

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

  Future<List<DisciplineElective>> getAllDisciplineElectives(
    String primaryBranch,
    String? secondaryBranch,
    List<Course> availableCourses,
  ) async {
    final electives = await getDisciplineElectives(primaryBranch);

    if (secondaryBranch != null && secondaryBranch.isNotEmpty) {
      electives.addAll(await getDisciplineElectives(secondaryBranch));
    }

    final availableCodes = availableCourses.map((c) => c.courseCode).toSet();

    final unique = <String, DisciplineElective>{};
    for (final e in electives) {
      if (availableCodes.contains(e.courseCode)) {
        unique[e.courseCode] = e;
      }
    }

    return unique.values.toList()..sort((a, b) => a.courseCode.compareTo(b.courseCode));
  }

  Future<List<DisciplineElective>> getFilteredDisciplineElectives(
    String primaryBranch,
    String? secondaryBranch,
    List<Course> availableCourses,
  ) async {
    return getAllDisciplineElectives(primaryBranch, secondaryBranch, availableCourses);
  }

  Course? getCourseDetails(String courseCode, List<Course> availableCourses) {
    try {
      return availableCourses.firstWhere((c) => c.courseCode == courseCode);
    } catch (_) {
      return null;
    }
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
