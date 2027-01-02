import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/services/data/branch_structure_service.dart';
import 'package:timetable_maker/services/data/student_batch.dart';
import 'package:timetable_maker/widgets/timetable/week_tools.dart';

import '../helpers/test_data.dart';

/// A choice is one course to the student, but both count as core to elective
/// pools and clash filters.
void main() {
  final structure = BranchStructure.fromMap({
    'branch_code': 'A7',
    'cdcs': {
      '3-1': ['CS F301', 'CS F211|CS F213', ''],
    },
    'dels': <String>[],
    'huels': <String>[],
  });

  test('cdcsForSemester flattens a choice into every alternative', () {
    expect(structure.cdcsForSemester('3-1'),
        ['CS F301', 'CS F211', 'CS F213']);
  });

  test('an unknown semester is empty, not an error', () {
    expect(structure.cdcsForSemester('9-9'), isEmpty);
  });

  group('a batch takes its own curriculum', () {
    final branch = BranchStructure.fromMap({
      'branch_code': 'A7',
      'cdcs': {
        '1-1': ['MATH U101'],
        '2-1': ['CS F213'],
      },
      'by_batch': {
        '2024': {
          '1-1': ['MATH F111'],
        },
        '2025': {
          '1-1': ['MATH F101|BITS F113'],
        },
        '2026': {'2-1': []},
      },
    });

    test('with only the semesters that differ replaced', () {
      List<String> at(int? batch, String semester) =>
          branch.forStudent(batch: batch).cdcsForSemester(semester);
      expect([at(2019, '1-1'), at(2024, '1-1'), at(2019, '2-1')],
          [['MATH F111'], ['MATH F111'], ['CS F213']]);
      expect(at(2025, '1-1'), ['MATH F101', 'BITS F113']);
      expect([at(2026, '1-1'), at(2030, '1-1'), at(2030, '2-1')],
          [['MATH U101'], ['MATH U101'], isEmpty]);
      expect(at(null, '1-1'), ['MATH U101']);
    });

    test('and elective pools leave out every batch\'s cores', () {
      expect(branch.everyCdc.toSet(),
          {'MATH U101', 'CS F213', 'MATH F111', 'MATH F101', 'BITS F113'});
    });

    test('the year comes from a BITS id, email or campus ID', () {
      expect(batchFromId('f20230001H'), 2023);
      expect(batchFromId('f20260999@goa.bits-pilani.ac.in'), 2026);
      expect(batchFromId('2022A7PS0123H'), 2022);
      for (final other in [null, '', 'ext_2023abc', 'someone@gmail.com']) {
        expect(batchFromId(other), isNull);
      }
    });
  });

  group('a campus can run a semester its own way', () {
    final branch = BranchStructure.fromMap({
      'branch_code': 'A5',
      'cdcs': {'2-1': ['PHA F242'], '2-2': ['PHA F215']},
      'by_batch': {'2026': {'2-2': []}},
      'by_campus': {'hyderabad': {'2-1': ['PHA F215'], '2-2': ['PHA F242|PHA F999']}},
    });
    List<String> at(String? campus, String semester, {int? batch}) =>
        branch.forStudent(batch: batch, campus: campus).cdcsForSemester(semester);

    test('without changing the others', () {
      expect([at('hyderabad', '2-1'), at('pilani', '2-1'), at(null, '2-1')],
          [['PHA F215'], ['PHA F242'], ['PHA F242']]);
      expect(at('hyderabad', '2-2', batch: 2025), ['PHA F242', 'PHA F999']);
    });
    test('but not before a batch has the semester at all', () {
      expect(at('hyderabad', '2-2', batch: 2026), isEmpty);
      expect(at('hyderabad', '2-1', batch: 2026), ['PHA F215']);
    });
    test('and its courses still count as core for the branch', () {
      expect(branch.everyCdc, contains('PHA F999'));
    });
  });

  group('the hour picker counts one semester as compulsory', () {
    late List<String> on;
    Future<({Set<String> cdcs, Set<String> every, String? semester})> ask({String? own, String? picked}) async {
      final groups = await hourGroupsFor(['A7'], own: own, picked: picked,
          courses: [for (final code in on) makeCourse(courseCode: code)]);
      return (cdcs: groups.cdcs, every: groups.pools.cdcs, semester: groups.semester);
    }

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      on = ['CS F211', 'CS F301', 'ME F212'];
      final db = FakeFirebaseFirestore();
      final branches = db.collection('reference').doc('branches').collection('data');
      await branches.doc('_metadata').set({'branches': ['A7'], 'lastUpdated': '2026-12-28T00:00:00Z'});
      await branches.doc('A7').set({'branch_code': 'A7', 'cdcs': {
        '2-1': ['CS F211'], '2-2': ['CS F212'], '3-1': ['CS F301'], '3-2': ['CS F303'],
      }});
      BranchStructureService()..clearCache()..firestoreForTest = db;
    });
    tearDown(() => BranchStructureService()..clearCache()..firestoreForTest = null);

    test('a dual degree takes a course both halves ask for once', () async {
      final branches = BranchStructureService().firestoreForTest!.collection('reference').doc('branches').collection('data');
      await branches.doc('B3').set({'branch_code': 'B3', 'cdcs': {'2-1': ['MATH F211', 'ECON F211'], '2-2': ['BITS F225']}});
      await branches.doc('A7').set({'branch_code': 'A7', 'cdcs': {
        '2-1': ['MATH F211', 'ECON F211|MGTS F211', 'CS F222'], '2-2': ['BITS F225', 'CS F211'],
      }});
      BranchStructureService().clearCache();
      expect(await BranchStructureService().getMergedCDCs('B3', 'A7'), {
        '2-1': ['MATH F211', 'ECON F211'], '2-2': ['BITS F225'], '3-1': ['CS F222'], '3-2': ['CS F211'],
      });
    });
    test('the one in Profile', () async {
      final now = await ask(own: '2-1');
      expect(now.cdcs, {'CS F211'});
      expect(now.every, containsAll(['CS F211', 'CS F301']), reason: 'so 3-1 is not an open elective');
    });
    test('the running half of that year, when Profile is a term behind', () async {
      expect((await ask(own: '3-2')).semester, '3-1');
    });
    test('the one picked, over Profile', () async {
      expect((await ask(own: '2-1', picked: '3-1')).cdcs, {'CS F301'});
    });
    test('every semester, when none is known', () async {
      final any = await ask();
      expect(any.semester, isNull);
      expect(any.cdcs, any.every);
    });
  });
}
