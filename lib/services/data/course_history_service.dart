import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../constants/app_constants.dart';
import '../../models/course_history.dart';
import '../../utils/error_messages.dart';
import '../ui/secure_logger.dart';
import 'campus_service.dart';
import 'local_cache_service.dart';
import 'server_reads.dart';

/// Reads a campus's course history, one document at
/// `campuses/{id}/catalog/course_history`. Timetable uploads refresh it.
class CourseHistoryService extends ChangeNotifier {
  static final CourseHistoryService _instance = CourseHistoryService._();
  factory CourseHistoryService() => _instance;
  CourseHistoryService._();

  /// Test seam: substitute an in-memory Firestore. Never set from app code.
  @visibleForTesting
  FirebaseFirestore? firestoreForTest;

  FirebaseFirestore get _firestore =>
      firestoreForTest ?? FirebaseFirestore.instance;

  final LocalCacheService _localCache = LocalCacheService();

  CourseHistory _history = CourseHistory.empty;
  bool _isLoading = false;
  String? _error;
  String? _loadedCampusId;

  CourseHistory get history => _history;
  bool get isLoading => _isLoading;
  String? get error => _error;

  DocumentReference<Map<String, dynamic>> _bundleRef(String campusId) =>
      _firestore
          .collection(FirestoreCollections.campuses)
          .doc(campusId)
          .collection(FirestoreCollections.catalog)
          .doc(FirestoreCollections.courseHistoryBundle);

  int _session = 0;
  void forgetAccount() {
    _session++;
    _history = CourseHistory.empty;
    _loadedCampusId = null;
    _error = null;
    _isLoading = false;
  }

  Future<void> load({bool forceRefresh = false}) async {
    final session = _session;
    final campusId = CampusService.campusId;
    bool current() => session == _session && campusId == CampusService.campusId;
    if (!forceRefresh && _loadedCampusId == campusId && !_history.isEmpty) {
      // P → H → P: H's load is still in flight and won't clear the spinner
      // (see finally), so this campus's early return must.
      if (_isLoading || _error != null) {
        _isLoading = false;
        _error = null;
        scheduleMicrotask(notifyListeners);
      }
      return;
    }

    final sw = Stopwatch()..start();
    var cacheHit = false;
    // Pinned: the getter read after an await wrote a slower load for the campus
    // just left under the new campus's key.
    final cacheKey = 'course_history_$campusId';
    _isLoading = true;
    _error = null;
    // Pages call this as they are built, when another page can't be told yet.
    scheduleMicrotask(notifyListeners);

    try {
      List<Map<String, dynamic>>? entries;
      if (!forceRefresh) {
        entries = await _localCache.readIfFresh(
          cacheKey,
          metadataRef: CampusService.metadataDocRef(_firestore, campusId),
        );
        cacheHit = entries != null;
      }

      if (!current()) return;
      if (entries == null) {
        final readAt = DateTime.now();
        entries = await _readBundle(campusId);
        if (entries != null && current()) {
          await _localCache.write(cacheKey, entries, readAt: readAt);
        }
      }

      // The campus changed while this was loading.
      if (!current()) return;

      _history = entries == null
          ? CourseHistory.empty
          : CourseHistory.fromBundle(entries);
      _loadedCampusId = campusId;
      _error = null; // a failed load for another campus may have set it
      SecureLogger.info('CourseHistoryService',
          'Loaded ${_history.terms.length} terms, ${_history.courses.length} courses');
      sw.stop();
      SecureLogger.performance('fetch_course_history', sw.elapsed, {
        'cache_hit': cacheHit,
      });
    } catch (e) {
      SecureLogger.error('CourseHistoryService', 'Failed to load course history', e);
      // A superseded load timing out must not wipe the current campus's data.
      if (current()) {
        _error = getUserFriendlyError('Failed to load course history: $e');
        _history = CourseHistory.empty;
      }
    } finally {
      // Nor hide the spinner of the current campus's load.
      if (current()) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Null when no history has been recorded for this campus yet.
  Future<List<Map<String, dynamic>>?> _readBundle(String campusId) async {
    final doc = await _bundleRef(campusId)
        .read();
    if (!doc.exists) return null;
    final raw = doc.data()?['entriesJson'] as String?;
    if (raw == null || raw.isEmpty) return null;
    final entries = (jsonDecode(raw) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return entries.isEmpty ? null : entries;
  }

  Future<void> refresh() => load(forceRefresh: true);

  /// Fills the history in memory so widgets that read it can be tested without
  /// Firestore. Never call this from app code.
  @visibleForTesting
  void seedForTest(CourseHistory history) {
    _history = history;
    _loadedCampusId = CampusService.campusId;
    _isLoading = false;
  }
}
