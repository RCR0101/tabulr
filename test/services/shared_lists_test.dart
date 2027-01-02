import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:timetable_maker/services/data/local_cache_service.dart';

import '../helpers/fake_path_provider.dart';

/// Lists kept as one document (functions/bundles.js). The rule that matters: a
/// copy made before the last edit is never shown, and the rows are read instead.
void main() {
  late Directory tempDir;
  final cache = LocalCacheService();
  const key = 'shared_list_test';

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('shared_lists_test');
    PathProviderPlatform.instance = FakePathProvider(tempDir.path);
  });
  tearDownAll(() => tempDir.delete(recursive: true));
  setUp(() => cache.invalidate(key));

  /// What every service does. Says where the rows came from.
  Future<String> load(FakeFirebaseFirestore db, {bool keep = true}) async {
    final saved = await cache.readIfFresh(key, metadataRef: db.doc('meta/list'));
    if (saved != null) return 'saved ${saved.first['from']}';
    final rows = await cache.readShared(
      key,
      firestore: db,
      bundle: 'list',
      scan: () async => [{'from': 'rows'}],
      keep: () => keep,
    );
    return '${rows.first['from']}';
  }

  Future<void> mark(FakeFirebaseFirestore db, Object? stamp) =>
      db.doc('meta/list').set({'lastUpdated': stamp});
  Future<void> bundle(FakeFirebaseFirestore db, Object? stamp, {String? json}) =>
      db.doc('bundles/list').set({
        'stamp': stamp,
        'json': json ?? jsonEncode([{'from': 'bundle'}]),
      });

  test('one document answers, and is saved for next time', () async {
    final db = FakeFirebaseFirestore();
    await mark(db, 'a');
    await bundle(db, 'a');
    expect(await load(db), 'bundle');
    expect(await load(db), 'saved bundle');
  });

  test('a copy from before an edit is never shown', () async {
    final db = FakeFirebaseFirestore();
    await mark(db, 'b');
    await bundle(db, 'a');
    expect(await load(db), 'rows');
    await bundle(db, 'b');
    expect(await load(db), 'saved rows');
    await mark(db, 'c');
    expect(await load(db), 'rows');
  });

  test('markers that are times match too', () async {
    // rebuildSchedules writes a Timestamp; the app's own edits write text.
    final db = FakeFirebaseFirestore();
    final at = Timestamp(1798103715, 366612000);
    await mark(db, at);
    await bundle(db, at);
    expect(await load(db), 'bundle');
    await mark(db, Timestamp(1798103715, 366613000));
    expect(await load(db), 'rows');
  });

  test('no marker, no copy or a broken copy means the rows', () async {
    final db = FakeFirebaseFirestore();
    await bundle(db, null);
    expect(await load(db), 'rows');
    await cache.invalidate(key);
    await mark(db, 'a');
    await db.doc('bundles/list').delete();
    expect(await load(db), 'rows');
    await cache.invalidate(key);
    await bundle(db, 'a', json: '{not json');
    expect(await load(db), 'rows');
  });

  test('an empty list is an answer', () async {
    final db = FakeFirebaseFirestore();
    await mark(db, 'a');
    await bundle(db, 'a', json: '[]');
    await cache.readIfFresh(key, metadataRef: db.doc('meta/list'));
    final rows = await cache.readShared(key, firestore: db, bundle: 'list',
        scan: () async => fail('read every row of an empty list'));
    expect(rows, isEmpty);
  });

  test('a load that was overtaken by an edit is not saved', () async {
    final db = FakeFirebaseFirestore();
    await mark(db, 'a');
    await bundle(db, 'a');
    expect(await load(db, keep: false), 'bundle');
    expect(await load(db), 'bundle');
  });

  group('room in the browser', () {
    String saved(String at, int length) =>
        jsonEncode({'cachedAt': at, 'data': ''}).padRight(length, ' ');

    test('the oldest copies go first, and only as many as needed', () {
      final copies = {
        'new': saved('2027-01-02T10:00:00.000', 500),
        'old': saved('2026-12-01T10:00:00.000', 500),
        'mid': saved('2026-12-20T10:00:00.000', 500),
      };
      expect(LocalCacheService.oldestOver(1500, copies), isEmpty);
      expect(LocalCacheService.oldestOver(1000, copies), ['old']);
      expect(LocalCacheService.oldestOver(600, copies), ['old', 'mid']);
      expect(LocalCacheService.oldestOver(0, copies), ['old', 'mid', 'new']);
    });

    test('text outside Latin-1 weighs double, as in Safari', () {
      expect(LocalCacheService.weight('abcé'), 4);
      expect(LocalCacheService.weight('abc–'), 8);
    });
  });
}
