import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:timetable_maker/repositories/prerequisites_repository.dart';
import 'package:timetable_maker/services/data/local_cache_service.dart';

import '../helpers/fake_path_provider.dart';

/// The prerequisites load path and its cache. The collection is deleted between
/// loads, so only the cache can answer the second one. resetInMemoryCache()
/// forces the read through to disk.

void main() {
  late Directory tempDir;

  // One directory for the whole file: LocalCacheService remembers it on first
  // use.
  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('prereq_cache_test');
    PathProviderPlatform.instance = FakePathProvider(tempDir.path);
  });

  tearDownAll(() async {
    if (tempDir.existsSync()) await tempDir.delete(recursive: true);
  });

  setUp(() async {
    await LocalCacheService().invalidate('prerequisites');
    PrerequisitesRepository().resetInMemoryCache();
  });

  CollectionReference<Map<String, dynamic>> coursesOf(
          FakeFirebaseFirestore db) =>
      db.collection('reference').doc('prerequisites').collection('courses');

  Future<void> addCourse(FakeFirebaseFirestore db, String code) async {
    // Firestore forbids nested arrays, so groups is a list of maps.
    await coursesOf(db).doc(code.replaceAll(' ', '_')).set({
      'course_code': code,
      'has_prerequisites': true,
      'groups': [
        {
          'options': [
            {'course_code': 'CS F111', 'type': 'pre'}
          ]
        }
      ],
    });
  }

  Future<void> bumpMarker(FakeFirebaseFirestore db, {DateTime? at}) async {
    await db.collection('reference').doc('prerequisites').set(
      {'lastUpdated': (at ?? DateTime.now()).toIso8601String()},
      SetOptions(merge: true),
    );
  }

  Future<FakeFirebaseFirestore> seed({int courses = 40}) async {
    final db = FakeFirebaseFirestore();
    for (var i = 0; i < courses; i++) {
      await addCourse(db, 'CS F${100 + i}');
    }
    await bumpMarker(db);
    return db;
  }

  test('the freshness marker lives on the parent of the courses collection',
      () async {
    // firestore.rules has no rule for a top-level `metadata`, though a fake
    // accepts it.
    final db = await seed(courses: 3);
    final marker = await db.collection('reference').doc('prerequisites').get();

    expect(marker.exists, isTrue);
    expect(marker.data()!['lastUpdated'], isNotNull);
  });

  test('a second load is served from cache, not another collection scan',
      () async {
    final db = await seed(courses: 40);
    final repo = PrerequisitesRepository()..firestoreForTest = db;
    expect((await repo.getCoursesWithPrerequisites()).length, 40);

    // Wipe the source and drop the in-memory tier. Anything returned now can
    // only have come off disk.
    for (final d in (await coursesOf(db).get()).docs) {
      await d.reference.delete();
    }
    repo.resetInMemoryCache();

    expect((await repo.getCoursesWithPrerequisites()).length, 40,
        reason: 'the persistent cache was not used');
  });

  test('a bumped marker invalidates the cache', () async {
    final db = await seed(courses: 5);
    final repo = PrerequisitesRepository()..firestoreForTest = db;
    expect((await repo.getCoursesWithPrerequisites()).length, 5);

    await addCourse(db, 'CS F999');
    await bumpMarker(db, at: DateTime.now().add(const Duration(hours: 1)));
    repo.resetInMemoryCache();

    expect((await repo.getCoursesWithPrerequisites()).length, 6,
        reason: 'a newer marker must force a refetch');
  });

  test('a load that began before an edit is not kept', () async {
    final db = await seed(courses: 5);
    final repo = PrerequisitesRepository()..firestoreForTest = db;
    final slow = repo.getCoursesWithPrerequisites();
    await repo.deleteCoursePrerequisites((await coursesOf(db).get()).docs.first.data()['course_code'] as String);
    await slow;

    expect((await repo.getCoursesWithPrerequisites()).length, 4);
    repo.resetInMemoryCache();
    expect((await repo.getCoursesWithPrerequisites()).length, 4);
  });

  test('an unbumped marker keeps serving the cache', () async {
    final db = await seed(courses: 5);
    final repo = PrerequisitesRepository()..firestoreForTest = db;
    expect((await repo.getCoursesWithPrerequisites()).length, 5);

    // New course, marker untouched: the client has no way to know, and must
    // keep its cache rather than rescanning on every load.
    await addCourse(db, 'CS F999');
    repo.resetInMemoryCache();

    expect((await repo.getCoursesWithPrerequisites()).length, 5);
  });
}
