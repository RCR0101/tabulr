import '../../models/course.dart';
import '../../utils/course_code.dart';
import '../../utils/name_utils.dart';
import 'dart:convert';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../ui/secure_logger.dart';
import '../core/course_search_index.dart';
import 'campus_service.dart';
import 'local_cache_service.dart';
import '../../constants/app_constants.dart';
import 'server_reads.dart';

class CourseMasterEntry {
  final String courseCode;
  final String title;
  final double credits;

  /// Contact hours where the booklet publishes them instead of units — see
  /// [Course.totalCreditHours]. 0 means not published, never "same as credits".
  final double creditHours;
  final String type;

  CourseMasterEntry({
    required this.courseCode,
    required this.title,
    required this.credits,
    this.creditHours = 0,
    required this.type,
  });

  /// Whether this course is published in contact hours rather than units.
  bool get isInCreditHours => credits <= 0 && creditHours > 0;

  /// The number to show and to weight a grade by: [credits], or contact hours
  /// when there is no unit count. Label it with [isInCreditHours].
  double get effectiveCredits => credits > 0 ? credits : creditHours;

  factory CourseMasterEntry.fromMap(Map<String, dynamic> map) {
    return CourseMasterEntry(
      courseCode: map['course_code'] ?? '',
      title: readableTitle(map['title'] ?? ''),
      credits: (map['credits'] as num?)?.toDouble() ?? 0,
      creditHours: (map['credit_hours'] as num?)?.toDouble() ?? 0,
      type: map['type'] ?? 'Normal',
    );
  }
}

class CoursesMasterService {
  static final CoursesMasterService _instance = CoursesMasterService._();
  factory CoursesMasterService() => _instance;
  CoursesMasterService._();

  /// Test seam: substitute an in-memory Firestore so the real load paths can be
  /// exercised without a network. Never set from app code.
  @visibleForTesting
  FirebaseFirestore? firestoreForTest;

  FirebaseFirestore get _firestore =>
      firestoreForTest ?? FirebaseFirestore.instance;

  final LocalCacheService _localCache = LocalCacheService();

  Map<String, CourseMasterEntry> _entries = {};
  CourseSearchIndex? _search;
  CourseSearchIndex get searchIndex => _search ??= CourseSearchIndex(
    _entries.values.map((c) => (c.courseCode, c.title)),
  );

  void _replaceCatalogue(Map<String, CourseMasterEntry> entries) {
    _entries = {
      for (final entry in entries.values)
        normalizeCourseCode(entry.courseCode): entry,
    };
    _search = null;
  }
  bool _loaded = false;

  // The in-flight load, shared by concurrent callers.
  Future<void>? _inflight;

  // Older caches could contain records from the retired raw collection scan.
  String get _cacheKey => 'catalog_public_${CampusService.campusId}';

  /// Only the published bundle contains the student-facing fields.
  Future<List<Map<String, dynamic>>> _readBundle(String campusId) async {
    final doc = await _firestore
        .collection(FirestoreCollections.campuses)
        .doc(campusId)
        .collection(FirestoreCollections.catalog)
        .doc(FirestoreCollections.coursesMasterBundle)
        .read();
    final raw = doc.data()?['entriesJson'] as String?;
    if (raw == null || raw.isEmpty) return const [];
    return (jsonDecode(raw) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  /// Test seam substituting the Firestore-backed load, so the single-flight
  /// coalescing can be exercised without Firebase. Never set from app code.
  @visibleForTesting
  Future<void> Function(bool forceRefresh)? loaderForTest;

  Future<void> loadForCampus({bool forceRefresh = false}) {
    if (_loaded && !forceRefresh) return Future.value();
    // Concurrent callers share one load. Clears only its own slot, since
    // [clear] may have started a newer one.
    final existing = _inflight;
    if (existing != null) return existing;
    late final Future<void> load;
    load = (loaderForTest ?? _doLoad)(forceRefresh).whenComplete(() {
      if (identical(_inflight, load)) _inflight = null;
    });
    return _inflight = load;
  }

  /// [loadForCampus] for a page that can do without names: never throws. It
  /// waits well past a slow answer, since a page that opens first keeps the
  /// codes, but not for ever: a stuck request must not hide the timetable.
  Future<void> ready() => loadForCampus()
      .timeout(const Duration(seconds: 12))
      .catchError((Object error) {
        SecureLogger.warning('COURSES', 'Course names unavailable', {
          'error': error.toString(),
        });
      });

  Future<void> _doLoad(bool forceRefresh) async {
    final sw = Stopwatch()..start();
    var cacheHit = false;
    try {
      final campusId = CampusService.campusId;

      if (!forceRefresh) {
        var verified = true;
        final cached = await _localCache.readIfFresh(
          _cacheKey,
          metadataRef: CampusService.metadataDocRef(_firestore),
          onUnverified: () => verified = false,
        );
        if (cached != null) {
          cacheHit = true;
          // Already persisted — don't rewrite (that would reset its TTL).
          await _commit(campusId, cached, persist: false);
          // So the next caller asks again.
          if (!verified) _loaded = false;
          return;
        }
      }

      // Stamped on the persisted copy, so an upload landing mid-read is newer
      // than the copy and the next readIfFresh refetches.
      final readAt = DateTime.now();

      final docs = await _readBundle(campusId);
      // An unpublished campus can still show the timetable by course code.
      // Leave the catalogue retryable and never read administrative records.
      if (docs.isEmpty) return;
      await _commit(campusId, docs, readAt: readAt);
    } finally {
      sw.stop();
      SecureLogger.performance('fetch_courses_master', sw.elapsed, {
        'cache_hit': cacheHit,
      });
    }
  }

  /// Publishes a loaded catalogue, unless the campus changed while it was
  /// loading.
  Future<void> _commit(
    String loadedForCampus,
    List<Map<String, dynamic>> docs, {
    bool persist = true,
    DateTime? readAt,
  }) async {
    if (loadedForCampus != CampusService.campusId) return;
    _replaceCatalogue({
      for (final map in docs)
        map['course_code'] as String: CourseMasterEntry.fromMap(map)
    });
    if (persist) {
      await _localCache.write(
        'catalog_public_$loadedForCampus',
        docs,
        readAt: readAt,
      );
    }
    _loaded = true;
  }

  String getTitle(String courseCode) {
    return Course.usableTitle(courseCode, get(courseCode)?.title) ?? courseCode;
  }

  CourseMasterEntry? get(String courseCode) =>
      _entries[normalizeCourseCode(courseCode)];

  /// Repair code-only snapshots without replacing the original timetable's
  /// sections, variants or existing names (it may be from another semester).
  List<Course> fillMissingTitles(List<Course> courses) {
    if (_entries.isEmpty) return courses;
    List<Course>? updated;
    for (var i = 0; i < courses.length; i++) {
      final course = courses[i];
      final code = course.courseCode;
      if (Course.usableTitle(code, course.courseTitle) != null) continue;
      final title = getTitle(code);
      if (title == code) continue;
      updated ??= List.of(courses);
      updated[i] = course.withTitle(title);
    }
    return updated ?? courses;
  }

  List<CourseMasterEntry> get allCourses => _entries.values.toList();

  bool get isLoaded => _loaded;

  void clear() {
    _replaceCatalogue({});
    _loaded = false;
    _inflight = null;
    _localCache.invalidate(_cacheKey);
  }

  /// Fills the catalogue in-memory and marks it loaded, so widgets that read it
  /// can be tested without Firestore. Never call this from app code.
  @visibleForTesting
  void seedForTest(List<CourseMasterEntry> entries) {
    _replaceCatalogue({for (final e in entries) e.courseCode: e});
    _loaded = true;
    _inflight = null;
  }

  /// Undoes [seedForTest] without touching the on-disk cache, which
  /// [clear] would try to reach.
  @visibleForTesting
  void resetForTest() {
    _replaceCatalogue({});
    _loaded = false;
    _inflight = null;
  }
}
