import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/timetable_storage_service.dart';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/prerequisite.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/plan_journal.dart';
import 'package:timetable_maker/services/core/registration.dart';
import 'package:timetable_maker/services/core/section_reader.dart';
import 'package:timetable_maker/services/core/semester_forecast.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/services/data/availability.dart';
import 'package:timetable_maker/services/data/offline_card.dart';
import '../helpers/test_data.dart';
import '../../tool/frame_budget.dart';

class _Auth extends Mock implements FirebaseAuth {}
class _User extends Mock implements User {}

void main() {
  test('a concurrent cloud save and deletion both reject a stale editor', () async {
    final auth = _Auth();
    final student = _User();
    when(() => student.uid).thenReturn('account');
    when(() => auth.currentUser).thenReturn(student);
    final storage = TimetableStorageService();
    AuthService().authForTest = auth;
    storage.firestoreForTest = FakeFirebaseFirestore();
    addTearDown(() {
      storage.firestoreForTest = null;
      AuthService().authForTest = null;
    });
    final tt = makeTimetable(courses:[makeCourse()]);
    expect(await storage.saveTimetable(tt),isTrue);
    final stale = (await storage.getAllTimetables()).single;
    final next = tt.copyWith(updatedAt:tt.updatedAt.add(const Duration(minutes:1)),name:'New plan');
    expect(await storage.saveTimetable(next),isTrue);
    await expectLater(storage.saveTimetable(stale),throwsA(isA<TimetableConflict>()));
    expect((await storage.getTimetableById(tt.id))!.name,'New plan');
    expect(await storage.deleteTimetableById(tt.id),isTrue);
    await expectLater(storage.saveTimetable(next),throwsA(isA<TimetableConflict>()));
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('two closures can be rehearsed without changing selections or moving locks', () {
    Course course(String code, int one, int two) => makeCourse(courseCode: code, sections: [
      makeSection(hours:[one]), makeSection(sectionId:'L2', hours:[two]),
    ]);
    final tt = makeTimetable(courses: [course('CS F111',1,4),course('CS F211',2,5),course('CS F311',3,6)]);
    final session = Registration(tt)..mark('CS F311 L1','registered');
    session.simulate.addAll(['CS F111 L1','CS F211 L1']);
    final choice = session.options().single.newSections;
    expect(choice.map(Registration.id), ['CS F111 L2','CS F211 L2','CS F311 L1']);
    expect(tt.selectedSections.map((s) => s.sectionId), ['L1','L1','L1']);
    expect(session.closed, isEmpty);
    session.mark('CS F111 L2','full');
    expect(session.options(), isEmpty);
    expect(session.explainFailure(), contains('Every alternative'));
  });

  test('an unavailable alternative cannot displace a registered class', () {
    final tt = makeTimetable(courses: [makeCourse(sections: [
      makeSection(hours:[1]),makeSection(sectionId:'L2',hours:[2]),
    ]),makeCourse(courseCode:'MATH F111',sections: [
      makeSection(hours:[2]),makeSection(sectionId:'L2',hours:[3]),
    ])]);
    final session = Registration(tt)..mark('CS F111 L1','full');
    expect(session.options().first.changes, hasLength(2));
    session.mark('MATH F111 L1','registered');
    expect(session.options(), isEmpty);
    expect(session.explainFailure(), contains('MATH F111 L1'));
    expect(session.status('MATH F111 L1'), 'registered');
    expect(session.status('CS F111 L1'), 'full');
  });

  test('a missing backup and an exam clash have distinct explanations', () {
    final alone = Registration(makeTimetable(courses: [makeCourse()]))..mark('CS F111 L1','full');
    expect(alone.explainFailure(), contains('No scheduled alternative'));
    final exams = Registration(makeTimetable(courses: [
      makeCourse(midSemExam: makeExam()),
      makeCourse(courseCode: 'MATH F111', midSemExam: makeExam()),
    ]))..mark('CS F111 L1','full');
    expect(exams.explainFailure(), contains('clash on'));
  });

  test('version differences describe restoring into the open week', () {
    final editor = makeTimetable(courses: [makeCourse()]);
    final version = PlanVersion('Other', DateTime(2026),
        makeTimetable(courses: [makeCourse(courseCode:'MATH F111')]));
    expect(version.changesFrom(editor), [
      (code: 'MATH F111', before: null, after: 'L1'),
      (code: 'CS F111', before: 'L1', after: null),
    ]);
    final moved = PlanVersion('Moved', DateTime(2026), makeTimetable(
      courses: [makeCourse(sections: [makeSection(sectionId: 'L2')])],
    ));
    expect(moved.changesFrom(editor), [(code: 'CS F111', before: 'L1', after: 'L2')]);
    expect(version.changesFrom(version.week), isEmpty);
  });

  test('draft isolation, bounded versions and no share credentials in recovery', () async {
    final tt = makeTimetable(courses:[makeCourse()]).copyWith(shareId: () => 'secret');
    final journal = PlanJournal(StudentStore('one.'),tt.id);
    await journal.draft(tt);
    tt.selectedSections.clear();
    final recovered = (await journal.entries('draft')).single.week;
    expect(recovered.shareId,isNull);
    expect(recovered.selectedSections,hasLength(1));
    expect(await PlanJournal(StudentStore('two.'),tt.id).entries('draft'),isEmpty);
    for (int i=0;i<11;i++) {
      await journal.keep(tt,'$i');
    }
    expect((await journal.entries('history')).map((v) => v.name), ['10','9','8','7','6','5','4','3']);
    await journal.draft(null);
    expect(await journal.entries('draft'),isEmpty);
  });

  test('pending saves retain the base token locally and survive clock skew', () {
    final cloud = makeTimetable()..cloudRevision='server';
    final local = cloud.copyWith(updatedAt:DateTime(2000));
    expect(Timetable.fromJson(local.toJson()).cloudRevision, 'server');
    expect(local.toFirestoreJson(),isNot(contains('_baseRevision')));
    expect(local.duplicateAs(id:'new',name:'copy',at:DateTime.now()).cloudRevision,isNull);
    expect(mergeTimetableCopies([cloud],[local]).single,same(local));
    local.cloudRevision = 'different';
    expect(newestTimetableCopy(cloud,local),same(cloud));
  });

  test('private links have six masks and hidden days are never proposed', () {
    final tt = makeTimetable(courses:[makeCourse()]);
    final data = Availability.masks(tt,{DayOfWeek.M,DayOfWeek.T});
    expect(data,[1,0,4095,4095,4095,4095]);
    final slots = Availability.slots(data);
    expect(slots,containsAll(['0-1','2-1','5-12']));
    expect(slots, isNot(contains('0-2')));
    expect(() => Availability.slots([0]),throwsFormatException);
    const code='a-2f8a1c04-aaaa-4bbb-8ccc-ddddeeeeffff';
    expect(Availability.parse('https://tabulr.net/free-slots?availability=$code'),code);
    expect(Availability.parse('a-../invalid'),isNull);
  });

  test('offline card includes published exams and excludes instructors and account fields', () {
    final tt=makeTimetable(courses:[makeCourse(
      midSemExam: ExamSchedule(date: DateTime(2026,10,7),timeSlot: TimeSlot.MS1))]);
    final card=jsonEncode(OfflineCard.make(tt));
    expect(card,contains('2026-10-07'));
    expect(card,contains('F101'));
    expect(card,isNot(contains('Prof X')));
    expect(card,isNot(contains('owner')));
  });

  test('OCR requires exact sections in this catalogue, deduplicates and rejects unknowns', () {
    final rows = readSections('csf111 l1\nCS F111 L1\nCS F111 L7\nCS F111\nCS F999 L1\nMATH F111 (T2)',
        [makeCourse(),makeCourse(courseCode:'MATH F111',sections:[makeSection(sectionId:'T2',type:SectionType.T)])]);
    expect(rows.map(Registration.id), ['CS F111 L1','MATH F111 T2']);
  });

  test('an import reports exact duplicate and unknown candidates only', () {
    final report = inspectSections('csf111 l1\nCS F111 L1\nCS F111 L7\nCS F111\nCS F999 L1', [makeCourse()]);
    expect(report.matches.map(Registration.id), ['CS F111 L1']);
    expect(report.duplicates, {'CS F111 L1'});
    expect(report.unmatched, {'CS F111 L7', 'CS F999 L1'});
  });

  test('forecasts handle OR groups and concurrent requirements after moving a course', () {
    List<String> check(List<List<String>> terms) => forecastRequirements(
      terms:terms,record:AcademicRecord.empty,prerequisites:[
        CoursePrerequisites(courseCode:'CS F211',hasPrerequisites:true,groups:[
          PrerequisiteGroup([Prerequisite(courseCode:'CS F111',type:'pre'),Prerequisite(courseCode:'CS F110',type:'pre')]),
          PrerequisiteGroup([Prerequisite(courseCode:'MATH F111',type:'co/pre')]),
        ])
      ])['CS F211']!;
    expect(check([['CSF110'],['CS F211','MATH F111']]),isEmpty);
    expect(check([['CS F111','CS F211','MATH F111']]),hasLength(1));
    expect(check([['CS F211'],['CS F111','MATH F111']]),hasLength(2));
  });

  test('frame budgets reject missing scenarios and slow p95 values', () {
    final data = {for(final name in frameScenarios)
      name:{'frame_build_times':List.filled(20,100),'frame_rasterizer_times':List.filled(20,100)}};
    expect(checkFrames(data),isEmpty);
    data['repair']!['frame_build_times'] = List.filled(20,20000);
    expect(checkFrames(data),hasLength(1));
    expect(checkFrames({}),hasLength(frameScenarios.length * 2));
  });
}
