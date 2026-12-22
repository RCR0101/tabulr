import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/models/elective_requirements.dart';
import 'package:timetable_maker/services/core/degree_audit_loader.dart';
import 'package:timetable_maker/services/core/degree_auditor.dart';
import 'package:timetable_maker/utils/calendar_period.dart';

void main() {
  const single = ElectiveRequirement(
    huelUnitsMin: 8,
    huelCoursesMin: 3,
    delUnitsMin: 12,
    delCoursesMin: 4,
    opelUnitsMin: 15,
    opelCoursesMin: 5,
  );

  test('says what is left, and when nothing is', () {
    const none = DegreeAudit(requirements: []);
    expect(
      electivesLeft(ElectivePool.discipline, none, single),
      'Your degree still needs at least 4 more courses and 12 more units of these.',
    );
    // Three courses done but too few units still leaves something to take.
    const huels = DegreeAudit(requirements: [], clearedHuels: 3);
    expect(
      electivesLeft(ElectivePool.humanities, huels, single),
      'Your degree still needs 8 more units of these.',
    );
    const dual = ElectiveRequirement(
      huelUnitsMin: 8,
      huelCoursesMin: 3,
      delUnitsMin: 12,
      secondDelUnitsMin: 12,
      opelUnitsMin: 0,
      isDual: true,
    );
    expect(
      electivesLeft(ElectivePool.open, none, dual),
      'Your degree needs no extra ones of these.',
    );
  });

  test('old cancelled weeks are dropped, junk too', () {
    expect(
      keepRecentCancellations([
        '2026-08-03:class-M-2',
        '2026-01-05:class-M-2',
        'junk',
      ], DateTime(2026, 8, 20)),
      ['2026-08-03:class-M-2'],
    );
  });
}
