import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../../constants/app_constants.dart';
import '../../utils/course_code.dart';

class AdminDataService {
  static final AdminDataService _instance = AdminDataService._internal();
  factory AdminDataService() => _instance;
  AdminDataService._internal();

  /// Test seam: substitute an in-memory Firestore. Never set from app code.
  @visibleForTesting
  FirebaseFirestore? firestoreForTest;

  /// Resolved on use, so constructing this singleton doesn't need Firebase up.
  FirebaseFirestore get _db => firestoreForTest ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _timetableRef(String campusId) =>
      _db.collection(FirestoreCollections.campuses).doc(campusId).collection(FirestoreCollections.timetable);

  CollectionReference<Map<String, dynamic>> _masterRef(String campusId) =>
      _db.collection(FirestoreCollections.campuses).doc(campusId).collection(FirestoreCollections.coursesMaster);

  CollectionReference<Map<String, dynamic>> _examRef(String campusId) =>
      _db.collection(FirestoreCollections.campuses).doc(campusId).collection(FirestoreCollections.examSeating);

  CollectionReference<Map<String, dynamic>> _profsRef(String campusId) =>
      _db.collection(FirestoreCollections.reference).doc(FirestoreCollections.professors).collection('$campusId-entries');

  // -- Per-campus row cache -- Admin search runs on nearly every keystroke, so
  // load once per campus and filter in memory. Edits invalidate it.
  final Map<String, List<Map<String, dynamic>>> _rowCache = {};

  static String _key(String kind, String campusId) => '$kind:$campusId';

  void _invalidate(String kind, String campusId) =>
      _rowCache.remove(_key(kind, campusId));

  /// Drops every cached row set (e.g. after a bulk upload changed data
  /// underneath us).
  void invalidateAll() => _rowCache.clear();

  Future<List<Map<String, dynamic>>> _rows(
    String kind,
    String campusId,
    bool forceRefresh,
    Future<List<Map<String, dynamic>>> Function() load,
  ) async {
    final key = _key(kind, campusId);
    final cached = _rowCache[key];
    if (cached != null && !forceRefresh) return cached;
    final rows = await load();
    _rowCache[key] = rows;
    return rows;
  }

  /// Copies rows out of the cache so callers (edit dialogs) can mutate freely
  /// without corrupting it.
  static List<Map<String, dynamic>> _copy(Iterable<Map<String, dynamic>> rows) =>
      rows.map((r) => Map<String, dynamic>.from(r)).toList();

  // ── Courses ──

  Future<List<Map<String, dynamic>>> fetchCourses(
    String campusId, {
    String? query,
    bool forceRefresh = false,
  }) async {
    final rows = await _rows('courses', campusId, forceRefresh, () async {
      final timetableSnap = await _timetableRef(campusId).get();
      // Read the single pre-bundled catalogue doc (1 read instead of ~2.8k),
      // falling back to a full collection scan only when the bundle is missing.
      final Map<String, Map<String, dynamic>> masterMap = {};
      final bundleSnap = await _bundleRef(campusId).get();
      final rawBundle = bundleSnap.data()?['entriesJson'] as String?;
      if (rawBundle != null && rawBundle.isNotEmpty) {
        for (final entry in (jsonDecode(rawBundle) as List).cast<Map>()) {
          final map = Map<String, dynamic>.from(entry);
          final code = (map['course_code'] as String?) ?? '';
          if (code.isNotEmpty) masterMap[courseCodeToDocId(code)] = map;
        }
      } else {
        final masterSnap = await _masterRef(campusId).get();
        for (final d in masterSnap.docs) {
          masterMap[d.id] = d.data();
        }
      }

      final all = <Map<String, dynamic>>[];
      for (final doc in timetableSnap.docs) {
        final master = masterMap[doc.id];
        all.add({
          'docId': doc.id,
          ...doc.data(),
          'course_code': master?['course_code'] ?? docIdToCourseCode(doc.id),
          'title': master?['title'] ?? '',
          'credits': master?['credits'] ?? 0,
          'type': master?['type'] ?? 'Normal',
        });
      }
      all.sort((a, b) =>
          (a['course_code'] as String).compareTo(b['course_code'] as String));
      return all;
    });

    if (query == null || query.isEmpty) return _copy(rows);
    final q = query.toLowerCase();
    return _copy(rows.where((data) {
      final code = (data['course_code'] as String).toLowerCase();
      final title = (data['title'] as String).toLowerCase();
      return code.contains(q) || title.contains(q);
    }));
  }

  Future<void> saveCourse(String campusId, {
    required String docId,
    required Map<String, dynamic> timetableData,
    required Map<String, dynamic> masterData,
  }) async {
    final batch = _db.batch();
    batch.set(_timetableRef(campusId).doc(docId), timetableData);
    batch.set(_masterRef(campusId).doc(docId), masterData);
    await batch.commit();
    _invalidate('courses', campusId);
    _invalidate('master', campusId);
    await _syncCatalogBundle(campusId, upsert: masterData, timetableChanged: true);
  }

  Future<void> deleteCourse(String campusId, String docId) async {
    final batch = _db.batch();
    batch.delete(_timetableRef(campusId).doc(docId));
    batch.delete(_masterRef(campusId).doc(docId));
    await batch.commit();
    _invalidate('courses', campusId);
    _invalidate('master', campusId);
    await _syncCatalogBundle(campusId,
        removeCode: docIdToCourseCode(docId), timetableChanged: true);
  }

  DocumentReference<Map<String, dynamic>> _bundleRef(String campusId) => _db
      .collection(FirestoreCollections.campuses)
      .doc(campusId)
      .collection(FirestoreCollections.catalog)
      .doc(FirestoreCollections.coursesMasterBundle);

  /// Keeps the catalogue bundle in step after a course edit. The app reads only
  /// the bundle, so failures must propagate. [removeCode] is the course code,
  /// not the document id.
  Future<void> _syncCatalogBundle(
    String campusId, {
    Map<String, dynamic>? upsert,
    String? removeCode,
    bool timetableChanged = false,
  }) async {
    final ref = _bundleRef(campusId);
    final stamp = DateTime.now();
    final updated = await _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(ref);
      // No bundle yet — the bulk uploader will create it; nothing to keep in sync.
      if (!snap.exists) return false;
      final raw = snap.data()?['entriesJson'] as String?;
      if (raw == null || raw.isEmpty) return false;

      final entries = (jsonDecode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      if (removeCode != null) {
        entries.removeWhere((e) => e['course_code'] == removeCode);
      }

      if (upsert != null) {
        final code = upsert['course_code'] as String? ?? '';
        if (code.isEmpty) return false;
        final index = entries.indexWhere((e) => e['course_code'] == code);
        final entry = <String, dynamic>{
          'course_code': code,
          'title': upsert['title'] ?? '',
          'credits': (upsert['credits'] as num?) ?? 0,
          // Carried over: the editor only sets units, so hours would be lost.
          'credit_hours': (upsert['credit_hours'] as num?) ??
              (index >= 0 ? entries[index]['credit_hours'] ?? 0 : 0),
          'type': upsert['type'] ?? 'Normal',
        };
        if (index >= 0) {
          entries[index] = entry;
        } else {
          entries.add(entry);
        }
        entries.sort((a, b) =>
            (a['course_code'] as String).compareTo(b['course_code'] as String));
      }

      tx.set(ref, {
        'version': stamp.toIso8601String(),
        'count': entries.length,
        'entriesJson': jsonEncode(entries),
      });
      return true;
    });
    if (!updated && !timetableChanged) return;

    // Only bump `timetableVersion` when sections or exams changed, as it
    // rebuilds every professor schedule.
    final versionStr = stamp.millisecondsSinceEpoch.toString();
    await _db
        .collection(FirestoreCollections.campuses)
        .doc(campusId)
        .collection(FirestoreCollections.metadata)
        .doc(FirestoreCollections.current)
        .set({
      'lastUpdated': stamp.toIso8601String(),
      'version': versionStr,
      'lastChangeKind': timetableChanged ? 'timetable' : 'catalog',
      if (timetableChanged) 'timetableVersion': versionStr,
    }, SetOptions(merge: true));
  }

  // -- Courses master -- These touch courses_master only. The course CRUD above
  // also writes timetable documents.

  static const List<String> courseTypes = ['Normal', 'ATC', 'Lab', 'Project'];

  /// The whole catalogue for [campusId], from the bundle, or a full scan if it
  /// is missing.
  Future<List<Map<String, dynamic>>> fetchMasterCourses(
    String campusId, {
    String? query,
    bool forceRefresh = false,
  }) async {
    final rows = await _rows('master', campusId, forceRefresh, () async {
      final snap = await _bundleRef(campusId).get();
      final raw = snap.data()?['entriesJson'] as String?;
      final List<Map<String, dynamic>> all;
      if (raw != null && raw.isNotEmpty) {
        all = [
          for (final e in (jsonDecode(raw) as List).cast<Map>())
            {
              ...Map<String, dynamic>.from(e),
              'docId': courseCodeToDocId(e['course_code'] as String? ?? ''),
            }
        ];
      } else {
        final collection = await _masterRef(campusId).get();
        all = [
          for (final doc in collection.docs) {'docId': doc.id, ...doc.data()}
        ];
      }
      all.sort((a, b) => (a['course_code'] as String? ?? '')
          .compareTo(b['course_code'] as String? ?? ''));
      return all;
    });

    if (query == null || query.isEmpty) return _copy(rows);
    final q = query.toLowerCase();
    return _copy(rows.where((row) {
      final code = (row['course_code'] as String? ?? '').toLowerCase();
      final title = (row['title'] as String? ?? '').toLowerCase();
      return code.contains(q) || title.contains(q);
    }));
  }

  /// Writes one catalogue row to each of [campusIds]. Campuses differ on
  /// purpose in places, so the caller chooses.
  Future<void> saveMasterCourse({
    required List<String> campusIds,
    required String courseCode,
    required String title,
    required double credits,
    /// Contact hours. Null leaves the stored value alone; 0 clears it.
    double? creditHours,
    required String type,
  }) async {
    final docId = courseCodeToDocId(courseCode);
    final data = <String, dynamic>{
      'course_code': courseCode,
      'title': title,
      'credits': credits,
      if (creditHours != null) 'credit_hours': creditHours,
      'type': type,
      'updated_at': DateTime.now().toIso8601String(),
    };
    for (final campusId in campusIds) {
      await _masterRef(campusId).doc(docId).set(data, SetOptions(merge: true));
      _invalidate('master', campusId);
      // Also drops the joined timetable view, which embeds title/credits/type.
      _invalidate('courses', campusId);
      await _syncCatalogBundle(campusId, upsert: data);
    }
  }

  /// Removes one catalogue row from each of [campusIds], leaving the timetable
  /// document alone.
  Future<void> deleteMasterCourse({
    required List<String> campusIds,
    required String courseCode,
  }) async {
    final docId = courseCodeToDocId(courseCode);
    for (final campusId in campusIds) {
      await _masterRef(campusId).doc(docId).delete();
      _invalidate('master', campusId);
      _invalidate('courses', campusId);
      await _syncCatalogBundle(campusId, removeCode: courseCode);
    }
  }

  /// Where else [courseCode] is referred to, for the delete warning. Searches
  /// the whole serialised document so no nesting is missed.
  Future<List<String>> findCourseCodeReferences(
    String campusId,
    String courseCode,
  ) async {
    final docId = courseCodeToDocId(courseCode);
    final pattern = RegExp(
        r'\b('
        '${RegExp.escape(courseCode)}|${RegExp.escape(docId)}'
        r')\b',
        caseSensitive: false);
    bool mentions(Map<String, dynamic>? data) =>
        data != null && pattern.hasMatch(jsonEncode(data));

    final references = <String>[];

    final timetable = await _timetableRef(campusId).doc(docId).get();
    if (timetable.exists) {
      references.add('Offered in this semester\'s timetable');
    }

    final prereqs = await _db
        .collection(FirestoreCollections.reference)
        .doc(FirestoreCollections.prerequisites)
        .collection(FirestoreCollections.courses)
        .get();
    final prereqHits = [
      for (final doc in prereqs.docs)
        if (doc.id == docId || mentions(doc.data())) docIdToCourseCode(doc.id)
    ];
    if (prereqHits.isNotEmpty) {
      references.add('Prerequisites: ${_sample(prereqHits)}');
    }

    final minors = await _db.collection(FirestoreCollections.minors).get();
    final minorHits = [
      for (final doc in minors.docs)
        if (mentions(doc.data()))
          (doc.data()['name'] as String? ?? doc.id)
    ];
    if (minorHits.isNotEmpty) {
      references.add('Minor programmes: ${_sample(minorHits)}');
    }

    final branches = await _db
        .collection(FirestoreCollections.reference)
        .doc(FirestoreCollections.branches)
        .collection(FirestoreCollections.data)
        .get();
    final branchHits = [
      for (final doc in branches.docs)
        if (!doc.id.startsWith('_') && mentions(doc.data())) doc.id
    ];
    if (branchHits.isNotEmpty) {
      references.add('Branch CDC plans: ${_sample(branchHits)}');
    }

    return references;
  }

  static String _sample(List<String> items) {
    const shown = 6;
    if (items.length <= shown) return items.join(', ');
    return '${items.take(shown).join(', ')} (+${items.length - shown} more)';
  }

  // ── Exam Seating ──

  Future<List<Map<String, dynamic>>> fetchExamSeating(
    String campusId, {
    String? query,
    bool forceRefresh = false,
  }) async {
    final rows = await _rows('exam', campusId, forceRefresh, () async {
      final snap = await _examRef(campusId).get();
      final all = [
        for (final doc in snap.docs) {'docId': doc.id, ...doc.data()}
      ];
      all.sort((a, b) => (a['docId'] as String).compareTo(b['docId'] as String));
      return all;
    });

    if (query == null || query.isEmpty) return _copy(rows);
    final q = query.toLowerCase();
    return _copy(
        rows.where((data) => (data['docId'] as String).toLowerCase().contains(q)));
  }

  Future<void> saveExamSeating(String campusId, String docId, Map<String, dynamic> data) async {
    await _examRef(campusId).doc(docId).set(data);
    _invalidate('exam', campusId);
    await _bumpExamSeatingMarker(campusId);
  }

  Future<void> deleteExamSeating(String campusId, String docId) async {
    await _examRef(campusId).doc(docId).delete();
    _invalidate('exam', campusId);
    await _bumpExamSeatingMarker(campusId);
  }

  /// Clients and MCP cache exam seating until this marker moves.
  Future<void> _bumpExamSeatingMarker(String campusId) async {
    try {
      await _db.doc('admin_metadata/exam_seating_$campusId').set(
          {'lastUpdated': DateTime.now().toUtc().toIso8601String()},
          SetOptions(merge: true));
    } catch (_) {
      // Non-fatal: the seating write itself landed.
    }
  }

  // ── Professors ──

  Future<List<Map<String, dynamic>>> fetchProfessors(
    String campusId, {
    String? query,
    bool forceRefresh = false,
  }) async {
    final rows = await _rows('profs', campusId, forceRefresh, () async {
      final snap = await _profsRef(campusId).get();
      final all = [
        for (final doc in snap.docs) {'docId': doc.id, ...doc.data()}
      ];
      all.sort((a, b) => (a['name'] as String? ?? '')
          .compareTo(b['name'] as String? ?? ''));
      return all;
    });

    if (query == null || query.isEmpty) return _copy(rows);
    final q = query.toLowerCase();
    return _copy(rows.where((data) {
      final name = (data['name'] as String? ?? '').toLowerCase();
      final chamber = (data['chamber'] as String? ?? '').toLowerCase();
      return name.contains(q) || chamber.contains(q);
    }));
  }

  Future<void> saveProfessor(String campusId, String docId, Map<String, dynamic> data) async {
    await _profsRef(campusId).doc(docId).set(data, SetOptions(merge: true));
    _invalidate('profs', campusId);
    await _bumpProfessorsMarker(campusId);
  }

  Future<void> deleteProfessor(String campusId, String docId) async {
    await _profsRef(campusId).doc(docId).delete();
    _invalidate('profs', campusId);
    await _bumpProfessorsMarker(campusId);
  }

  /// Students keep the professor list until this marker moves; without the
  /// bump an edit took up to the cache's 72h to reach them.
  Future<void> _bumpProfessorsMarker(String campusId) async {
    try {
      await _db.doc('admin_metadata/professors_$campusId').set(
          {'lastUpdated': DateTime.now().toUtc().toIso8601String()},
          SetOptions(merge: true));
    } catch (_) {
      // The edit itself landed; students just see it when their cache expires.
    }
  }

  // ── Chamber reports from students ──

  CollectionReference<Map<String, dynamic>> get _chamberSuggestionsRef =>
      _db.collection(FirestoreCollections.chamberSuggestions);

  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> pendingChamberSuggestions(String campusId) {
    return _chamberSuggestionsRef
        .where('status', isEqualTo: 'pending')
        .where('campus', isEqualTo: campusId)
        .snapshots()
        .map((s) => s.docs);
  }

  /// Writes the reported chamber onto the professor and closes the report.
  Future<void> acceptChamberSuggestion(
    QueryDocumentSnapshot<Map<String, dynamic>> suggestion, {
    required String reviewer,
  }) async {
    final d = suggestion.data();
    final campusId = d['campus'] as String;
    final chamber = (d['chamber'] as String).trim();
    await (_db.batch()
          ..set(_profsRef(campusId).doc(d['professorId'] as String), {
            'chamber': chamber,
            'chamberSearch': chamber.toLowerCase(),
            'updatedAt': DateTime.now().toIso8601String(),
          }, SetOptions(merge: true))
          ..update(suggestion.reference, {
            'status': 'accepted',
            'reviewedBy': reviewer,
            'reviewedAt': FieldValue.serverTimestamp(),
          }))
        .commit();
    _invalidate('profs', campusId);
    await _bumpProfessorsMarker(campusId);
  }

  Future<void> rejectChamberSuggestion(DocumentReference<Map<String, dynamic>> ref, {required String reviewer}) {
    return ref.update({
      'status': 'rejected',
      'reviewedBy': reviewer,
      'reviewedAt': FieldValue.serverTimestamp(),
    });
  }
}
