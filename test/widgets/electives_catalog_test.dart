import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/screens/electives_screen.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/branch_structure_service.dart';
import 'package:timetable_maker/services/data/campus_service.dart';
import 'package:timetable_maker/services/data/course_data_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/data/local_cache_service.dart';
import 'package:timetable_maker/services/data/profile_service.dart';
import '../helpers/fake_path_provider.dart';
import '../helpers/test_data.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  installFakePathProvider('tabulr_elective_screen_names');
  testWidgets(
    'a cold Electives visit repairs code-only results in all three tabs',
    (t) async {
      final db = FakeFirebaseFirestore();
      final auth = _Auth();
      final user = _User();
      when(() => auth.currentUser).thenReturn(user);
      when(() => user.uid).thenReturn('student');
      AuthService().authForTest = auth;
      final branches = BranchStructureService()..firestoreForTest = db;
      final data =
          CourseDataService()
            ..firestoreForTest = db
            ..isAdminForTest = false;
      final master = CoursesMasterService();
      final profile = ProfileService()..firestoreForTest = db;
      addTearDown(() {
        AuthService().authForTest = null;
        branches.firestoreForTest = null;
        data.clearCache();
        data.firestoreForTest = null;
        data.isAdminForTest = null;
        master.resetForTest();
        profile.invalidateCache();
        profile.firestoreForTest = null;
      });
      await t.runAsync(() async {
        await LocalCacheService().invalidateAll();
        final campus = CampusService.campusId;
        await db.doc('users/${AuthService().userDocId}/profile/data').set({
          'primaryBranch': 'A7',
          'currentSemester': '3-1',
        });
        await db.doc('reference/branches/data/A7').set({
          'branch_code': 'A7',
          'dels': ['CSF320', 'CS F400'],
          'huels': ['HSSF226'],
        });
        await CampusService.metadataDocRef(
          db,
          campus,
        ).set({'version': 'v1', 'lastUpdated': '2026-01-01T00:00:00Z'});
        for (final code in ['CS_F320', 'HSS_F226', 'BIO_F311']) {
          await CampusService.timetableRef(db, campus).doc(code).set({
            'sections': [makeSection().toJson()],
          });
        }
        await profile.loadOrThrow();
        await branches.getAvailableBranches();
        final early = await data.fetchCourses();
        expect(early.map((c) => c.courseTitle), contains('CS F320'));
      });
      master.loaderForTest = (_) async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        master.seedForTest([
          for (final (code, name) in [
            ('CS F320', 'Foundations of Data Science'),
            ('HSS F226', 'Linguistics'),
            ('BIO F311', 'Genetics'),
          ])
            CourseMasterEntry(
              courseCode: code,
              title: name,
              credits: 3,
              type: 'Normal',
            ),
        ]);
      };
      addTearDown(() => master.loaderForTest = null);
      t.view.physicalSize = const Size(1150, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: ElectivesScreen()));
      await t.pumpAndSettle();
      expect(find.text('Foundations of Data Science'), findsOneWidget);
      expect(find.textContaining('1 not offered'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'foundations');
      await t.pumpAndSettle();
      expect(find.text('Foundations of Data Science'), findsOneWidget);
      await t.tap(find.text('Humanities'));
      await t.pumpAndSettle();
      expect(find.text('Linguistics'), findsOneWidget);
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      expect(find.text('Genetics'), findsOneWidget);
      expect(find.text('Foundations of Data Science'), findsNothing);
      expect(find.text('Linguistics'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
