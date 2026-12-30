import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/campus_service.dart';
import 'package:timetable_maker/services/data/course_data_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/data/local_cache_service.dart';
import 'package:timetable_maker/services/data/server_reads.dart';
import 'package:timetable_maker/services/data/timetable_storage_service.dart';

import '../helpers/fake_path_provider.dart';
import '../helpers/test_data.dart';

class _Auth extends Mock implements FirebaseAuth {}
class _User extends Mock implements User {}

/// Every read fails with [code], except for documents [up] still answers.
class _Down extends Fake implements FirebaseFirestore {
  _Down(this.code, {this.up});
  final String code;
  final DocumentReference<Map<String, dynamic>>? up;
  int scans = 0;
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) => _DownList(this, path);
  @override
  DocumentReference<Map<String, dynamic>> doc(String path) => _DownDoc(this, path);
  Never fail() => throw FirebaseException(plugin: 'firestore', code: code);
}

// ignore: subtype_of_sealed_class
class _DownList extends Fake implements CollectionReference<Map<String, dynamic>> {
  _DownList(this.db, this.path);
  final _Down db;
  @override
  final String path;
  @override
  DocumentReference<Map<String, dynamic>> doc([String? id]) => _DownDoc(db, '$path/$id');
  @override
  Query<Map<String, dynamic>> limit(int limit) => this;
  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    db.scans++;
    db.fail();
  }
}

// ignore: subtype_of_sealed_class
class _DownDoc extends Fake implements DocumentReference<Map<String, dynamic>> {
  _DownDoc(this.db, this.path);
  final _Down db;
  @override
  final String path;
  @override
  FirebaseFirestore get firestore => db;
  @override
  CollectionReference<Map<String, dynamic>> collection(String name) => _DownList(db, '$path/$name');
  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) async =>
      path == db.up?.path ? db.up!.get() : db.fail();
}

/// The timetable changed on the server between being read and being written.
class _Beaten extends Fake implements FirebaseFirestore {
  _Beaten(this.db);
  final FirebaseFirestore db;
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) => db.collection(path);
  @override
  DocumentReference<Map<String, dynamic>> doc(String path) => db.doc(path);
  @override
  Future<T> runTransaction<T>(TransactionHandler<T> handler, {Duration timeout = Duration.zero, int maxAttempts = 5}) async => false as T;
}

/// What a returning student sees when the server is down or out of quota: on
/// the web nothing of Firestore's own survives a reload.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = TimetableService();
  final storage = TimetableStorageService();
  final courses = CourseDataService();
  final titles = CoursesMasterService();
  late FakeFirebaseFirestore db;
  late _User user;

  void server(FirebaseFirestore to) {
    storage.firestoreForTest = to;
    courses.firestoreForTest = to;
    titles.firestoreForTest = to;
  }

  /// A new visit: whatever was only in memory is gone.
  void reload(FirebaseFirestore to) {
    server(to);
    service.invalidateCache();
    courses.clearCache();
    titles.resetForTest();
    ConnectionWatch.resetForTest();
  }

  Future<void> catalogue(String version, List<String> sections) async {
    await CampusService.metadataDocRef(db, 'hyderabad').set({'version': version, 'lastUpdated': version});
    await CampusService.timetableRef(db, 'hyderabad').doc('CS_F211').set({
      'course_title': 'DSA',
      'sections': [for (final s in sections) makeSection(sectionId: s).toJson()],
    });
    await db.doc('campuses/hyderabad/catalog/courses_master').set({
      'entriesJson': jsonEncode([
        {'course_code': 'CS F211', 'title': 'Data Structures'},
      ]),
    });
  }

  setUp(() async {
    installFakePathProvider('server_down');
    SharedPreferences.setMockInitialValues({});
    await LocalCacheService().invalidateAll();
    db = FakeFirebaseFirestore();
    final auth = _Auth();
    user = _User();
    when(() => user.uid).thenReturn('account');
    when(() => auth.currentUser).thenReturn(user);
    AuthService().authForTest = auth;
    courses.isAdminForTest = false;
    await CampusService.setCampus(Campus.hyderabad);
    await catalogue('v1', ['L1', 'L2']);
    reload(db);
  });
  tearDown(() {
    ConnectionWatch.resetForTest();
    storage.firestoreForTest = null;
    courses
      ..firestoreForTest = null
      ..isAdminForTest = null;
    titles.firestoreForTest = null;
    AuthService().authForTest = null;
  });

  Future<Timetable> visit({String section = 'L2'}) async {
    final week = makeTimetable(courses: [makeCourse()], selectedSections: [makeSelectedSection(courseCode: 'CS F211', sectionId: section)]);
    expect(await storage.saveTimetable(week), isTrue);
    await titles.loadForCampus();
    await service.getAllTimetables();
    return week;
  }

  for (final code in ['resource-exhausted', 'unavailable']) {
    test('$code: the week, its courses and titles are still there', () async {
      final week = await visit();
      reload(_Down(code));
      await titles.loadForCampus();
      expect(titles.getTitle('CS F211'), 'Data Structures');
      expect(titles.isLoaded, isFalse, reason: 'the next caller must ask again');
      final list = await service.getAllTimetables();
      expect(list.single.id, week.id);
      expect(list.single.cloudRevision, week.cloudRevision);
      expect(list.single.availableCourses, isNotEmpty);
      final open = (await service.getTimetableById(week.id))!;
      expect(open.selectedSections.single.sectionId, 'L2');
      expect(open.availableCourses.single.courseTitle, 'Data Structures');
      expect(ConnectionWatch.isLost, isTrue, reason: 'nothing would notice the server coming back');

      reload(db);
      expect((await service.getAllTimetables()).single.id, week.id);
      expect(courses.isUnverified, isFalse);
    }, timeout: const Timeout(Duration(seconds: 60)));
  }

  test('an older course list takes nothing off a timetable', () async {
    await visit(section: 'L1');
    // Changed on another device after a new upload; this one saw only the week.
    final newer = makeTimetable(courses: [makeCourse()], selectedSections: [
      makeSelectedSection(courseCode: 'CS F211', sectionId: 'L9'), makeSelectedSection(courseCode: 'CS F999'),
    ]);
    storage.firestoreForTest = db;
    newer.cloudRevision = (await storage.getAllTimetables()).single.cloudRevision;
    expect(await storage.saveTimetable(newer), isTrue);
    reload(_Down('resource-exhausted'));
    final open = (await service.getTimetableById(newer.id))!;
    expect(open.reconciliation, isNull);
    expect(open.selectedSections.map((s) => '${s.courseCode} ${s.sectionId}'), ['CS F211 L9', 'CS F999 L1']);
  });

  test('a failed read is never shown as no timetables, or as someone else\'s', () async {
    reload(_Down('resource-exhausted'));
    await expectLater(service.getAllTimetables(), throwsA(anything));
    reload(db);
    await visit();
    when(() => user.uid).thenReturn('another');
    reload(_Down('resource-exhausted'));
    await expectLater(service.getAllTimetables(), throwsA(anything));
  });

  test('a refused or deleted week does not come back', () async {
    final week = await visit();
    reload(_Down('permission-denied'));
    await expectLater(service.getAllTimetables(), throwsA(anything));
    reload(db);
    expect(await storage.deleteTimetableById(week.id), isTrue);
    reload(_Down('resource-exhausted'));
    expect(await storage.getTimetableById(week.id, onCache: () {}), isNull);
  });

  test('an outage is not answered with hundreds more reads', () async {
    final half = _Down('unavailable', up: CampusService.metadataDocRef(db, 'hyderabad'));
    reload(half);
    await expectLater(courses.fetchCourses(), throwsA(anything));
    expect(half.scans, 0);
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('signing out clears the copy', () async {
    await visit();
    await AuthService().forgetAccount();
    reload(_Down('resource-exhausted'));
    await expectLater(service.getAllTimetables(), throwsA(anything));
  });

  test('a timetable still opens when another tab saves it at the same moment', () async {
    final open = await visit(section: 'L1');
    await catalogue('v2', ['L2']);
    reload(_Beaten(db));
    courses.firestoreForTest = db;
    titles.firestoreForTest = db;
    final fresh = await service.getTimetableById(open.id);
    expect(fresh!.reconciliation!.hasChanges, isTrue);
  });

  test('a new course list is not mistaken for another device', () async {
    final open = await visit(section: 'L1');
    await catalogue('v2', ['L2']);
    reload(db);
    final fresh = (await service.getTimetableById(open.id))!;
    expect(fresh.reconciliation!.hasChanges, isTrue);
    expect(fresh.replacedRevision, open.cloudRevision);
    // The page still open on the old copy takes the new revision, and saves.
    final edited = open.copyWith(updatedAt: DateTime.now(), name: 'Edited')..cloudRevision = fresh.cloudRevision;
    expect(await storage.saveTimetable(edited), isTrue);
    // One that did not is a real conflict.
    await expectLater(storage.saveTimetable(open), throwsA(isA<TimetableConflict>()));
  });
}
