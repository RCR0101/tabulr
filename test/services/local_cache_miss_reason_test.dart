import 'dart:convert';
import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:timetable_maker/services/data/local_cache_service.dart';

import '../helpers/fake_path_provider.dart';

/// readIfFresh's miss reasons feed the fetch_courses perf log, which is how
/// cache misses in production get attributed. A wrong reason sends that
/// investigation the wrong way, so each branch is pinned here.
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

  test('fresh entry is a hit', () async {
    final db = FakeFirebaseFirestore();
    await db.doc('meta/current').set({
      'lastUpdated': DateTime.now().subtract(const Duration(hours: 1)).toIso8601String()
    });
    await cache.write(key, rows);
    expect(await reasonFor(db), 'hit');
  });

  test('newer metadata is stale', () async {
    final db = FakeFirebaseFirestore();
    await cache.write(key, rows);
    await db.doc('meta/current').set({
      'lastUpdated': DateTime.now().add(const Duration(minutes: 1)).toIso8601String()
    });
    expect(await reasonFor(db), 'stale');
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
