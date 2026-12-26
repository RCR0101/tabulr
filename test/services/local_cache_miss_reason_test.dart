import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:timetable_maker/services/data/local_cache_service.dart';
import 'package:timetable_maker/services/data/server_reads.dart';

import '../helpers/fake_path_provider.dart';

/// Perf logs use these reasons to explain cache misses.
void main() {
  late Directory tempDir;
  final cache = LocalCacheService();
  const key = 'miss_reason_test';

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('miss_reason_test');
    PathProviderPlatform.instance = FakePathProvider(tempDir.path);
  });
  tearDownAll(() => tempDir.delete(recursive: true));
  setUp(() => cache.invalidate(key));

  Future<String?> reasonFor(FakeFirebaseFirestore db) async {
    String? reason;
    final data = await cache.readIfFresh(key,
        metadataRef: db.doc('meta/current'), onMiss: (r) => reason = r);
    if (data != null) expect(reason, isNull, reason: 'a hit reported a miss');
    return data == null ? reason : 'hit';
  }

  final rows = [
    {'a': 1}
  ];

  test('nothing stored is empty', () async {
    expect(await reasonFor(FakeFirebaseFirestore()), 'empty');
  });

  /// What every service does: ask the marker, then fetch and save.
  Future<void> load(FakeFirebaseFirestore db) async {
    await reasonFor(db);
    await cache.write(key, rows, readAt: DateTime.now());
  }

  Future<void> mark(FakeFirebaseFirestore db, Object stamp) =>
      db.doc('meta/current').set({'lastUpdated': stamp});

  test('fresh entry is a hit', () async {
    final db = FakeFirebaseFirestore();
    await mark(db, 'a');
    await load(db);
    expect(await reasonFor(db), 'hit');
  });

  test('a moved marker is stale, whatever the clocks say', () async {
    final db = FakeFirebaseFirestore();
    await mark(db, DateTime.now().toIso8601String());
    await load(db);
    // An admin whose clock runs behind, or a student whose clock runs ahead.
    await mark(db, DateTime.now().subtract(const Duration(days: 1)).toIso8601String());
    expect(await reasonFor(db), 'stale');
    await load(db);
    expect(await reasonFor(db), 'hit');
    await mark(db, Timestamp.now());
    expect(await reasonFor(db), 'stale');
  });

  test('a marker made for the first time is stale', () async {
    final db = FakeFirebaseFirestore();
    await load(db);
    expect(await reasonFor(db), 'hit');
    await mark(db, 'a');
    expect(await reasonFor(db), 'stale');
  });

  test('data read before the marker is not vouched for', () async {
    final db = FakeFirebaseFirestore();
    await mark(db, 'a');
    final readAt = DateTime.now().subtract(const Duration(seconds: 1));
    await mark(db, 'b');
    await reasonFor(db);
    await cache.write(key, rows, readAt: readAt);
    expect(await reasonFor(db), 'stale');
  });

  test("an answer from the browser's own copy is not saved", () async {
    final db = FakeFirebaseFirestore();
    await reasonFor(db);
    final readAt = DateTime.now();
    OfflineAnswers.last = DateTime.now();
    addTearDown(() => OfflineAnswers.last = null);
    await cache.write(key, rows, readAt: readAt);
    expect(await reasonFor(db), 'empty');
  });

  test('a copy from before stamps were kept is stale', () async {
    final file = File('${tempDir.path}/firestore_cache/$key.json');
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode({
      'cachedAt': DateTime.now().toIso8601String(),
      'data': rows,
    }));
    expect(await reasonFor(FakeFirebaseFirestore()), 'stale');
  });

  test('entry older than the TTL is expired', () async {
    final file = File('${tempDir.path}/firestore_cache/$key.json');
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode({
      'cachedAt': DateTime.now().subtract(const Duration(hours: 73)).toIso8601String(),
      'data': rows,
    }));
    expect(await reasonFor(FakeFirebaseFirestore()), 'expired');
  });

  test('corrupt entry is error', () async {
    final file = File('${tempDir.path}/firestore_cache/$key.json');
    await file.parent.create(recursive: true);
    await file.writeAsString('{not json');
    expect(await reasonFor(FakeFirebaseFirestore()), 'error');
  });
}
