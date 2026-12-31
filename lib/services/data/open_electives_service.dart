import '../../models/course.dart';
import '../../utils/course_code.dart';
import '../ui/secure_logger.dart';
import 'branch_structure_service.dart';

/// Derives the Open Elective pool: offered courses outside the selected
/// branches' CDC, DEL and HUEL.
class OpenElectivesService {
  final BranchStructureService _branchService = BranchStructureService();

  Future<List<Course>> getOpenElectives(
    List<Course> availableCourses,
    List<String> branchCodes,
  ) async {
    try {
      final excludedCodes = <String>{};
      for (final branch in branchCodes) {
        if (branch.isEmpty) continue;
        excludedCodes.addAll(await _branchService.getCDCs(branch, null));
        excludedCodes.addAll(await _branchService.getDELs(branch));
        excludedCodes.addAll(await _branchService.getHUELs(branch));
      }

      final excluded = excludedCodes.map(normalizeCourseCode).toSet();
      final result = availableCourses
          .where((c) => !excluded.contains(normalizeCourseCode(c.courseCode)))
          .toList()
        ..sort((a, b) => a.courseCode.compareTo(b.courseCode));

      SecureLogger.debug(
          'OPEL', 'Found ${result.length} open electives of '
          '${availableCourses.length} offered for ${branchCodes.join(", ")}');
      return result;
    } catch (e) {
      SecureLogger.error('OPEL', 'Error in getOpenElectives', e);
      rethrow;
    }
  }
}
