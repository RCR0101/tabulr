import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../constants/app_constants.dart';
import '../models/prerequisite.dart';
import '../services/data/courses_master_service.dart';
import '../services/data/local_cache_service.dart';
import '../utils/course_code.dart';
import '../services/data/server_reads.dart';

/// Reads the prerequisite catalogue, cached in memory and on disk.
class PrerequisitesRepository {
  static final PrerequisitesRepository _instance =
      PrerequisitesRepository._internal();
  factory PrerequisitesRepository() => _instance;
  PrerequisitesRepository._internal();

  /// Test seam: an in-memory Firestore. Resolved on use, so touching this class
  /// doesn't need Firebase up.
  @visibleForTesting
  FirebaseFirestore? firestoreForTest;

  FirebaseFirestore get _firestore =>
      firestoreForTest ?? FirebaseFirestore.instance;
  final LocalCacheService _localCache = LocalCacheService();

  static const _cacheKey = 'prerequisites';

  CollectionReference<Map<String, dynamic>> get _prereqsRef =>
      _firestore.collection(FirestoreCollections.reference).doc(FirestoreCollections.prerequisites).collection(FirestoreCollections.courses);

  /// Freshness marker for the local cache. Must stay under
  /// `reference/prerequisites`: a path no rule matches is denied, which reads
  /// as a stale cache and rescans the whole collection.
  DocumentReference<Map<String, dynamic>> get _metadataRef =>
      _firestore
          .collection(FirestoreCollections.reference)
          .doc(FirestoreCollections.prerequisites);

  List<CoursePrerequisites>? _cache;
  Future<List<CoursePrerequisites>>? _inflight;

  /// Single-flight: the search box calls this per keystroke, and before the
  /// first load lands each call used to start its own full collection scan.
  Future<List<CoursePrerequisites>> _loadAll() {
    if (_cache != null) return Future.value(_cache!);
    final running = _inflight;
    if (running != null) return running;
    late final Future<List<CoursePrerequisites>> load;
    load = _fetchAll().whenComplete(() {
      if (identical(_inflight, load)) _inflight = null;
    });
    return _inflight = load;
  }

  /// Moves on every edit, so a load from before one is not kept.
  int _generation = 0;

  Future<List<CoursePrerequisites>> _fetchAll() async {
    final generation = _generation;
    List<CoursePrerequisites> keep(List<Map<String, dynamic>> rows) {
      final all = rows.map(CoursePrerequisites.fromMap).toList();
      if (generation == _generation) _cache = all;
      return all;
    }

    final cached = await _localCache.readIfFresh(
      _cacheKey,
      metadataRef: _metadataRef,
    );
    if (cached != null) {
      return keep(cached);
    }

    final readAt = DateTime.now();
    final snapshot = await _prereqsRef.read();
    final rawDocs = snapshot.docs.map((doc) => doc.data()).toList();
    await _localCache.write(_cacheKey, rawDocs, readAt: readAt);
    return keep(rawDocs);
  }

  void clearCache() {
    _generation++;
    _inflight = null;
    _cache = null;
    _localCache.invalidate(_cacheKey);
  }

  /// Drops the in-memory cache only, so tests can reach the on-disk one.
  @visibleForTesting
  void resetInMemoryCache() => _cache = null;


  /// Create or replace a course's prerequisites (admin).
  Future<void> saveCoursePrerequisites(CoursePrerequisites course) => _write(
    (b) => b.set(
      _prereqsRef.doc(courseCodeToDocId(course.courseCode)),
      course.toMap(),
    ),
  );

  Future<void> deleteCoursePrerequisites(String courseCode) =>
      _write((b) => b.delete(_prereqsRef.doc(courseCodeToDocId(courseCode))));

  /// Moves the freshness marker in the same write, so other devices refetch.
  Future<void> _write(void Function(WriteBatch batch) edit) async {
    final batch = _firestore.batch();
    edit(batch);
    batch.set(_metadataRef, {
      'lastUpdated': DateTime.now().toUtc().toIso8601String(),
    }, SetOptions(merge: true));
    await batch.commit();
    clearCache();
  }

  Future<List<CoursePrerequisites>> searchCourses(String query) async {
    if (query.isEmpty) return [];

    final lowercaseQuery = query.toLowerCase().trim();
    final all = await _loadAll();

    final results = all.where((course) {
      final codeLower = course.courseCode.toLowerCase();
      final titleLower = CoursesMasterService().getTitle(course.courseCode).toLowerCase();

      if (codeLower == lowercaseQuery) return true;
      if (codeLower.startsWith(lowercaseQuery)) return true;
      if (titleLower.contains(lowercaseQuery)) return true;
      return false;
    }).toList();

    results.sort((a, b) {
      final aCodeLower = a.courseCode.toLowerCase();
      final bCodeLower = b.courseCode.toLowerCase();

      final aExact = aCodeLower == lowercaseQuery;
      final bExact = bCodeLower == lowercaseQuery;
      if (aExact && !bExact) return -1;
      if (!aExact && bExact) return 1;

      final aStartsWith = aCodeLower.startsWith(lowercaseQuery);
      final bStartsWith = bCodeLower.startsWith(lowercaseQuery);
      if (aStartsWith && !bStartsWith) return -1;
      if (!aStartsWith && bStartsWith) return 1;

      return a.courseCode.compareTo(b.courseCode);
    });

    return results.take(25).toList();
  }

  Future<CoursePrerequisites?> getCoursePrerequisites(String courseCode) async {
    try {
      final normalized = courseCodeToDocId(courseCode);
      final cached = _cache ?? await _loadAll();
      for (final c in cached) {
        if (courseCodeToDocId(c.courseCode) == normalized) return c;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  Future<List<CoursePrerequisites>> getCoursesWithPrerequisites() async {
    final all = await _loadAll();
    return all.where((c) => c.hasPrerequisites).toList();
  }

  Future<List<CoursePrerequisites>> getAllCourses({int limit = 200}) async {
    final all = await _loadAll();
    return all.take(limit).toList();
  }
}
