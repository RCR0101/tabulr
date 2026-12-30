import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timetable_maker/services/core/cgpa_calculator_controller.dart';
import 'package:timetable_maker/services/data/cgpa_service.dart';
import 'package:timetable_maker/services/parsers/performance_sheet_parser.dart';
import 'package:timetable_maker/services/core/course_catalog_service.dart';
import 'package:timetable_maker/models/all_course.dart';
import 'package:timetable_maker/models/cgpa_data.dart';
import 'package:timetable_maker/models/campus.dart';
import 'package:timetable_maker/models/course_type.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MockCGPAService extends Mock implements CGPAService {}

class _NoCourses extends Mock implements CourseCatalogService {
  @override
  Future<List<AllCourse>> fetchAllCourses({bool forceRefresh = false, Campus? campus}) async =>
      const [];
}

class _ListsEvs extends _NoCourses {
  @override
  Future<List<AllCourse>> fetchAllCourses({bool forceRefresh = false, Campus? campus}) async => [
    AllCourse(courseCode: 'BITS F225', courseTitle: 'Environmental Studies', creditValue: 3, type: 'ATC'),
    AllCourse(courseCode: 'CS F111', courseTitle: 'Computer Programming', creditValue: 4, type: 'Normal'),
  ];
}

class _ListsHours extends _NoCourses {
  @override
  Future<List<AllCourse>> fetchAllCourses({bool forceRefresh = false, Campus? campus}) async => [
    AllCourse(courseCode: 'BITS F234', courseTitle: 'Technical Writing', creditValue: 4, creditHours: 6, type: 'Normal'),
    AllCourse(courseCode: 'MATH U101', courseTitle: 'Mathematics I', creditValue: 3, creditHours: 10, type: 'Normal'),
  ];
}

/// A record whose uploads can be made to fail.
class _Account extends Mock implements CGPAService {
  Map<String, SemesterData> cloud = {};
  bool online = true;

  /// The real service hands out the copy it keeps.
  bool caches = false;
  late final _cached = CGPAData(semesters: cloud);

  @override
  String? get accountId => 'someone';
  @override
  Future<List<CgpaProfile>> listProfiles() async => const [];
  @override
  Future<CGPAData> loadAllCGPAData({String? profileId}) async =>
      caches ? _cached : CGPAData(
        semesters: {
          for (final e in cloud.entries)
            e.key: SemesterData.fromJson(e.value.toJson()),
        },
      );
  @override
  Future<bool> saveSemesterData(String name, SemesterData data, {String? profileId}) async {
    if (online) cloud[name] = SemesterData.fromJson(data.toJson());
    return online;
  }

  @override
  Future<bool> saveAllSemesters(Map<String, SemesterData> semesters, {String? profileId}) async {
    if (online) cloud.addAll(semesters);
    return online;
  }

  @override
  Future<bool> deleteSemesterData(String name, {String? profileId}) async {
    if (online) cloud.remove(name);
    return online;
  }
}

SemesterData _graded(String grade) => SemesterData(
  semesterName: '1-1',
  courses: [
    CourseEntry(
      courseCode: 'CS F111',
      courseTitle: 'Computer Programming',
      credits: 4,
      courseType: CourseType.normal,
      grade: grade,
    ),
  ],
);

void main() {
  group('grades that could not be uploaded', () {
    late _Account account;
    CGPACalculatorController open() => CGPACalculatorController(
      cgpaService: account,
      coursesService: _NoCourses(),
    );
    String? grade(CGPACalculatorController c) =>
        c.cgpaData.semesters['1-1']!.courses.single.grade;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      account = _Account()..cloud = {'1-1': _graded('B')};
    });

    Future<void> editOffline() async {
      final c = open();
      await c.loadData();
      c.updateGrade('1-1', 0, 'A');
      account.online = false;
      expect(await c.saveSemester('1-1'), SemesterSaveResult.failed);
    }

    test('a copy of the record takes the grades and leaves the record alone', () async {
      final cgpa = MockCGPAService();
      when(() => cgpa.accountId).thenReturn('someone');
      when(() => cgpa.listProfiles()).thenAnswer((_) async => [(id: 'p1', name: 'What-if')]);
      when(() => cgpa.createProfile('What-if')).thenAnswer((_) async => 'p1');
      when(() => cgpa.deleteProfile('p1')).thenAnswer((_) async => true);
      when(() => cgpa.loadAllCGPAData(profileId: any(named: 'profileId')))
          .thenAnswer((_) async => CGPAData(semesters: {'1-1': _graded('B')}));
      var saves = true;
      when(() => cgpa.saveAllSemesters(any(), profileId: any(named: 'profileId')))
          .thenAnswer((_) async => saves);
      final c = CGPACalculatorController(cgpaService: cgpa, coursesService: _NoCourses());
      await c.loadData();
      expect(await c.createProfile('What-if', copy: true), isTrue);
      expect(c.profileId, 'p1');
      final sent = verify(() => cgpa.saveAllSemesters(captureAny(), profileId: 'p1')).captured.single;
      expect((sent as Map<String, SemesterData>)['1-1']!.courses.single.grade, 'B');

      // A copy that could not be written is not left behind empty.
      await c.switchProfile(null);
      saves = false;
      expect(await c.createProfile('What-if', copy: true), isFalse);
      expect(c.profileId, isNull);
      verify(() => cgpa.deleteProfile('p1')).called(1);
    });

    test('come back next time, and are cleared once saved', () async {
      await editOffline();
      final c = open();
      await c.loadData();
      expect((c.restoredDraft, grade(c), c.hasUnsavedChanges), (true, 'A', true));

      account.online = true;
      expect(await c.saveSemester('1-1'), SemesterSaveResult.saved);
      final again = open();
      await again.loadData();
      expect((again.restoredDraft, grade(again)), (false, 'A'));
    });

    test('survive a reload or a closed app, still marked unsaved', () async {
      account.caches = true;
      final c = open();
      await c.loadData();
      c.updateGrade('1-1', 0, 'A');
      expect(account._cached.semesters['1-1']!.courses.single.grade, 'B');
      await pumpEventQueue();
      for (final next in [c, open()]) {
        await next.loadData();
        expect((grade(next), next.hasUnsavedChanges), ('A', true));
      }
    });

    test('are dropped when switching record without saving', () async {
      account.caches = true;
      final c = open();
      await c.loadData();
      c.updateGrade('1-1', 0, 'A');
      await c.switchProfile(null);
      expect((grade(c), c.hasUnsavedChanges), ('B', false));
    });

    test('a semester stays until the account has deleted it', () async {
      account.online = false;
      final c = open();
      await c.loadData();
      expect(await c.removeSemester('1-1'), isFalse);
      expect(c.semesters, contains('1-1'));
      account.online = true;
      expect(await c.removeSemester('1-1'), isTrue);
      expect(c.semesters, isNot(contains('1-1')));
    });

    test('a grade can be cleared', () async {
      final c = open();
      await c.loadData();
      c.updateGrade('1-1', 0, null);
      expect(grade(c), isNull);
    });

    test('never replace a newer save from another device', () async {
      await editOffline();
      account.cloud = {'1-1': _graded('A-')};
      final c = open();
      await c.loadData();
      expect((c.restoredDraft, grade(c)), (false, 'A-'));
    });
  });

  group('a course graded Good or Poor', () {
    late _Account account;
    Future<CGPACalculatorController> open(String? grade) async {
      SharedPreferences.setMockInitialValues({});
      // As imports saved it, whatever the course list said.
      account = _Account()..cloud = {'2-1': SemesterData(semesterName: '2-1', courses: [
        CourseEntry(courseCode: 'BITS F225', courseTitle: 'Environmental Studies', credits: 3,
            courseType: CourseType.normal, grade: grade),
      ])};
      final c = CGPACalculatorController(cgpaService: account, coursesService: _ListsEvs());
      await c.loadData();
      return c;
    }
    CourseEntry evs(CGPACalculatorController c) => c.cgpaData.semesters['2-1']!.courses.first;

    test('is put right when an old record opens, with nothing to save', () async {
      final c = await open(null);
      expect(evs(c).courseType, CourseType.atc);
      expect(c.isGoodOrPoor('BITS F225'), isTrue);
      expect(c.isGoodOrPoor('CS F111'), isFalse);
      expect(c.hasUnsavedChanges, isFalse);
    });

    test('keeps a letter grade already entered, until it is changed', () async {
      final c = await open('A');
      expect((evs(c).courseType, evs(c).grade, c.cgpaData.cgpa), (CourseType.normal, 'A', 10.0));
      c.updateGrade('2-1', 0, 'GD');
      expect((evs(c).courseType, evs(c).grade, evs(c).countsTowardCgpa), (CourseType.atc, 'GD', false));
      await c.saveSemester('2-1');
      expect(account.cloud['2-1']!.courses.single.courseType, CourseType.atc);
    });

    test('comes in right from a timetable or the compulsory list', () async {
      final c = await open(null);
      // Both imports send every course as Normal.
      c.addCourseToSemester('2-2', AllCourse(courseCode: 'BITS F225', courseTitle: 'Environmental Studies',
          creditValue: 3, type: 'Normal'));
      c.addCourseToSemester('2-2', AllCourse(courseCode: 'CS F111', courseTitle: 'Computer Programming',
          creditValue: 4, type: 'Normal'));
      expect(c.cgpaData.semesters['2-2']!.courses.map((e) => e.courseType), [CourseType.atc, CourseType.normal]);
    });

    test('comes in right from a performance sheet still waiting for its grade', () async {
      final c = await open(null);
      await c.importPerformanceSheetData(ParsedPerformanceSheet(semesters: [
        ParsedSemester(rawName: 'x', normalizedName: '3-1', courses: [
          ParsedCourseEntry(courseCode: 'BITS F225', grade: null),
        ]),
      ]));
      expect(c.cgpaData.semesters['3-1']!.courses.single.courseType, CourseType.atc);
    });

    test('a sheet in credit hours also saves the older semesters it recounted', () async {
      SharedPreferences.setMockInitialValues({});
      account = _Account()..cloud = {'1-1': SemesterData(semesterName: '1-1', courses: [
        CourseEntry(courseCode: 'BITS F234', courseTitle: 'Technical Writing', credits: 4,
            courseType: CourseType.normal, grade: 'A'),
      ])};
      final c = CGPACalculatorController(cgpaService: account, coursesService: _ListsHours());
      await c.loadData();
      await c.importPerformanceSheetData(ParsedPerformanceSheet(semesters: [
        ParsedSemester(rawName: 'x', normalizedName: '1-2', courses: [
          ParsedCourseEntry(courseCode: 'MATH U101', grade: 'B'),
        ]),
      ]));
      final saved = CGPAData(semesters: account.cloud);
      expect(account.cloud['1-1']!.courses.single.credits, 6);
      expect(saved.isInCreditHours, isTrue);
      expect(saved.oddlyCounted, isEmpty);
    });

    test('adding a 2026 course also saves the older semesters it recounted', () async {
      SharedPreferences.setMockInitialValues({});
      account = _Account()..cloud = {'1-1': SemesterData(semesterName: '1-1', courses: [
        CourseEntry(courseCode: 'BITS F234', courseTitle: 'Technical Writing', credits: 4,
            courseType: CourseType.normal, grade: 'A'),
      ])};
      final c = CGPACalculatorController(cgpaService: account, coursesService: _ListsHours());
      await c.loadData();
      c.addCourseToSemester('1-2', c.allCourses.firstWhere((e) => e.courseCode == 'MATH U101'));
      await c.saveAll();
      expect(account.cloud['1-1']!.courses.single.credits, 6);
      expect(CGPAData(semesters: account.cloud).oddlyCounted, isEmpty);
    });

    test('an unsaved edit still comes back', () async {
      final c = await open(null);
      c.updateGrade('2-1', 0, 'GD');
      await pumpEventQueue();
      final next = CGPACalculatorController(cgpaService: account, coursesService: _ListsEvs());
      await next.loadData();
      expect((next.restoredDraft, evs(next).grade), (true, 'GD'));
    });
  });

  group('CGPACalculatorController', () {
    late CGPACalculatorController controller;

    setUp(() {
      controller = CGPACalculatorController();
    });

    tearDown(() {
      controller.dispose();
    });

    group('semester management', () {
      test('addSemester adds new semester', () {
        expect(controller.addSemester('1-1'), isTrue);
        expect(controller.semesters, contains('1-1'));
      });

      test('addSemester rejects empty name', () {
        expect(controller.addSemester(''), isFalse);
      });

      test('addSemester rejects duplicate', () {
        controller.addSemester('1-1');
        expect(controller.addSemester('1-1'), isFalse);
      });

      test('nextNormalSemester starts at 1-1 when empty', () {
        expect(controller.nextNormalSemester(), '1-1');
      });

      test('nextNormalSemester increments correctly', () {
        controller.addSemester('1-1');
        expect(controller.nextNormalSemester(), '1-2');

        controller.addSemester('1-2');
        expect(controller.nextNormalSemester(), '2-1');

        controller.addSemester('2-1');
        expect(controller.nextNormalSemester(), '2-2');
      });

      test('nextSummerTerm increments correctly', () {
        expect(controller.nextSummerTerm(), 'ST 1');
        controller.addSemester('ST 1');
        expect(controller.nextSummerTerm(), 'ST 2');
      });

      // The progression is fixed, so a hole in it is unambiguous. Offering
      // max + 1 instead left a deleted semester with no way back.
      test('a deleted semester is what gets offered next', () async {
        final mock = MockCGPAService();
        when(() => mock.deleteSemesterData(any())).thenAnswer((_) async => true);
        final c = CGPACalculatorController(cgpaService: mock);
        addTearDown(c.dispose);

        for (final s in ['1-1', '1-2', '2-1', '2-2']) {
          c.addSemester(s);
        }
        expect(c.nextNormalSemester(), '3-1');

        await c.removeSemester('1-2');
        expect(c.nextNormalSemester(), '1-2');
      });

      test('a deleted summer term is what gets offered next', () async {
        final mock = MockCGPAService();
        when(() => mock.deleteSemesterData(any())).thenAnswer((_) async => true);
        final c = CGPACalculatorController(cgpaService: mock);
        addTearDown(c.dispose);

        c.addSemester('ST 1');
        c.addSemester('ST 2');
        await c.removeSemester('ST 1');
        // ST 2 without ST 1 isn't a state the progression allows — repair it
        // rather than offering ST 3 on top.
        expect(c.nextSummerTerm(), 'ST 1');
      });

      test('a re-added semester lands in order, not at the end', () {
        for (final s in ['1-1', '1-2', '2-1', 'ST 1', '3-1']) {
          controller.addSemester(s);
        }
        controller.addSemester('2-2');
        expect(controller.semesters, ['1-1', '1-2', '2-1', '2-2', 'ST 1', '3-1']);
      });

      test('an unrecognised semester name still sorts last', () {
        controller.addSemester('2-1');
        controller.addSemester('Exchange term');
        controller.addSemester('1-1');
        expect(controller.semesters, ['1-1', '2-1', 'Exchange term']);
      });
    });

    group('course operations', () {
      test('addCourseToSemester adds course', () {
        controller.addSemester('1-1');
        final course = AllCourse(
          courseCode: 'CS F111',
          courseTitle: 'Computer Programming',
          creditValue: 4,
          type: 'Normal',
        );

        expect(controller.addCourseToSemester('1-1', course),
            AddCourseResult.added);
        expect(controller.cgpaData.semesters['1-1']!.courses.length, 1);
        expect(controller.cgpaData.semesters['1-1']!.courses[0].courseCode, 'CS F111');
      });

      test('addCourseToSemester rejects duplicate', () {
        controller.addSemester('1-1');
        final course = AllCourse(
          courseCode: 'CS F111',
          courseTitle: 'Computer Programming',
          creditValue: 4,
          type: 'Normal',
        );

        controller.addCourseToSemester('1-1', course);
        expect(controller.addCourseToSemester('1-1', course),
            AddCourseResult.duplicate);
      });

      test('a record counts one way: credits or credit hours, never both', () {
        controller.addSemester('1-1');
        expect(
          controller.addCourseToSemester(
              '1-1',
              AllCourse(
                courseCode: 'CS F211',
                courseTitle: 'Data Structures',
                creditValue: 4,
                type: 'Normal',
              )),
          AddCourseResult.added,
        );

        // Pilani's CHEM U101: 7 contact hours, no published unit count. Nobody
        // registers for both kinds, so this cannot join the record.
        expect(
          controller.addCourseToSemester(
              '1-1',
              AllCourse(
                courseCode: 'CHEM U101',
                courseTitle: 'Atomic Structure',
                creditValue: 0,
                creditHours: 7,
                type: 'Normal',
              )),
          AddCourseResult.basisMismatch,
        );
        expect(controller.cgpaData.semesters['1-1']!.courses.length, 1);
      });

      test('the check spans the record, not just one semester', () {
        controller.addSemester('1-1');
        controller.addSemester('1-2');
        controller.addCourseToSemester(
            '1-1',
            AllCourse(
              courseCode: 'CHEM U101',
              courseTitle: 'Atomic Structure',
              creditValue: 0,
              creditHours: 7,
              type: 'Normal',
            ));

        expect(
          controller.addCourseToSemester(
              '1-2',
              AllCourse(
                courseCode: 'CS F211',
                courseTitle: 'Data Structures',
                creditValue: 4,
                type: 'Normal',
              )),
          AddCourseResult.basisMismatch,
        );
      });

      AllCourse course(String code, {double units = 0, double hours = 0}) => AllCourse(
            courseCode: code,
            courseTitle: code,
            creditValue: units,
            creditHours: hours,
            type: 'Normal',
          );

      test('a course published both ways joins the way the record counts', () {
        controller.addCourseToSemester('1-1', course('CS F211', units: 4));
        controller.addCourseToSemester('1-1', course('BIO G512', units: 5, hours: 15));
        expect(controller.cgpaData.semesters['1-1']!.courses.last.credits, 5);

        final hours = CGPACalculatorController();
        addTearDown(hours.dispose);
        hours.addCourseToSemester('1-1', course('MATH U101', units: 3, hours: 10));
        hours.addCourseToSemester('1-1', course('BITS F234', units: 4, hours: 6));
        expect(hours.cgpaData.semesters['1-1']!.courses.map((c) => c.credits), [10, 6]);
        expect(hours.cgpaData.oddlyCounted, isEmpty);
      });

      test('a timetable import names what it leaves out, and never mixes', () {
        final result = controller.importCoursesFromTimetable({
          '1-1': [
            course('MATH U101', units: 3, hours: 10),
            course('PHY U110', hours: 3),
            course('CS F211', units: 4),
          ],
        });
        expect(result.added, 2);
        expect(result.leftOut, ['CS F211']);
        expect(controller.cgpaData.isInCreditHours, isTrue);
        expect(controller.cgpaData.oddlyCounted, isEmpty);
      });

      test('removeCourseFromSemester removes course', () {
        controller.addSemester('1-1');
        final course = AllCourse(
          courseCode: 'CS F111',
          courseTitle: 'Computer Programming',
          creditValue: 4,
          type: 'Normal',
        );

        controller.addCourseToSemester('1-1', course);
        controller.updateGrade('1-1', 0, 'A');
        final undo = controller.removeCourseFromSemester('1-1', 0)!;
        expect(controller.cgpaData.semesters['1-1']!.courses, isEmpty);
        undo();
        undo(); // a second press must not add it twice
        expect(controller.cgpaData.semesters['1-1']!.courses.single.grade, 'A');
      });

      test('Undo pressed after the page has closed still puts the course back', () {
        final c = CGPACalculatorController(cgpaService: _Account(), coursesService: _NoCourses());
        c.addSemester('1-1');
        c.addCourseToSemester('1-1', AllCourse(courseCode: 'CS F111', courseTitle: 'CP', creditValue: 4, type: 'Normal'));
        final undo = c.removeCourseFromSemester('1-1', 0)!;
        c.dispose();
        undo();
        expect(c.cgpaData.semesters['1-1']!.courses.single.courseCode, 'CS F111');
      });

      test('updateGrade updates course grade', () {
        controller.addSemester('1-1');
        final course = AllCourse(
          courseCode: 'CS F111',
          courseTitle: 'Computer Programming',
          creditValue: 4,
          type: 'Normal',
        );

        controller.addCourseToSemester('1-1', course);
        controller.updateGrade('1-1', 0, 'A');
        expect(controller.cgpaData.semesters['1-1']!.courses[0].grade, 'A');
      });
    });

    group('calculations', () {
      test('cumulativeCgpa computes correctly', () {
        controller.addSemester('1-1');
        controller.addSemester('1-2');

        final c1 = AllCourse(courseCode: 'CS F111', courseTitle: 'CP', creditValue: 4, type: 'Normal');
        final c2 = AllCourse(courseCode: 'MATH F111', courseTitle: 'Math I', creditValue: 4, type: 'Normal');

        controller.addCourseToSemester('1-1', c1);
        controller.updateGrade('1-1', 0, 'A'); // 10 points

        controller.addCourseToSemester('1-2', c2);
        controller.updateGrade('1-2', 0, 'B'); // 8 points

        // Cumulative up to 1-1: 10.0
        expect(controller.cumulativeCgpa('1-1'), 10.0);

        // Cumulative up to 1-2: (10*4 + 8*4) / 8 = 9.0
        expect(controller.cumulativeCgpa('1-2'), 9.0);
      });

      test('supersededBy names the semester that replaced the grade', () {
        controller.addSemester('1-1');
        controller.addSemester('1-2');

        final c1 = AllCourse(courseCode: 'CS F111', courseTitle: 'CP', creditValue: 4, type: 'Normal');

        controller.addCourseToSemester('1-1', c1);
        controller.addCourseToSemester('1-2', c1);
        controller.updateGrade('1-1', 0, 'D');
        controller.updateGrade('1-2', 0, 'A');

        expect(controller.supersededBy('1-1', 'CS F111'), '1-2');
        expect(controller.supersededBy('1-2', 'CS F111'), isNull);
      });

      test('every earlier attempt points at the grade that now counts', () {
        final c1 = AllCourse(courseCode: 'CS F111', courseTitle: 'CP', creditValue: 4, type: 'Normal');
        for (final (i, s) in ['1-1', '2-1', '3-1'].indexed) {
          controller.addSemester(s);
          controller.addCourseToSemester(s, c1);
          controller.updateGrade(s, 0, ['E', 'D', 'A'][i]);
        }
        expect(controller.supersededBy('1-1', 'CS F111'), '3-1');
        expect(controller.supersededBy('2-1', 'CS F111'), '3-1');
        expect(controller.supersededBy('3-1', 'CS F111'), isNull);
      });

      test('a pending repeat does not supersede the earlier grade', () {
        controller.addSemester('3-2');
        controller.addSemester('ST 2');

        final course = AllCourse(
          courseCode: 'CS F111',
          courseTitle: 'CP',
          creditValue: 4,
          type: 'Normal',
        );

        controller.addCourseToSemester('3-2', course);
        controller.updateGrade('3-2', 0, 'D');
        controller.addCourseToSemester('ST 2', course);

        expect(controller.supersededBy('3-2', 'CS F111'), isNull);
      });
    });

    group('import', () {
      test('importCoursesFromTimetable adds courses', () {
        controller.addSemester('1-1');
        final courses = [
          AllCourse(courseCode: 'CS F111', courseTitle: 'CP', creditValue: 4, type: 'Normal'),
          AllCourse(courseCode: 'MATH F111', courseTitle: 'Math I', creditValue: 4, type: 'Normal'),
        ];

        final count = controller.importCoursesFromTimetable({'1-1': courses}).added;
        expect(count, 2);
        expect(controller.cgpaData.semesters['1-1']!.courses.length, 2);
      });

      test('importCoursesFromTimetable creates new semester if needed', () {
        final courses = [
          AllCourse(courseCode: 'CS F111', courseTitle: 'CP', creditValue: 4, type: 'Normal'),
        ];

        controller.importCoursesFromTimetable({'2-1': courses});
        expect(controller.semesters, contains('2-1'));
      });
    });

    group('notifyListeners', () {
      test('addCourseToSemester notifies', () {
        controller.addSemester('1-1');
        int callCount = 0;
        controller.addListener(() => callCount++);

        controller.addCourseToSemester('1-1', AllCourse(
          courseCode: 'CS F111', courseTitle: 'CP', creditValue: 4, type: 'Normal',
        ));
        expect(callCount, 1);
      });

      test('updateGrade notifies', () {
        controller.addSemester('1-1');
        controller.addCourseToSemester('1-1', AllCourse(
          courseCode: 'CS F111', courseTitle: 'CP', creditValue: 4, type: 'Normal',
        ));

        int callCount = 0;
        controller.addListener(() => callCount++);
        controller.updateGrade('1-1', 0, 'A');
        expect(callCount, 1);
      });
    });

    group('saveSemester', () {
      setUpAll(() {
        registerFallbackValue(SemesterData(semesterName: 'fallback'));
      });

      AllCourse sampleCourse() => AllCourse(
            courseCode: 'CS F111',
            courseTitle: 'Computer Programming',
            creditValue: 4,
            type: 'Normal',
          );

      test('returns nothingToSave for an unknown semester', () async {
        final c = CGPACalculatorController();
        expect(await c.saveSemester('does-not-exist'),
            SemesterSaveResult.nothingToSave);
        c.dispose();
      });

      test('returns saved when the service write succeeds', () async {
        final mock = MockCGPAService();
        when(() => mock.saveSemesterData(any(), any()))
            .thenAnswer((_) async => true);
        final c = CGPACalculatorController(cgpaService: mock);
        c.addSemester('1-1');
        c.addCourseToSemester('1-1', sampleCourse());

        expect(await c.saveSemester('1-1'), SemesterSaveResult.saved);
        c.dispose();
      });

      test('saves and loads go to the open profile', () async {
        final mock = MockCGPAService();
        when(() => mock.loadAllCGPAData(profileId: any(named: 'profileId')))
            .thenAnswer((_) async => CGPAData());
        when(() => mock.listProfiles())
            .thenAnswer((_) async => [(id: 'p1', name: 'What-if')]);
        when(() => mock.saveSemesterData(any(), any(),
            profileId: any(named: 'profileId'))).thenAnswer((_) async => true);
        final c = CGPACalculatorController(
          cgpaService: mock,
          coursesService: _NoCourses(),
        );
        addTearDown(c.dispose);

        await c.switchProfile('p1');
        expect(c.profileName, 'What-if');
        verify(() => mock.loadAllCGPAData(profileId: 'p1')).called(1);

        c.addCourseToSemester('1-1', sampleCourse());
        await c.saveSemester('1-1');
        verify(() => mock.saveSemesterData('1-1', any(), profileId: 'p1'))
            .called(1);
      });

      test('a profile deleted elsewhere falls back to the main record', () async {
        final mock = MockCGPAService();
        when(() => mock.loadAllCGPAData(profileId: any(named: 'profileId')))
            .thenAnswer((_) async => CGPAData());
        when(() => mock.listProfiles()).thenAnswer((_) async => const []);
        final c = CGPACalculatorController(
          cgpaService: mock,
          coursesService: _NoCourses(),
        );
        addTearDown(c.dispose);

        await c.switchProfile('gone');
        expect(c.profileId, isNull);
        expect(c.profileName, CGPACalculatorController.mainProfileName);
      });

      test('an edit made while the save is in flight stays unsaved', () async {
        final mock = MockCGPAService();
        final write = Completer<bool>();
        when(() => mock.saveSemesterData(any(), any()))
            .thenAnswer((_) => write.future);
        final c = CGPACalculatorController(cgpaService: mock);
        addTearDown(c.dispose);
        c.addSemester('1-1');
        c.addCourseToSemester('1-1', sampleCourse());

        final saving = c.saveSemester('1-1');
        c.updateGrade('1-1', 0, 'A'); // not in what is being written
        write.complete(true);

        expect(await saving, SemesterSaveResult.saved);
        expect(c.hasUnsavedChanges, isTrue);

        // A save with no edit behind it does clear the flag.
        when(() => mock.saveSemesterData(any(), any()))
            .thenAnswer((_) async => true);
        await c.saveSemester('1-1');
        expect(c.hasUnsavedChanges, isFalse);
      });

      test('a record that failed to load is not presented as empty', () async {
        final mock = MockCGPAService();
        when(() => mock.loadAllCGPAData(profileId: any(named: 'profileId')))
            .thenThrow(Exception('offline'));
        when(() => mock.listProfiles()).thenAnswer((_) async => const []);
        final c = CGPACalculatorController(
          cgpaService: mock,
          coursesService: _NoCourses(),
        );
        addTearDown(c.dispose);

        await c.loadData();
        expect(c.loadFailed, isTrue);
        expect(c.isLoading, isFalse);
      });

      test('a semester that could not be read is never saved over', () async {
        final mock = MockCGPAService();
        when(() => mock.loadAllCGPAData(profileId: any(named: 'profileId')))
            .thenAnswer((_) async => CGPAData(unreadable: {'1-1'}));
        when(() => mock.listProfiles()).thenAnswer((_) async => const []);
        final c = CGPACalculatorController(
          cgpaService: mock,
          coursesService: _NoCourses(),
        );
        addTearDown(c.dispose);

        await c.loadData();
        c.addCourseToSemester('1-1', sampleCourse());
        expect(await c.saveSemester('1-1'), SemesterSaveResult.unreadable);
        verifyNever(() => mock.saveSemesterData(any(), any(),
            profileId: any(named: 'profileId')));
      });

      test('returns failed when the service write fails', () async {
        final mock = MockCGPAService();
        when(() => mock.saveSemesterData(any(), any()))
            .thenAnswer((_) async => false);
        final c = CGPACalculatorController(cgpaService: mock);
        c.addSemester('1-1');
        c.addCourseToSemester('1-1', sampleCourse());

        expect(await c.saveSemester('1-1'), SemesterSaveResult.failed);
        c.dispose();
      });
    });
  });
}
