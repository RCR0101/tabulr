import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/audit_group.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/cdc_slot.dart';
import 'package:timetable_maker/models/cgpa_data.dart';
import 'package:timetable_maker/models/course_type.dart';
import 'package:timetable_maker/screens/degree_audit_screen.dart';
import 'package:timetable_maker/services/core/audit_semesters.dart';
import 'package:timetable_maker/services/core/degree_auditor.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/audit_course_row.dart';
import '../helpers/preview_harness.dart';

CourseEntry course(
  String code,
  String title,
  String? grade, {
  double units = 3,
}) => CourseEntry(
  courseCode: code,
  courseTitle: title,
  credits: units,
  grade: grade,
  courseType: grade == 'GD' ? CourseType.atc : CourseType.normal,
);

void main() {
  setUpAll(loadPreviewFont);
  final record = AcademicRecord.fromData(
    CGPAData(
      semesters: {
        '3-1': SemesterData(
          semesterName: '3-1',
          courses: [
            course('CS F429', 'Natural Language Processing', 'B'),
            course('CS F320', 'Foundations of Data Science', 'B-'),
            course('CS F303', 'Computer Networks', 'E'),
            course('BIO F313', 'Animal Physiology', null),
          ],
        ),
        'ST 1': SemesterData(
          semesterName: 'ST 1',
          courses: [course('BITS F221', 'Practice School I', 'GD', units: 5)],
        ),
        '2-2': SemesterData(
          semesterName: '2-2',
          courses: [
            course('CSF211', 'Data Structures and Algorithms', 'A'),
            course('BITS F386', 'Quantum Info & Computing', 'A'),
            course('HSS F222', 'Linguistics', 'B', units: 2.5),
            course('ECON F311', 'International Economics', 'B'),
            course('CS F320', 'Foundations of Data Science', 'NC'),
          ],
        ),
      },
    ),
  );
  final audit = DegreeAuditor.audit(
    cdcsBySemester: {
      '2-1': CdcSlot.parseAll(['CS F211|CS F212']),
      '3-1': CdcSlot.parseAll(['CS F303', 'CS F363']),
    },
    record: record,
    dels: ['CS F320', 'CS F429', 'BITS F386'],
    huels: ['HSS F222'],
  );

  test(
    'semester history is separate from core progress and elective credit',
    () {
      final terms = auditSemesters(audit, record);
      expect(terms.keys, ['2-2', 'ST 1', '3-1']);
      expect(terms['2-2']!.length, 5);
      expect(terms['2-2']!.where((row) => row.cleared).length, 4);
      expect(terms['ST 1']!.single.cleared, isTrue);
      expect(terms['3-1']!.where((row) => row.cleared).length, 2);
      expect(audit.total, 3);
      expect(audit.cleared, 1);
      expect(audit.clearedDels, 3);
      expect(audit.clearedOpels, 1);
      expect(audit.clearedHuels, 1);
      expect(audit.bySemester['2-1']!.single.clearedBy, 'CS F211');
    },
  );

  test('missing core list preserves courses without assuming open credit', () {
    final noChart = DegreeAuditor.audit(cdcsBySemester: {}, record: record);
    final courses = auditSemesters(
      noChart,
      record,
    ).values.expand((rows) => rows);
    expect(courses, hasLength(10));
    expect(courses.where((course) => course.category != null), isEmpty);
  });

  test('an NC earns no units, in a core course or an elective', () {
    final failed = AcademicRecord.fromData(CGPAData(semesters: {
      '2-1': SemesterData(semesterName: '2-1', courses: [
        for (final code in ['CS F211', 'CS F320', 'HSS F222', 'ECON F311'])
          course(code, '', 'NC'),
      ]),
    }));
    final none = DegreeAuditor.audit(
      cdcsBySemester: {'2-1': CdcSlot.parseAll(['CS F211'])},
      record: failed,
      dels: ['CS F320'],
      huels: ['HSS F222'],
    );
    expect(none.cleared, 0);
    expect(none.delUnitsCleared + none.huelUnitsCleared + none.opelUnitsCleared, 0);
    expect(failed.semesters['2-1']!.totalCredits, 0);
  });

  test('a pending core already on the transcript is listed once', () {
    final pending = DegreeAuditor.audit(
      cdcsBySemester: {
        '3-2': CdcSlot.parseAll(['BIO F313|BIO F314']),
      },
      record: record,
    );
    final terms = auditSemesters(pending, record);
    expect(terms.containsKey('3-2'), isFalse);
    final row = terms['3-1']!.singleWhere(
      (row) => row.group == AuditGroup.todo,
    );
    expect(row.entry?.courseCode, 'BIO F313');
    expect(row.cleared, isFalse);
  });

  test('every course is under one filter, a failed elective too', () {
    AuditCourse taken(String? grade) => AuditCourse(
      entry: CourseEntry(courseCode: 'CHE F421', courseTitle: '', credits: 3, courseType: CourseType.normal, grade: grade),
    );
    expect(taken('A').group, AuditGroup.cleared);
    expect(taken('NC').group, AuditGroup.notPassed);
    expect(taken(null).group, AuditGroup.todo);
  });

  for (final (device, width, scale) in [
    ('phone', 390.0, 1.0),
    ('large', 320.0, 1.35),
    ('desktop', 1120.0, 1.0),
  ]) {
    testWidgets('All, Cleared and expanded electives on $device', (t) async {
      usePreviewSurface(t, Size(width * 2, 1688));
      await t.pumpWidget(
        RepaintBoundary(
          key: const ValueKey('screen'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme:
                device == 'desktop'
                    ? ThemeService().getLightThemeData(AppTheme.tabulr)
                    : ThemeService().getDarkThemeData(AppTheme.tabulr),
            builder:
                (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
            home: Scaffold(body: DegreeAuditView(audit: audit, record: record)),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> press(String label) async {
        await t.ensureVisible(find.text(label));
        await t.pumpAndSettle();
        await t.tap(find.text(label));
        await t.pumpAndSettle();
      }

      Future<void> preview(String name, String label) async {
        if (Platform.environment['PREVIEW'] == null) return;
        await Scrollable.ensureVisible(
          t.element(find.text(label).first),
          alignment: 0.04,
        );
        await t.pumpAndSettle();
        await capturePreview(
          t,
          'degree_${device}_$name',
          boundaryFinder: find.byKey(const ValueKey('screen')),
        );
      }

      expect(find.text('All · 11'), findsOneWidget);
      expect(find.text('Cleared · 7'), findsOneWidget);
      expect(find.text('1 of 3 core courses cleared'), findsOneWidget);
      expect(find.text('CS F320'), findsNWidgets(2));
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('2.5 U'), findsOneWidget);
      expect(find.text('HUEL'), findsOneWidget);
      expect(find.text('OPEL'), findsOneWidget);
      await preview('semesters', 'Courses by semester');
      await press('Discipline');
      await preview('expanded', 'Discipline');
      expect(
        find.widgetWithText(AuditCourseRow, 'BITS F386'),
        findsNWidgets(2),
      );
      expect(find.text('Sem 2-2'), findsOneWidget);
      await press('Discipline');
      for (final (group, code) in [
        ('Humanities', 'HSS F222'),
        ('Open', 'ECON F311'),
      ]) {
        await press(group);
        expect(find.widgetWithText(AuditCourseRow, code), findsNWidgets(2));
        expect(find.text('Sem 2-2'), findsOneWidget);
        await press(group);
      }
      await press('Cleared · 7');
      expect(find.byType(AuditCourseRow), findsNWidgets(7));
      expect(find.text('CS F320'), findsOneWidget);
      expect(find.text('Animal Physiology'), findsNothing);
      expect(find.text('Practice School I'), findsOneWidget);
      expect(find.byTooltip('Plan CS F303'), findsNothing);
      await press('Retake · 1');
      expect(find.byTooltip('Plan CS F303'), findsOneWidget);
      expect(find.text('ST 1'), findsNothing);
      // With a course taken and not graded yet.
      await press('To do · 2');
      expect(find.byTooltip('Plan CS F363'), findsOneWidget);
      await press('Not passed · 1');
      expect(find.byType(AuditCourseRow), findsOneWidget);
      await press('All · 11');
      expect(find.byType(AuditCourseRow), findsNWidgets(11));
      expect(t.takeException(), isNull);
    });
  }
}
