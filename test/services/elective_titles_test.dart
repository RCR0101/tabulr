import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/screens/elective_shortlist_screen.dart';
import 'package:timetable_maker/services/data/branch_structure_service.dart';
import 'package:timetable_maker/services/data/campus_service.dart';
import 'package:timetable_maker/services/data/course_data_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/data/discipline_electives_service.dart';
import 'package:timetable_maker/services/data/humanities_electives_service.dart';
import 'package:timetable_maker/services/data/local_cache_service.dart';
import 'package:timetable_maker/utils/course_search.dart';
import 'package:timetable_maker/widgets/elective_course_list.dart';

import '../helpers/fake_path_provider.dart';
import '../helpers/test_data.dart';

class _Branches extends Mock implements BranchStructureService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  installFakePathProvider('tabulr_elective_names');
  final data = CourseDataService();
  final master = CoursesMasterService();
  const code = 'CS F320';
  const title = 'Foundations of Data Science';
  final entry = CourseMasterEntry(
    courseCode: 'CSF320',
    title: title,
    credits: 3,
    type: 'Normal',
  );

  tearDown(() {
    data.clearCache();
    data.firestoreForTest = null;
    data.isAdminForTest = null;
    master.loaderForTest = null;
    master.resetForTest();
  });

  test(
    'a later catalog repairs a cached timetable without fetching sections again',
    () async {
      await LocalCacheService().invalidateAll();
      final db = FakeFirebaseFirestore();
      data.firestoreForTest = db;
      data.isAdminForTest = false;
      final campus = CampusService.campusId;
      await CampusService.metadataDocRef(
        db,
        campus,
      ).set({'version': 'v1', 'lastUpdated': '2026-01-01T00:00:00Z'});
      final doc = CampusService.timetableRef(db, campus).doc('CS_F320');
      await doc.set({
        'sections': [makeSection().toJson()],
      });
      final early = await data.fetchCourses();
      expect(early.single.courseTitle, code);
      await doc.delete();
      master.seedForTest([entry]);
      final repaired = await data.fetchCourses();
      expect(repaired.single.courseTitle, title);
      expect(repaired.single.sections, same(early.single.sections));
      expect((await data.fetchCourses()).single, same(repaired.single));
    },
  );

  testWidgets(
    'a delayed catalog supplies linked course cards and name search',
    (t) async {
      final gate = Completer<void>();
      master.loaderForTest = (_) async {
        await gate.future;
        master.seedForTest([entry]);
      };
      final linked = [
        Course.fromJson({
          'courseCode': code,
          'courseTitle': code,
          'sections': [makeSection().toJson()],
          'variants': [
            {'com_code': 12, 'credits': 3},
            {'com_code': 34, 'credit_hours': 9},
          ],
        }),
      ];
      final startup = master.loadForCampus();
      final result = data.fetchCourses(linked: linked);
      await t.pump();
      gate.complete();
      await startup;
      final courses = await result;
      final named = courses.single;
      expect(named.courseTitle, title);
      expect(
        courseMatches(code, named.courseTitle, 'foundations data'),
        isTrue,
      );
      expect(named.sections, same(linked.single.sections));
      expect(named.variantFor(34).creditHours, 9);
      expect(linked.single.courseTitle, code);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ElectiveCourseList(courses: courses, catalog: courses),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text(code), findsOneWidget);
      expect(find.text(title), findsOneWidget);
    },
  );

  test('courses wait for names that are still loading', () async {
    await LocalCacheService().invalidateAll();
    final db = FakeFirebaseFirestore();
    data.firestoreForTest = db;
    data.isAdminForTest = false;
    final campus = CampusService.campusId;
    await CampusService.metadataDocRef(db, campus).set({'version': 'v1', 'lastUpdated': '2026-01-01T00:00:00Z'});
    await CampusService.timetableRef(db, campus).doc('CS_F320').set({'sections': [makeSection().toJson()]});
    master.loaderForTest = (_) async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      master.seedForTest([entry]);
    };
    expect((await data.fetchCourses()).single.courseTitle, title);
  });

  test('offline and saved title fallbacks survive a missing master', () async {
    master.loaderForTest = (_) async => throw StateError('offline');
    final linked = [
      Course.fromJson({
        'courseCode': code,
        'course_title': title,
      }, resolvedTitle: code),
      Course.fromJson({
        'courseCode': 'CS F301',
        'courseTitle': 'Past name',
      }, resolvedTitle: ' '),
      Course.fromJson({'courseCode': 'CS F400'}),
    ];
    final offline = await data.fetchCourses(linked: linked);
    expect(offline.map((c) => c.courseTitle), [title, 'Past name', 'CS F400']);
    master.seedForTest([
      CourseMasterEntry(
        courseCode: code,
        title: 'Renamed',
        credits: 3,
        type: 'Normal',
      ),
    ]);
    expect(
      (await data.fetchCourses(linked: linked)).first.courseTitle,
      title,
    );
  });

  test('both branches contribute to the unique unoffered count', () async {
    final branches = _Branches();
    when(
      () => branches.getDELs('A7'),
    ).thenAnswer((_) async => ['CSF320', 'CS F301']);
    when(
      () => branches.getDELs('A1'),
    ).thenAnswer((_) async => [code, 'CSF301', 'CHE F211']);
    when(() => branches.getHUELs('A7')).thenAnswer((_) async => ['HSSF226']);
    final offered = [
      makeCourse(courseCode: code),
      makeCourse(courseCode: 'HSS F226'),
    ];
    final (courses, missing) = await DisciplineElectivesService(
      branches,
    ).offeredDisciplineElectives('A7', 'A1', offered);
    expect(courses.single, same(offered.first));
    expect(missing, 2);
    final huels = await HumanitiesElectivesService(
      branches,
    ).getHumanitiesElectives('A7', null, offered);
    expect(huels.single, same(offered.last));
  });

  testWidgets('unoffered shortlist items keep their names and remove action', (
    t,
  ) async {
    master.seedForTest([entry]);
    t.view.physicalSize = const Size(320, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    String? removed;
    await t.pumpWidget(
      MaterialApp(
        home: ElectiveShortlistScreen(
          courses: const [],
          notRunning: const [code],
          poolOf: (_) => null,
          blockedBy: (_) => null,
          onRemove: (value) => removed = value,
          onFind: () async {},
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text(title), findsOneWidget);
    await t.tap(find.byTooltip('Remove $code from shortlist'));
    await t.pumpAndSettle();
    expect(removed, code);
    expect(find.text(title), findsNothing);
  });
}
