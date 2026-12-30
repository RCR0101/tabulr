import 'package:cloud_firestore/cloud_firestore.dart';
import '../../constants/app_constants.dart';
import '../../models/minor_programme.dart';
import '../../utils/course_code.dart';
import 'courses_master_service.dart';
import 'local_cache_service.dart';
import '../ui/secure_logger.dart';
import 'server_reads.dart';

/// Reads and writes the `minors` collection, cached for the session. Writes are
/// admin-only.
class MinorService {
  static final MinorService _instance = MinorService._internal();
  factory MinorService() => _instance;
  MinorService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final LocalCacheService _localCache = LocalCacheService();
  static const _cacheKey = 'minors_catalog';

  List<MinorProgramme>? _cache;

  /// Moves on every edit and refresh, so a load from before one is not kept.
  int _generation = 0;

  bool get isLoaded => _cache != null;

  /// Session-cached minors for quick palette lookup without extra reads.
  List<MinorProgramme> get cached =>
      _cache == null ? const [] : List.unmodifiable(_cache!);

  CollectionReference<Map<String, dynamic>> get _col =>
      _firestore.collection(FirestoreCollections.minors);

  DocumentReference<Map<String, dynamic>> get _metadataRef =>
      _firestore.doc('admin_metadata/minors');

  /// Drops the cache so the next read hits Firestore. Called after an admin
  /// edit so the student-facing list reflects it without a restart.
  void invalidateCache() {
    _generation++;
    _cache = null;
    _localCache.invalidate(_cacheKey);
  }

  /// Students keep the minors until the marker moves, so it moves in the same
  /// write as the edit.
  Future<void> _write(void Function(WriteBatch batch) edit) {
    final batch = _firestore.batch();
    edit(batch);
    batch.set(_metadataRef, {
      'lastUpdated': DateTime.now().toUtc().toIso8601String(),
    }, SetOptions(merge: true));
    return batch.commit();
  }

  /// All minors, alphabetical. Returns an empty list rather than throwing so a
  /// fetch failure degrades to an empty state instead of breaking the screen.
  Future<List<MinorProgramme>> getMinors({bool forceRefresh = false}) async {
    if (!forceRefresh && _cache != null) return _cache!;
    final generation = forceRefresh ? ++_generation : _generation;
    Future<List<MinorProgramme>> keep(List<MinorProgramme> minors) async {
      final titled = await _withCourseTitles(minors);
      if (generation == _generation) _cache = titled;
      return titled;
    }

    try {
      if (!forceRefresh) {
        final cached = await _localCache.readIfFresh(
          _cacheKey,
          metadataRef: _metadataRef,
        );
        if (cached != null) {
          final minors = [
            for (final raw in cached)
              MinorProgramme.fromMap(raw, id: (raw['_id'] ?? '').toString()),
          ];
          return await keep(minors);
        }
      }
      final readAt = DateTime.now();
      final snap = await _col.orderBy('name').read();
      final minors = readEach('MINORS', snap.docs, MinorProgramme.fromFirestore);
      final rawDocs = [
        for (final m in minors) {'_id': m.id, ...m.toMap()},
      ];
      if (generation == _generation) {
        await _localCache.write(_cacheKey, rawDocs, readAt: readAt);
      }
      return await keep(minors);
    } catch (e) {
      SecureLogger.error('MINORS', 'Failed to load minors', e);
      if (_cache case final cached?) return cached;
      rethrow;
    }
  }

  /// Fills each course's title from the course master. On failure the
  /// document's own titles stay.
  Future<List<MinorProgramme>> _withCourseTitles(
      List<MinorProgramme> minors) async {
    try {
      final master = CoursesMasterService();
      await master.loadForCampus();

      final titles = {
        for (final course in master.allCourses)
          normalizeCourseCode(course.courseCode): course.title,
      };
      if (titles.isEmpty) return minors;

      return [
        for (final minor in minors)
          minor.copyWith(groups: [
            for (final group in minor.groups)
              MinorCourseGroup(
                name: group.name,
                required: group.required,
                courses: [
                  for (final course in group.courses)
                    course.copyWith(
                      title: titles[normalizeCourseCode(course.code)] ??
                          course.title,
                    ),
                ],
              ),
          ]),
      ];
    } catch (e) {
      SecureLogger.warning('MINORS', 'Could not resolve course titles', {
        'error': e.toString(),
      });
      return minors;
    }
  }

  /// For a minor being added. Picked once, so saving again after a failure
  /// can't add it twice.
  String newId() => _col.doc().id;

  Future<bool> upsert(MinorProgramme minor) async {
    try {
      final data = {
        ...minor.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      await _write(
        (b) => b.set(_col.doc(minor.id), data, SetOptions(merge: true)),
      );
      invalidateCache();
      return true;
    } catch (e) {
      SecureLogger.error('MINORS', 'Failed to save minor', e);
      return false;
    }
  }

  /// Sets just the verification status without rewriting the whole document,
  /// so admins can triage from the list without opening the editor.
  Future<bool> setStatus(String id, MinorStatus status) async {
    if (id.isEmpty) return false;
    try {
      await _write(
        (b) => b.set(_col.doc(id), {
          'status': status.name,
          'needsReview': status != MinorStatus.verified,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)),
      );
      invalidateCache();
      return true;
    } catch (e) {
      SecureLogger.error('MINORS', 'Failed to update minor status', e);
      return false;
    }
  }

  Future<bool> delete(String id) async {
    try {
      await _write((b) => b.delete(_col.doc(id)));
      invalidateCache();
      return true;
    } catch (e) {
      SecureLogger.error('MINORS', 'Failed to delete minor', e);
      return false;
    }
  }
}
