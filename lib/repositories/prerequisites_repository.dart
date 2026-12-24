import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../services/ui/secure_logger.dart';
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
    return _inflight ??= _fetchAll().whenComplete(() => _inflight = null);
  }

  Future<List<CoursePrerequisites>> _fetchAll() async {
    final cached = await _localCache.readIfFresh(
      _cacheKey,
      metadataRef: _metadataRef,
    );
    if (cached != null) {
      _cache = cached
          .map((m) => CoursePrerequisites.fromMap(m))
          .toList();
      return _cache!;
    }

    final readAt = DateTime.now();
    final snapshot = await _prereqsRef.read();
    final rawDocs = snapshot.docs.map((doc) => doc.data()).toList();
    _cache = rawDocs
        .map((m) => CoursePrerequisites.fromMap(m))
        .toList();
    await _localCache.write(_cacheKey, rawDocs, readAt: readAt);
    return _cache!;
  }

  void clearCache() {
    _cache = null;
    _localCache.invalidate(_cacheKey);
  }

  /// Drops the in-memory cache only, so tests can reach the on-disk one.
  @visibleForTesting
  void resetInMemoryCache() => _cache = null;


  /// Create or replace a course's prerequisites (admin). Bumps the freshness
  /// marker so other devices refresh, and clears the local cache.
  Future<void> saveCoursePrerequisites(CoursePrerequisites course) async {
    await _prereqsRef.doc(courseCodeToDocId(course.courseCode)).set(course.toMap());
    await _bumpMetadata();
    clearCache();
  }

  Future<void> deleteCoursePrerequisites(String courseCode) async {
    await _prereqsRef.doc(courseCodeToDocId(courseCode)).delete();
    await _bumpMetadata();
    clearCache();
  }

  /// Best-effort: a failed freshness bump must not fail the save.
  Future<void> _bumpMetadata() async {
    try {
      await _metadataRef.set(
        {'lastUpdated': DateTime.now().toIso8601String()},
        SetOptions(merge: true),
      );
    } catch (e) {
      SecureLogger.warning('PREREQ_REPO', 'Metadata freshness bump failed (non-fatal)', {'error': e.toString()});
    }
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

  Future<List<CoursePrerequisites>> getFilteredCourses({
    bool? hasPrerequisites,
    int limit = 100,
  }) async {
    final all = await _loadAll();
    var filtered = all.toList();
    if (hasPrerequisites != null) {
      filtered = filtered.where((c) => c.hasPrerequisites == hasPrerequisites).toList();
    }
    return filtered.take(limit).toList();
  }

  Future<List<CoursePrerequisites>> getCoursesByDepartment(
    String departmentCode,
    {int limit = 50}
  ) async {
    final deptLower = departmentCode.toLowerCase();
    final all = await _loadAll();
    return all
        .where((c) => c.courseCode.toLowerCase().startsWith('$deptLower '))
        .take(limit)
        .toList();
  }
}
