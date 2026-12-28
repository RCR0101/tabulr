import 'package:timetable_maker/models/course_history.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/cdc_slot.dart';
import 'package:timetable_maker/models/prerequisite.dart';
import 'package:timetable_maker/services/core/semester_forecast.dart';
import 'package:timetable_maker/services/core/degree_auditor.dart';
import 'package:timetable_maker/services/core/degree_audit_loader.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/core/semester_plan.dart';

void main() {
  test('batch labels cross academic years and retain the actual join year', () {
    final start = SemesterPlan.firstTerm(
      '2026-2027_sem2',
      2023,
      DateTime(2020),
    );
    final plan = SemesterPlan('semesters', 'Main', start);
    expect(plan.label(0, 2023), 'Y4 · Sem 2 · 2026–27');
    expect(plan.label(1, 2023), 'Y5 · Sem 1 · 2027–28');
    expect(plan.number(0, 2023), 8);
    expect(plan.label(1, null), 'Sem 1 · 2027–28');
    expect(SemesterPlan.firstTerm('2026-27-1', 2027, DateTime(2020)), 4054);
    expect(SemesterPlan.decode([plan.encoded], 4058).first.start, start);
  });
  test(
    'existing plans preserve empty semesters and detect alternative codes',
    () {
      final rows = ['CS F211|MATH F211', '', 'BITS F464'];
      final terms = SemesterPlan.unpack(rows);
      expect(SemesterPlan.position(terms, ['BITS F123', 'bitsf464']), 2);
      expect(SemesterPlan.pack(terms), rows);
    },
  );

  test(
    'dependency paths include indirect courses, terminate on cycles and ignore unplanned options',
    () {
      CoursePrerequisites needs(String code, String other) =>
          CoursePrerequisites(
            courseCode: code,
            hasPrerequisites: true,
            groups: [
              PrerequisiteGroup([Prerequisite(courseCode: other, type: 'pre')]),
            ],
          );
      final links = PlanLinks(
        [needs('B', 'A'), needs('C', 'B'), needs('D', 'A'), needs('B', 'C')],
        ['a', 'B', 'C'],
      );
      expect(links.after('a'), {'B', 'C'});
      expect(links.before('C'), {'A', 'B'});
      expect(links.after('D'), isEmpty);
    },
  );

  test('forecasts use matching halves only and suppress sparse estimates', () {
    final timeline = CourseTimeline(
      courseCode: 'CS F211',
      offerings: [
        for (final id in ['2024-25-1', '2025-26-1'])
          CourseOffering(term: id, instructors: [], inCharge: [], sections: 1),
      ],
    );
    final history = CourseHistory(
      terms: ['2024-25-1', '2024-25-2', '2025-26-1'],
      courses: [timeline],
      instructors: [],
    );
    final forecast = OfferingForecast(history);
    expect(
      forecast.estimate('csf211', 1),
      'Likely · ran in 2 of 2 Sem 1 terms',
    );
    expect(forecast.estimate('CS F211', 2), isNull);
    expect(forecast.estimate('CS F111', 1), isNull);
    expect(curriculumIndex('3-2', 2024, 4052), 1);
    expect(curriculumIndex('2-2', null, 4052), isNull);
  });

  test('projected core choices and electives never write into the record', () {
    const cores = {
      '2-1': [
        CdcSlot(['CS F211', 'CS F213']),
      ],
    };
    final LoadedDegreeAudit data = (
      primaryBranch: 'A7',
      secondaryBranch: null,
      batch: 2025,
      record: AcademicRecord.empty,
      cores: cores,
      audit: DegreeAuditor.audit(
        cdcsBySemester: cores,
        record: AcademicRecord.empty,
      ),
      dels: {'CS F415'},
      huels: <String>{},
      electiveReq: null,
    );
    final projected = projectCoursework(
      data,
      [
        ['CS F213', 'CS F415', 'UNKNOWN'],
        ['CSF415'],
      ],
      {
        'CSF415': CourseMasterEntry(
          courseCode: 'CS F415',
          title: 'Mining',
          credits: 3,
          type: 'Normal',
        ),
      },
    );
    expect(projected.cleared, 1);
    expect(projected.delUnitsCleared, 3);
    expect(projected.clearedOpels, 0);
    expect(data.record.isEmpty, isTrue);
    expect(data.audit.cleared, 0);
  });
}
