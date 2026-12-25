import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/data/branch_structure_service.dart';
import 'package:timetable_maker/services/data/humanities_electives_service.dart';

class _Branches extends Mock implements BranchStructureService {
  @override
  Future<List<String>> getHUELs(String branchCode) async =>
      branchCode == 'A7' ? ['HSS F101'] : ['HSS F102'];
}

void main() {
  test('every running HUEL is listed, whatever it clashes with', () async {
    Course course(String code) => Course(
      courseCode: code,
      courseTitle: code,
      lectureCredits: 3,
      practicalCredits: 0,
      totalCredits: 3,
      sections: const [],
    );
    final service = HumanitiesElectivesService(_Branches());
    final running = [course('HSS F101'), course('HSS F102'), course('CS F111')];
    Future<List<String>> codes(String? second) async => [
      for (final c in await service.getHumanitiesElectives('A7', second, running))
        c.courseCode,
    ];
    expect(await codes(null), ['HSS F101']);
    expect(await codes('B3'), ['HSS F101', 'HSS F102']);
  });
}
