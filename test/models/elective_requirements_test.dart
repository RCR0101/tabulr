import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/elective_requirements.dart';

void main() {
  test('single-degree Bulletin 2025-26 elective targets match published charts', () {
    final cs = electiveRequirementFor(primaryBranch: 'A7')!;
    expect(cs.huelUnitsMin, 8);
    expect(cs.huelCoursesMin, 3);
    expect(cs.delUnitsMin, 12);
    expect(cs.delCoursesMin, 4);
    expect(cs.opelUnitsMin, 15);
    expect(cs.opelCoursesMin, 5);
    expect(cs.isDual, isFalse);

    final eco = electiveRequirementFor(primaryBranch: 'B3')!;
    expect(eco.delUnitsMin, 18);
    expect(eco.delCoursesMin, 6);

    final chem = electiveRequirementFor(primaryBranch: 'A1')!;
    expect(chem.delUnitsMin, 15);
    expect(chem.delCoursesMin, 5);

    final sns = electiveRequirementFor(primaryBranch: 'B7')!;
    expect(sns.delUnitsMin, 15);
    expect(sns.delCoursesMin, 4);
  });

  test('dual-degree lookups are order-independent and carry no extra OPELs', () {
    final a = electiveRequirementFor(primaryBranch: 'B1', secondaryBranch: 'A7')!;
    final b = electiveRequirementFor(primaryBranch: 'A7', secondaryBranch: 'B1')!;
    expect(a.isDual, isTrue);
    expect(a.huelUnitsMin, 8);
    expect(a.delUnitsMin, 15);
    expect(a.secondDelUnitsMin, 12);
    expect(a.opelUnitsMin, 0);
    expect(b.delUnitsMin, a.delUnitsMin);
    expect(b.secondDelUnitsMin, a.secondDelUnitsMin);

    final mathMnc = electiveRequirementFor(primaryBranch: 'B4', secondaryBranch: 'AD')!;
    expect(mathMnc.delUnitsMin, 15);
    expect(mathMnc.secondDelUnitsMin, 24);
  });

  test('2026+ batches return null because Bulletin 2025-26 targets differ', () {
    expect(electiveRequirementFor(primaryBranch: 'A7', batch: 2026), isNull);
    expect(electiveRequirementFor(primaryBranch: 'A7', batch: 2025), isNotNull);
    expect(electiveRequirementFor(primaryBranch: 'A7', batch: 2024), isNotNull);
  });
}
