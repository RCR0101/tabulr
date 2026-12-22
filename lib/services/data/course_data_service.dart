import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../../constants/app_constants.dart';
import '../../models/course.dart';
import 'admin_service.dart';
import 'campus_service.dart';
import 'courses_master_service.dart';
import 'local_cache_service.dart';
import '../ui/secure_logger.dart';
import '../../utils/course_code.dart';

class CourseDataService {
  static final CourseDataService _instance = CourseDataService._internal();
  factory CourseDataService() => _instance;
  CourseDataService._internal() {
    // Listen for campus changes and clear cache
    CampusService.campusChangeStream.listen((_) {
      clearCache();
    });
  }

  /// Test seam: substitute an in-memory Firestore so the real load paths can be
  /// exercised without a network. Never set from app code.
  ///
  /// Resolved on use rather than held as a field: an eager initializer demands
  /// Firebase be up the moment anything touches this class, including paths
  /// that only read the in-memory cache.
  @visibleForTesting
  FirebaseFirestore? firestoreForTest;

  FirebaseFirestore get _firestore =>
      firestoreForTest ?? FirebaseFirestore.instance;
  final LocalCacheService _localCache = LocalCacheService();

  // Campus-aware cache for courses
  List<Course>? _cachedCourses;
  DateTime? _lastFetchTime;
  Campus? _cachedCampus;
  String? _cachedVersion;
  Completer<List<Course>>? _loadCompleter;

  /// The campus [_loadCompleter] is loading. A caller for another campus must
  /// not join it: it would be handed the wrong campus's courses.
  Campus? _loadCampus;

  /// Key used to stash the doc id inside the cached payload so [Course.fromJson]
  /// can be given the same courseCode it would get from the live doc.
  static const _codeKey = '__code';

  Course _courseFromCached(Map<String, dynamic> map) {
    final code = map[_codeKey] as String? ?? '';
    return Course.fromJson(
      map,
      courseCode: code,
      resolvedTitle: CoursesMasterService().getTitle(code),
    );
  }

  /// Builds Course objects in batches, handing a frame back between them so a
  /// ~2,800-entry catalog parse doesn't block the UI thread in one 100-400ms
  /// burst on first load. No isolate: [_courseFromCached] reads the
  /// [CoursesMasterService] singleton, which an isolate cannot see, and web has
  /// no isolates regardless — cooperative yielding is what works on both.
  Future<List<Course>> _coursesFromCachedChunked(
    List<Map<String, dynamic>> maps,
  ) async {
    const chunkSize = 200;
    final courses = <Course>[];
    for (var i = 0; i < maps.length; i++) {
      courses.add(_courseFromCached(maps[i]));
      if ((i + 1) % chunkSize == 0 && i + 1 < maps.length) {
        await Future<void>.delayed(Duration.zero);
      }
    }
    return courses;
  }

  /// Fetch courses with pagination support
  Future<List<Course>> fetchCoursesWithPagination({
    DocumentSnapshot? startAfter,
    int limit = 100,
  }) async {
    try {
      Query query = CampusService.timetableRef(_firestore)
          .limit(limit);
      
      if (startAfter != null) {
        query = query.startAfterDocument(startAfter);
      }
      
      final QuerySnapshot snapshot = await query.get();

      final courses = <Course>[];
      for (int i = 0; i < snapshot.docs.length; i++) {
        try {
          final doc = snapshot.docs[i];
          final data = doc.data() as Map<String, dynamic>;
          final code = docIdToCourseCode(doc.id);
          final title = CoursesMasterService().getTitle(code);
          final course = Course.fromJson(data, courseCode: code, resolvedTitle: title);
          courses.add(course);
        } catch (e) {
          // Skip unparseable course at index $i
        }
      }

      return courses;
    } catch (e) {
      throw Exception('Failed to fetch courses: $e');
    }
  }

  /// Fetch all courses from Firestore using pagination (optimized)
  Future<List<Course>> fetchCourses() async {
    final perfSw = Stopwatch()..start();
    bool cacheHit = false;
    String? missReason;
    try {
      final currentCampus = CampusService.currentCampus;

      // Check if cache is valid by comparing version with database
      final cacheValid = await _isCacheValid(currentCampus);

      if (cacheValid && _cachedCourses != null) {
        cacheHit = true;
        return _cachedCourses!;
      }
      
      if (_loadCompleter != null && _loadCampus == currentCampus) {
        return _loadCompleter!.future;
      }

      // Everything below is pinned to [currentCampus]. A campus switch
      // mid-load starts a second load; this one still finishes and persists
      // under its own campus's key, but only touches the in-memory cache if
      // its campus is still the current one.
      final completer = _loadCompleter = Completer<List<Course>>();
      _loadCampus = currentCampus;
      final campusId = currentCampus.code;
      // Persistent cache key. The in-memory cache only survives one session;
      // this one survives page reloads, which is what actually drives reads.
      final cacheKey = 'courses_$campusId';
      bool stillCurrent() => CampusService.currentCampus == currentCampus;
      void release() {
        if (identical(_loadCompleter, completer)) _loadCompleter = null;
      }

      try {
        // Persistent cache first: costs 1 metadata read instead of a full
        // collection scan. Survives page reloads, which is where the read
        // volume was coming from.
        // readIfFresh already fetches the metadata doc to judge staleness, so
        // take the version from that snapshot. This used to call
        // _getCurrentMetadata() right after — two serial reads for one field.
        Map<String, dynamic>? freshMetadata;
        final cachedMaps = await _localCache.readIfFresh(
          cacheKey,
          metadataRef: CampusService.metadataDocRef(_firestore, campusId),
          // Every writer of the timetable moves this stamp, so a copy it says
          // is current stays good however old it is.
          maxAgeHours: 24 * 60,
          onMetadata: (m) => freshMetadata = m,
          onMiss: (r) => missReason = r,
        );
        if (cachedMaps != null && cachedMaps.isNotEmpty) {
          final cachedCourses = await _coursesFromCachedChunked(cachedMaps);
          if (stillCurrent()) {
            _cachedCourses = cachedCourses;
            _lastFetchTime = DateTime.now();
            _cachedCampus = currentCampus;
            _cachedVersion = freshMetadata?['version'] as String?;
          }
          cacheHit = true;
          completer.complete(cachedCourses);
          release();
          return cachedCourses;
        }

        // Cold load. Cursor pagination is serial, so the old 100-doc page size
        // meant 4 round trips plus an empty probe for a ~400-course catalogue.
        // The page size now exceeds it, making this one trip; the read count is
        // unchanged either way. The loop stays so growth degrades gracefully.
        final metadataFuture = freshMetadata != null
            ? Future.value(freshMetadata)
            : _getCurrentMetadata(currentCampus);
        // The cache is stamped with when this read began, not when it ended:
        // an upload landing mid-scan is newer than the stamp, so the next
        // readIfFresh refetches instead of trusting a pre-upload copy.
        final readAt = DateTime.now();

        final version = (await metadataFuture)?['version'] as String?;
        final bundled = await _readBundle(campusId, version);
        if (bundled != null) {
          final courses = await _coursesFromCachedChunked(bundled);
          if (stillCurrent()) {
            _cachedCourses = courses;
            _lastFetchTime = DateTime.now();
            _cachedCampus = currentCampus;
            _cachedVersion = version;
          }
          await _localCache.write(cacheKey, bundled, readAt: readAt);
          completer.complete(courses);
          release();
          return courses;
        }

        final allCourses = <Course>[];
        final rawDocs = <Map<String, dynamic>>[];
        DocumentSnapshot? lastDocument;
        bool hasMore = true;

        while (hasMore) {
          Query query = CampusService.timetableRef(_firestore, campusId)
              .limit(AppLimits.coursePageSize);
          
          if (lastDocument != null) {
            query = query.startAfterDocument(lastDocument);
          }
          
          final snapshot = await query.get();
          
          if (snapshot.docs.isEmpty) {
            hasMore = false;
          } else {
            for (final doc in snapshot.docs) {
              try {
                final data = doc.data() as Map<String, dynamic>;
                final code = docIdToCourseCode(doc.id);
                final title = CoursesMasterService().getTitle(code);
                final course = Course.fromJson(data, courseCode: code, resolvedTitle: title);
                allCourses.add(course);
                rawDocs.add({...data, _codeKey: code});
              } catch (e) {
                // Skip unparseable course ${doc.id}
              }
            }
            
            if (snapshot.docs.length < AppLimits.coursePageSize) {
              hasMore = false;
            } else {
              lastDocument = snapshot.docs.last;
            }
          }
        }

        if (stillCurrent()) {
          _cachedCourses = allCourses;
          _lastFetchTime = DateTime.now();
          _cachedCampus = currentCampus;
          _cachedVersion = version;
        }

        // Persist so the next page load costs 1 read instead of a full scan.
        await _localCache.write(cacheKey, rawDocs, readAt: readAt);
        unawaited(_publishBundle(currentCampus, version, rawDocs));

        completer.complete(allCourses);
        release();
        return allCourses;
      } catch (e) {
        if (!completer.isCompleted) completer.completeError(e);
        release();
        rethrow;
      }
    } catch (e) {
      // If it's a network/connection error, provide a clearer message
      if (e.toString().contains('PERMISSION_DENIED')) {
        throw Exception('Permission denied. Please check Firestore security rules.');
      } else if (e.toString().contains('UNAVAILABLE')) {
        throw Exception('Firestore is currently unavailable. Please try again later.');
      } else if (e.toString().contains('JSON') || e.toString().contains('token')) {
        throw Exception('Network connection error. Please check your internet connection.');
      }
      
      throw Exception('Failed to fetch courses: $e');
    } finally {
      perfSw.stop();
      SecureLogger.performance('fetch_courses', perfSw.elapsed, {
        'cache_hit': cacheHit,
        if (missReason != null) 'miss_reason': missReason,
      });
    }
  }

  @visibleForTesting
  bool? isAdminForTest;

  /// The campus's courses from one document, or null when it is missing or was
  /// built from another [version] of the timetable, in which case the caller
  /// reads the ~400-550 course documents as before.
  Future<List<Map<String, dynamic>>?> _readBundle(
    String campusId,
    String? version,
  ) async {
    if (version == null) return null;
    try {
      final data =
          (await CampusService.timetableBundleRef(_firestore, campusId).get())
              .data();
      if (data == null || data['version'] != version) return null;
      final courses = [
        for (final c in jsonDecode(data['coursesJson'] as String) as List)
          Map<String, dynamic>.from(c as Map),
      ];
      return courses.isEmpty ? null : courses;
    } catch (e) {
      SecureLogger.warning('COURSES', 'Timetable bundle unusable', {
        'error': e.toString(),
      });
      return null;
    }
  }

  /// Saves the scan an admin just paid for, so nobody else has to repeat it.
  ///
  /// Every timetable change starts from an admin's screen and makes their own
  /// cache stale, so their next load republishes. Nothing breaks if it doesn't:
  /// readers ignore a bundle whose version is not the live one.
  Future<void> _publishBundle(
    Campus campus,
    String? version,
    List<Map<String, dynamic>> docs,
  ) async {
    if (version == null || docs.isEmpty) return;
    try {
      if (!(isAdminForTest ?? AdminService().isAdmin)) return;
      // An upload that landed during the scan leaves [docs] a mix of the two.
      if ((await _getCurrentMetadata(campus))?['version'] != version) return;
      final json = jsonEncode(LocalCacheService.sanitize(docs));
      // Firestore's limit is 1 MiB a document; today's largest is ~374 KB.
      if (utf8.encode(json).length > 1000000) {
        SecureLogger.warning('COURSES', 'Timetable too big to bundle', {
          'campus': campus.code,
        });
        return;
      }
      await CampusService.timetableBundleRef(_firestore, campus.code).set({
        'version': version,
        'count': docs.length,
        'coursesJson': json,
      });
    } catch (e) {
      SecureLogger.warning('COURSES', 'Could not publish timetable bundle', {
        'error': e.toString(),
      });
    }
  }

  /// Get metadata about the timetable data for current campus
  Future<Map<String, dynamic>?> getMetadata() async {
    try {
      final currentCampus = CampusService.currentCampus;
      return await _getCurrentMetadata(currentCampus);
    } catch (e) {
      return null;
    }
  }

  /// Check if courses data is available
  Future<bool> isDataAvailable() async {
    try {
      final metadata = await getMetadata();
      return metadata != null && metadata['totalCourses'] != null;
    } catch (e) {
      return false;
    }
  }


  /// Check if the current cache is valid by comparing versions
  Future<bool> _isCacheValid(Campus currentCampus) async {
    try {
      if (_cachedCourses == null || _lastFetchTime == null) return false;
      if (_cachedCampus != currentCampus) return false;

      final age = DateTime.now().difference(_lastFetchTime!);
      if (age > AppDurations.cacheTimeout) return false;

      // Skip Firestore version check if cache is very fresh
      if (age < AppDurations.versionCheckInterval) return true;

      final metadata = await _getCurrentMetadata(currentCampus);
      final currentVersion = metadata?['version'] as String?;

      if (currentVersion == null) return true;

      return _cachedVersion != null && _cachedVersion == currentVersion;
    } catch (e) {
      return _lastFetchTime != null &&
             DateTime.now().difference(_lastFetchTime!) < AppDurations.cacheTimeout;
    }
  }
  
  /// Get metadata for the current campus
  Future<Map<String, dynamic>?> _getCurrentMetadata(Campus campus) async {
    try {
      final DocumentSnapshot doc =
          await CampusService.metadataDocRef(_firestore, campus.code).get();
      if (doc.exists) {
        return doc.data() as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Clear the cache (useful for testing or forcing refresh)
  void clearCache() {
    _cachedCourses = null;
    _lastFetchTime = null;
    _cachedCampus = null;
    _cachedVersion = null;
  }

  /// Get cached courses if available
  List<Course>? getCachedCourses() {
    return _cachedCourses;
  }
}