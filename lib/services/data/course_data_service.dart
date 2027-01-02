import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../../constants/app_constants.dart';
import '../../models/course.dart';
import 'admin_service.dart';
import 'campus_service.dart';
import 'config_service.dart';
import 'student_batch.dart';
import 'courses_master_service.dart';
import 'local_cache_service.dart';
import '../ui/secure_logger.dart';
import '../../utils/course_code.dart';
import 'server_reads.dart';

class CourseDataService {
  static final CourseDataService _instance = CourseDataService._internal();
  factory CourseDataService() => _instance;
  CourseDataService._internal() {
    CampusService.campusChangeStream.listen((_) {
      clearCache();
    });
  }

  /// Test seam: an in-memory Firestore. Resolved on use, so touching this class
  /// doesn't need Firebase up.
  @visibleForTesting
  FirebaseFirestore? firestoreForTest;

  FirebaseFirestore get _firestore =>
      firestoreForTest ?? FirebaseFirestore.instance;
  final LocalCacheService _localCache = LocalCacheService();

  List<Course>? _cachedCourses;
  Set<String>? _offeringCodes;
  Set<String> get cachedOfferingCodes {
    if (_cachedCampus != CampusService.currentCampus || _cachedBatch != currentStudentBatch()) {
      return const {};
    }
    return _offeringCodes ??= Set.unmodifiable(_cachedCourses!.map((c) => c.courseCode));
  }
  DateTime? _lastFetchTime;

  /// When the server last said the list was current.
  DateTime? _checkedAt;
  Campus? _cachedCampus;

  /// Signing in can change this, and with it the timetable to show.
  int? _cachedBatch;
  String? _cachedVersion;
  Completer<List<Course>>? _loadCompleter;

  /// The last list handed out is the one saved on an earlier visit, because the
  /// server couldn't be asked. Good to show, not to correct a timetable by.
  bool get isUnverified => _unverified;
  bool _unverified = false;

  /// The campus [_loadCompleter] is loading. A caller for another campus must
  /// not join it: it would be handed the wrong campus's courses.
  Campus? _loadCampus;
  int? _loadBatch;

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

  /// Builds Course objects in batches, yielding a frame between them so the
  /// parse doesn't freeze the UI.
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

  /// This semester's courses, or a [linked] timetable's, with their names. The
  /// two are stored apart, so whoever shows a course has to wait for both: a
  /// page that didn't kept "BITS F330" as the name for as long as it was open.
  Future<List<Course>> fetchCourses({List<Course>? linked}) async {
    final campus = CampusService.currentCampus;
    final names = CoursesMasterService().ready();
    final courses = linked ?? await _fetchCourses();
    await names;
    if (CampusService.currentCampus != campus) return courses;
    return _fillTitles(courses);
  }

  List<Course> _fillTitles(List<Course> courses) {
    final named = CoursesMasterService().fillMissingTitles(courses);
    if (identical(courses, _cachedCourses)) _cachedCourses = named;
    return named;
  }

  Future<List<Course>> _fetchCourses() async {
    final perfSw = Stopwatch()..start();
    bool cacheHit = false;
    String? missReason;
    String? source;
    var docs = 0;
    try {
      final currentCampus = CampusService.currentCampus;
      final batch = clampedStudentBatch();

      final cacheValid = await _isCacheValid(currentCampus, batch);

      if (cacheValid && _cachedCourses != null) {
        cacheHit = true;
        return _fillTitles(_cachedCourses!);
      }
      
      if (_loadCompleter != null &&
          _loadCampus == currentCampus &&
          _loadBatch == batch) {
        return await _loadCompleter!.future;
      }

      // Pinned to [currentCampus]: a load that outlives a campus switch must
      // not touch the new campus's in-memory cache.
      final completer = _loadCompleter = Completer<List<Course>>();
      // Whoever started the load gets the error too. Nobody may be waiting here.
      completer.future.ignore();
      _loadCampus = currentCampus;
      _loadBatch = batch;
      final campusId = currentCampus.code;
      // Persistent cache key. The in-memory cache only survives one session;
      // this one survives page reloads, which is what actually drives reads.
      final cacheKey = 'courses_$campusId';
      bool stillCurrent() =>
          CampusService.currentCampus == currentCampus &&
          clampedStudentBatch() == batch;
      void release() {
        if (identical(_loadCompleter, completer)) _loadCompleter = null;
      }
      List<Course> finish(List<Course> courses, String? version) {
        _unverified = false;
        if (stillCurrent()) {
          _offeringCodes = null;
          _cachedCourses = courses;
          _lastFetchTime = _checkedAt = DateTime.now();
          _cachedCampus = currentCampus;
          _cachedBatch = batch;
          _cachedVersion = version;
        }
        completer.complete(courses);
        release();
        return courses;
      }

      Future<List<Course>?> ownTimetable(Map<String, dynamic>? metadata) async {
        final rows = await _curriculumRows(campusId, batch, metadata);
        return rows == null
            ? null
            : finish(
                await _coursesFromCachedChunked(rows),
                _versionFor(metadata, batch),
              );
      }

      try {
        // Persistent cache first: one read instead of a full scan. readIfFresh
        // hands back the metadata doc, so it isn't read twice.
        Map<String, dynamic>? freshMetadata;
        var verified = true;
        final cachedMaps = await _localCache.readIfFresh(
          cacheKey,
          metadataRef: CampusService.metadataDocRef(_firestore, campusId),
          // Every writer of the timetable moves this stamp, so a copy it says
          // is current stays good however old it is.
          maxAgeHours: 24 * 60,
          onMetadata: (m) => freshMetadata = m,
          onMiss: (r) => missReason = r,
          onUnverified: () => verified = false,
        );
        if (cachedMaps != null && !verified) {
          // Kept out of the in-memory cache, so the next caller asks again.
          final own = await _localCache.read(
            'courses_${campusId}_own',
            maxAgeHours: LocalCacheService.lastResortHours,
          );
          final mine = own != null &&
              own.isNotEmpty &&
              '${own.first['tag']}'.startsWith('$batch ');
          final courses = await _coursesFromCachedChunked(
            mine ? own.sublist(1) : cachedMaps,
          );
          _unverified = true;
          completer.complete(courses);
          release();
          return courses;
        }
        if (cachedMaps != null && cachedMaps.isNotEmpty) {
          final own = await ownTimetable(freshMetadata);
          if (own != null) return own;
          cacheHit = true;
          return finish(
            await _coursesFromCachedChunked(cachedMaps),
            freshMetadata?['version'] as String?,
          );
        }

        // The page size exceeds today's catalogue, so this is one trip. The
        // loop stays for growth.
        final metadataFuture = freshMetadata != null
            ? Future.value(freshMetadata)
            : _getCurrentMetadata(currentCampus);
        // When the read began, so an upload landing during it still counts as
        // newer.
        final readAt = DateTime.now();

        final metadata = await metadataFuture;
        final own = await ownTimetable(metadata);
        if (own != null) return own;
        final version = metadata?['version'] as String?;
        final bundled = await _readBundle(campusId, version);
        if (bundled != null) {
          source = 'bundle';
          docs = 1;
          final courses = await _coursesFromCachedChunked(bundled);
          await _localCache.write(cacheKey, bundled, readAt: readAt);
          return finish(courses, version);
        }

        final allCourses = <Course>[];
        final rawDocs = <Map<String, dynamic>>[];
        var unreadable = 0;
        DocumentSnapshot? lastDocument;
        bool hasMore = true;

        while (hasMore) {
          Query query = CampusService.timetableRef(_firestore, campusId)
              .limit(AppLimits.coursePageSize);
          
          if (lastDocument != null) {
            query = query.startAfterDocument(lastDocument);
          }
          
          final snapshot = await query.read();
          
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
                unreadable++;
                SecureLogger.error('COURSES', 'Skipped ${doc.id}: could not be read', e);
              }
            }
            
            if (snapshot.docs.length < AppLimits.coursePageSize) {
              hasMore = false;
            } else {
              lastDocument = snapshot.docs.last;
            }
          }
        }

        source = 'scan';
        docs = rawDocs.length;
        // Persist so the next page load costs 1 read instead of a full scan.
        await _localCache.write(cacheKey, rawDocs, readAt: readAt);
        // Everyone reads the bundle, so never one with courses missing.
        if (unreadable == 0) unawaited(_publishBundle(currentCampus, version, rawDocs));

        return finish(allCourses, version);
      } catch (e, stack) {
        if (!completer.isCompleted) completer.completeError(e, stack);
        release();
        rethrow;
      }
    } catch (e) {
      // If it's a network/connection error, provide a clearer message
      if (e.toString().contains('PERMISSION_DENIED')) {
        throw Exception("Couldn't open the course list. Sign in again, then try once more.");
      } else if (e.toString().contains('UNAVAILABLE')) {
        throw Exception("The course list can't be reached right now. Try again in a few minutes.");
      } else if (e.toString().contains('JSON') || e.toString().contains('token')) {
        throw Exception("Couldn't connect. Check your internet connection and try again.");
      }
      
      throw Exception('Failed to fetch courses: $e');
    } finally {
      perfSw.stop();
      SecureLogger.performance('fetch_courses', perfSw.elapsed, {
        'cache_hit': cacheHit,
        if (missReason != null) 'miss_reason': missReason,
        if (source != null) ...{'source': source, 'docs': docs},
      });
    }
  }

  static String? _curriculumStampOf(Map<String, dynamic>? metadata, int? batch) =>
      CampusService.curriculumStamp(
          metadata, batch, ConfigService().currentTerm);

  /// Changes whenever the timetable [batch] should see does.
  static String? _versionFor(Map<String, dynamic>? metadata, int? batch) {
    final own = _curriculumStampOf(metadata, batch);
    return own == null ? (metadata?['version'] as String?) : 'own $own';
  }

  /// [batch]'s own timetable, or null when it uses the shared one. A failed
  /// read throws: quietly showing the shared one could mark saved sections as
  /// gone.
  Future<List<Map<String, dynamic>>?> _curriculumRows(
    String campusId,
    int? batch,
    Map<String, dynamic>? metadata,
  ) async {
    final stamp = _curriculumStampOf(metadata, batch);
    if (stamp == null) return null;
    final key = 'courses_${campusId}_own';
    final tag = '$batch $stamp';
    final saved = await _localCache.read(key, maxAgeHours: 24 * 60);
    if (saved != null && saved.isNotEmpty && saved.first['tag'] == tag) {
      return saved.sublist(1);
    }
    final readAt = DateTime.now();
    final data =
        (await CampusService.curriculumTimetableRef(_firestore, campusId, batch!)
                .read())
            .data();
    if (data == null) return null;
    final rows = [
      for (final c in jsonDecode(data['coursesJson'] as String) as List)
        Map<String, dynamic>.from(c as Map),
    ];
    if (rows.isEmpty) return null;
    await _localCache.write(key, [{'tag': tag}, ...rows], readAt: readAt);
    return rows;
  }

  @visibleForTesting
  bool? isAdminForTest;

  /// The campus's courses from one document, or null when it is missing or from
  /// another [version].
  Future<List<Map<String, dynamic>>?> _readBundle(
    String campusId,
    String? version,
  ) async {
    if (version == null) return null;
    try {
      final data =
          (await CampusService.timetableBundleRef(_firestore, campusId).read())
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
      // The scan below would only fail too, hundreds of reads later.
      if (isConnectionFailure(e)) rethrow;
      return null;
    }
  }

  /// Saves the scan an admin just paid for, so nobody else repeats it. Readers
  /// ignore a bundle whose version isn't the live one.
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


  Future<bool> _isCacheValid(Campus currentCampus, int? batch) async {
    try {
      if (_cachedCourses == null || _lastFetchTime == null) return false;
      if (_cachedCampus != currentCampus || _cachedBatch != batch) return false;

      final age = DateTime.now().difference(_lastFetchTime!);
      if (age > AppDurations.cacheTimeout) return false;

      // Skip Firestore version check if cache is very fresh
      final checked = _checkedAt;
      if (checked != null &&
          DateTime.now().difference(checked) < AppDurations.versionCheckInterval) {
        return true;
      }

      final metadata = await _getCurrentMetadata(currentCampus);
      final currentVersion = _versionFor(metadata, batch);

      if (currentVersion == null) return true;

      if (_cachedVersion == null || _cachedVersion != currentVersion) return false;
      _checkedAt = DateTime.now();
      return true;
    } catch (e) {
      return _lastFetchTime != null &&
             DateTime.now().difference(_lastFetchTime!) < AppDurations.cacheTimeout;
    }
  }
  
  Future<Map<String, dynamic>?> _getCurrentMetadata(Campus campus) async {
    try {
      final DocumentSnapshot doc =
          await CampusService.metadataDocRef(_firestore, campus.code).read();
      if (doc.exists) {
        return doc.data() as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  void clearCache() {
    _offeringCodes = null;
    _cachedCourses = null;
    _lastFetchTime = null;
    _cachedCampus = null;
    _cachedBatch = null;
    _cachedVersion = null;
  }
}
