import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/data/branch_structure_service.dart';
import 'package:timetable_maker/services/data/student_batch.dart';

/// The two readings of a branch's CDC list have to disagree on purpose: a
/// choice is *one* course to the student and *both* courses to anything asking
/// "is this core?" — an elective pool must not offer either alternative, and a
/// clash filter cannot know which one gets taken.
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

  test('slotsForSemester keeps a choice as one requirement', () {
    final slots = structure.slotsForSemester('3-1');
    expect(slots.length, 2);
    expect(slots[0].isChoice, isFalse);
    expect(slots[1].isChoice, isTrue);
    expect(slots[1].options, ['CS F211', 'CS F213']);
  });

  test('an unknown semester is empty, not an error', () {
    expect(structure.cdcsForSemester('9-9'), isEmpty);
    expect(structure.slotsForSemester('9-9'), isEmpty);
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
          branch.forBatch(batch).cdcsForSemester(semester);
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
}
