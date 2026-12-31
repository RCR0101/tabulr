import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/models/elective_requirements.dart';
import 'package:timetable_maker/services/core/elective_progress.dart';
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
    final discipline = ElectiveProgress(ElectivePool.discipline, none, single);
    expect(discipline.coursesLeft, 4);
    expect(discipline.unitsLeft, 12);
    const huels = DegreeAudit(requirements: [], clearedHuels: 3);
    final humanities = ElectiveProgress(ElectivePool.humanities, huels, single);
    expect(humanities.coursesLeft, 0);
    expect(humanities.unitsLeft, 8);
    expect(humanities.met, isFalse);
    const dual = ElectiveRequirement(
      huelUnitsMin: 8,
      huelCoursesMin: 3,
      delUnitsMin: 12,
      secondDelUnitsMin: 12,
      opelUnitsMin: 0,
      isDual: true,
    );
    final open = ElectiveProgress(ElectivePool.open, none, dual);
    expect(open.optional, isTrue);
    expect(open.fraction, isNull);
    expect(ElectiveProgress(ElectivePool.open, none, null).optional, isFalse);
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
