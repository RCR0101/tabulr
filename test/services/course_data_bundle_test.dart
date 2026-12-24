import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/services/data/admin_data_service.dart';
import 'package:timetable_maker/services/data/campus_service.dart';
import 'package:timetable_maker/services/data/course_data_service.dart';
import 'package:timetable_maker/services/data/local_cache_service.dart';
import 'package:timetable_maker/services/data/student_batch.dart';

import '../helpers/fake_path_provider.dart';

/// The one-document copy of the timetable: published by an admin's full read,
/// used only while it matches the live version.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  installFakePathProvider('tabulr_course_bundle');

  final service = CourseDataService();
  final campus = CampusService.campusId;
  late FakeFirebaseFirestore db;

  Future<void> setVersion(String v) =>
      CampusService.metadataDocRef(db, campus).set({
        'version': v,
        'lastUpdated': '2026-01-01T00:00:00Z',
      });
  Future<void> setCourse(String title) =>
      CampusService.timetableRef(db, campus).doc('CS_F211').set({
        'course_title': title,
        'sections': <Object>[],
      });
  Future<Map<String, dynamic>?> bundle() async =>
      (await CampusService.timetableBundleRef(db, campus).get()).data();
  Future<void> forget() async {
    service.clearCache();
    await LocalCacheService().invalidateAll();
  }

  setUp(() async {
    db = FakeFirebaseFirestore();
    service.firestoreForTest = db;
    await forget();
    await setVersion('v1');
    await setCourse('Data Structures');
  });
  tearDown(() {
    service.firestoreForTest = null;
    service.isAdminForTest = null;
    studentBatchForTest = null;
    AdminDataService().firestoreForTest = null;
  });

  test('a student reads every course and publishes nothing', () async {
    service.isAdminForTest = false;
    expect((await service.fetchCourses()).single.courseCode, 'CS F211');
    await pumpEventQueue();
    expect(await bundle(), isNull);
  });

  test("an admin's full read serves the next student from one document",
      () async {
    service.isAdminForTest = true;
    await service.fetchCourses();
    await pumpEventQueue();
    expect((await bundle())?['version'], 'v1');

    // With the collection gone, only the bundle can answer.
    await CampusService.timetableRef(db, campus).doc('CS_F211').delete();
    service.isAdminForTest = false;
    await forget();
    expect((await service.fetchCourses()).single.courseCode, 'CS F211');
  });

  test('a bundle from before an upload is ignored, then replaced', () async {
    service.isAdminForTest = true;
    await service.fetchCourses();
    await pumpEventQueue();

    await CampusService.timetableRef(db, campus).doc('EEE_F111').set({
      'course_title': 'Electrical Sciences',
      'sections': <Object>[],
    });
    await setVersion('v2');
    await forget();
    expect(await service.fetchCourses(), hasLength(2));
    await pumpEventQueue();
    expect((await bundle())?['version'], 'v2');
  });

  group('a timetable for one curriculum', () {
    final admin = AdminDataService();
    setUp(() {
      service.isAdminForTest = false;
      admin.firestoreForTest = db;
      admin.invalidateAll();
    });

    Future<Set<String>> seenBy(int? batch) async {
      studentBatchForTest = batch;
      return {for (final c in await service.fetchCourses()) c.courseCode};
    }

    Future<void> addOwn(String docId, String code) => admin.saveCourse(
          campus,
          batch: 2026,
          docId: docId,
          timetableData: {'sections': <Object>[], 'total_credits': 3},
          masterData: {'course_code': code, 'title': code, 'credits': 3},
        );

    test('everyone shares one until an admin makes another', () async {
      expect(await seenBy(2026), {'CS F211'});
      await admin.startOwnTimetable(campus, 2026);
      await addOwn('CS_U211', 'CS U211');
      await admin.deleteCourse(campus, 'CS_F211', batch: 2026);

      // The same visit picks up a sign-in; the next one picks up the edit.
      await forget();
      expect(await seenBy(null), {'CS F211'});
      expect(await seenBy(2023), {'CS F211'});
      expect(await seenBy(2026), {'CS U211'});
      expect(await seenBy(2028), {'CS U211'});
      expect(await seenBy(2025), {'CS F211'});
    });

    test('an edit reaches a returning student, and removing it brings back the '
        'shared one', () async {
      await admin.startOwnTimetable(campus, 2026);
      expect(await seenBy(2026), {'CS F211'});
      await addOwn('CS_U211', 'CS U211');
      service.clearCache();
      expect(await seenBy(2026), {'CS F211', 'CS U211'});

      await admin.removeOwnTimetable(campus, 2026);
      service.clearCache();
      expect(await seenBy(2026), {'CS F211'});
      expect(await admin.hasOwnTimetable(campus, 2026), isFalse);
    });

    test('leaves the shared timetable and its version alone', () async {
      final before =
          (await CampusService.metadataDocRef(db, campus).get()).data()!;
      await admin.startOwnTimetable(campus, 2026);
      await expectLater(
          admin.deleteCourse(campus, 'CS_F211', batch: 2026), throwsStateError);
      final after =
          (await CampusService.metadataDocRef(db, campus).get()).data()!;
      expect(after['version'], before['version']);
      expect(after['lastUpdated'], before['lastUpdated']);
      expect((await CampusService.timetableRef(db, campus).get()).docs,
          hasLength(1));
    });

    test("last semester's copy no longer counts", () {
      const metadata = {
        'curricula': {
          '2026': {'term': '2026-2027_sem1', 'updatedAt': 'x'},
        },
      };
      String? stamp(int? batch, String term) =>
          CampusService.curriculumStamp(metadata, batch, term);
      expect(stamp(2026, '2026-2027_sem1'), 'x');
      expect(stamp(2026, '2026-2027_sem2'), isNull);
      expect(stamp(2025, '2026-2027_sem1'), isNull);
      expect(stamp(null, '2026-2027_sem1'), isNull);
    });
  });
}
