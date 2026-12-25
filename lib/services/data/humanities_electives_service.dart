import '../../models/course.dart';
import '../ui/secure_logger.dart';
import 'branch_structure_service.dart';

class HumanitiesElectivesService {
  HumanitiesElectivesService([BranchStructureService? branches])
    : _branchService = branches ?? BranchStructureService();

  final BranchStructureService _branchService;

  Future<List<Course>> getAllHumanitiesElectives(List<Course> availableCourses) async {
    try {
      final branches = await _branchService.getAvailableBranches();

      final huelCodes = <String>{};
      for (final branch in branches) {
        final huels = await _branchService.getHUELs(branch);
        huelCodes.addAll(huels);
      }

      SecureLogger.debug('HUEL', 'Found ${huelCodes.length} unique HUEL course codes');

      final result = availableCourses
          .where((c) => huelCodes.contains(c.courseCode))
          .toList();

      SecureLogger.debug('HUEL', 'Found ${result.length} available HUEL courses');
      return result;
    } catch (e) {
      SecureLogger.error('HUEL', 'Error in getAllHumanitiesElectives', e);
      rethrow;
    }
  }

  /// The running HUELs of one or both branches. The page works out clashes.
  Future<List<Course>> getHumanitiesElectives(
    String primaryBranch,
    String? secondaryBranch,
    List<Course> availableCourses,
  ) async {
    final codes = <String>{
      ...await _branchService.getHUELs(primaryBranch),
      if (secondaryBranch != null)
        ...await _branchService.getHUELs(secondaryBranch),
    };
    return availableCourses.where((c) => codes.contains(c.courseCode)).toList();
  }
}
