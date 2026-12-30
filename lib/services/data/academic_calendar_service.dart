import 'package:cloud_firestore/cloud_firestore.dart';
import '../../constants/app_constants.dart';
import '../../models/academic_calendar_event.dart';
import '../ui/secure_logger.dart';
import 'campus_service.dart';
import 'local_cache_service.dart';
import 'server_reads.dart';

/// Reads a campus's academic calendar. Cached per campus so the calendar
/// overlay can read it synchronously.
class AcademicCalendarService {
  static final AcademicCalendarService _instance =
      AcademicCalendarService._internal();
  factory AcademicCalendarService() => _instance;
  AcademicCalendarService._internal();

  final LocalCacheService _localCache = LocalCacheService();

  /// campusId → its events, sorted by date. Absent until loaded.
  final Map<String, List<AcademicCalendarEvent>> _byCampus = {};

  int _session = 0;
  void forgetAccount() {
    _session++;
    _byCampus.clear();
  }

  static String _cacheKey(String campusId) => 'academic_calendar_$campusId';

  DocumentReference<Map<String, dynamic>> _docRef(String campusId) =>
      FirebaseFirestore.instance
          .collection(FirestoreCollections.campuses)
          .doc(campusId)
          .collection(FirestoreCollections.academicCalendar)
          .doc(FirestoreCollections.current);

  DocumentReference<Map<String, dynamic>> _metadataRef(String campusId) =>
      FirebaseFirestore.instance.doc('admin_metadata/calendar_$campusId');

  bool isLoaded([String? campusId]) =>
      _byCampus.containsKey(campusId ?? CampusService.campusId);

  /// Loads the calendar for [campusId] (default: current), through the
  /// persistent cache.
  Future<List<AcademicCalendarEvent>> load({
    String? campusId,
    bool force = false,
  }) async {
    final session = _session;
    final id = campusId ?? CampusService.campusId;
    if (!force && _byCampus.containsKey(id)) return _byCampus[id]!;
    try {
      if (!force) {
        final cached = await _localCache.readIfFresh(
          _cacheKey(id),
          metadataRef: _metadataRef(id),
        );
        if (session != _session) return const [];
        if (cached != null) {
          final events = _parse(cached);
          _byCampus[id] = events;
          return events;
        }
      }
      final readAt = DateTime.now();
      final snap = await _docRef(id).read();
      if (session != _session) return const [];
      final data = snap.data();
      final raw = data?['events'];
      if (raw is List) {
        final events = _parse(raw);
        _byCampus[id] = events;
        await _localCache.write(
          _cacheKey(id),
          raw.cast<Map<String, dynamic>>(),
          readAt: readAt,
        );
        return events;
      }
      // Doc missing or empty: an unconfigured campus. Cache the empty state so
      // callers don't refetch on every render.
      _byCampus[id] = const [];
      return const [];
    } catch (e) {
      SecureLogger.error('ACADEMIC_CALENDAR', 'Failed to load calendar for $id', e);
      // The admin editor asks with force, and saves over whatever it was given.
      if (force) rethrow;
      final cached = await _localCache.read(_cacheKey(id));
      // Not kept: the next to ask tries again.
      if (cached == null) return const [];
      final events = _parse(cached);
      _byCampus[id] = events;
      return events;
    }
  }

  List<AcademicCalendarEvent> _parse(List<dynamic> raw) {
    final events = <AcademicCalendarEvent>[];
    for (final e in raw) {
      if (e is Map) {
        try {
          events.add(AcademicCalendarEvent.fromJson(Map<String, dynamic>.from(e)));
        } catch (e) {
          // Skip a malformed row rather than failing the whole calendar.
          SecureLogger.warning('ACADEMIC_CALENDAR', 'Skipped a date that could not be read', {'error': '$e'});
        }
      }
    }
    events.sort((a, b) => a.date.compareTo(b.date));
    return events;
  }

  /// Persist the admin-reviewed [events] for [campusId] and apply them
  /// in-memory immediately.
  Future<void> save(String campusId, List<AcademicCalendarEvent> events) async {
    final sorted = [...events]..sort((a, b) => a.date.compareTo(b.date));
    final json = [for (final e in sorted) e.toJson()];
    final stamp = DateTime.now().toUtc().toIso8601String();
    // One write: students keep the old calendar until the marker moves.
    final batch = FirebaseFirestore.instance.batch()
      ..set(_docRef(campusId), {
        'events': json,
        'updatedAt': stamp,
      }, SetOptions(merge: true))
      ..set(_metadataRef(campusId), {'lastUpdated': stamp}, SetOptions(merge: true));
    await batch.commit();
    _byCampus[campusId] = sorted;
    await _localCache.write(_cacheKey(campusId), json);
  }
}
