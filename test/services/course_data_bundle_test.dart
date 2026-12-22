import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/services/data/campus_service.dart';
import 'package:timetable_maker/services/data/course_data_service.dart';
import 'package:timetable_maker/services/data/local_cache_service.dart';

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
}
