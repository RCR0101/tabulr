import 'student_features.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../../constants/app_constants.dart';
import 'campus_service.dart';
import 'auth_service.dart';
import 'courses_master_service.dart';
import 'local_cache_service.dart';
import '../ui/secure_logger.dart';
import '../../utils/course_code.dart';
import 'server_reads.dart';

/// Represents a room with its ID range for exam seating
class ExamRoom {
  final String roomNo;
  final String? idFrom;
  final String? idTo;
  final int? studentCount;
  final bool allStudents;

  ExamRoom({
    required this.roomNo,
    this.idFrom,
    this.idTo,
    this.studentCount,
    this.allStudents = false,
  });

  factory ExamRoom.fromMap(Map<String, dynamic> map) {
    final idFrom = map['idFrom'];
    final idTo = map['idTo'];
    final isAllStudents = (idFrom == null || idFrom.toString().isEmpty) &&
        (idTo == null || idTo.toString().isEmpty);

    return ExamRoom(
      roomNo: map['roomNo'] ?? '',
      idFrom: idFrom?.toString(),
      idTo: idTo?.toString(),
      studentCount: map['studentCount'],
      allStudents: isAllStudents,
    );
  }

  /// Check if a student ID falls within this room's range using lexicographic comparison
  /// If allStudents is true, this room matches any student ID
  bool containsStudentId(String studentId) {
    // If this room is for all students, it always matches
    if (allStudents || (idFrom == null && idTo == null)) {
      return true;
    }

    final normalizedId = studentId.toUpperCase().trim();
    final normalizedFrom = (idFrom ?? '').toUpperCase().trim();
    final normalizedTo = (idTo ?? '').toUpperCase().trim();

    // If either bound is empty, we can't do range comparison
    if (normalizedFrom.isEmpty || normalizedTo.isEmpty) {
      return true; // Treat as all students
    }

    return normalizedId.compareTo(normalizedFrom) >= 0 &&
        normalizedId.compareTo(normalizedTo) <= 0;
  }
}

/// Whether an exam-seating entry covers [courseCode]. Combined exams are stored
/// under one hyphen-joined code ("CS F211-MAC F242"), so any part matches.
bool examCoversCourse(String examCourseCode, String courseCode) {
  final target = normalizeCourseCode(courseCode);
  if (target.isEmpty) return false;
  return normalizeCourseCode(examCourseCode) == target ||
      examCourseCodes(examCourseCode).any((c) => normalizeCourseCode(c) == target);
}

/// Represents an exam with course details and room assignments
class ExamSeating {
  final String courseCode;
  final String examDate;
  final List<ExamRoom> rooms;
  final String _courseTitle;

  ExamSeating({
    required this.courseCode,
    String courseTitle = '',
    required this.examDate,
    required this.rooms,
  }) : _courseTitle = courseTitle;

  /// Resolved on read, since seating can load before the catalogue. A combined
  /// exam takes the first title found.
  String get courseTitle {
    if (_courseTitle.isNotEmpty) return _courseTitle;
    final master = CoursesMasterService();
    for (final code in examCourseCodes(courseCode)) {
      final title = master.get(code)?.title ?? '';
      if (title.isNotEmpty) return title;
    }
    return '';
  }

  factory ExamSeating.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return ExamSeating.fromMap(doc.id, data);
  }

  factory ExamSeating.fromMap(String docId, Map<String, dynamic> data) {
    final code = docIdToCourseCode(docId);
    final roomsList = (data['rooms'] as List<dynamic>?)
            ?.map((r) => ExamRoom.fromMap(Map<String, dynamic>.from(r as Map)))
            .toList() ??
        [];

    final examDate = data['exam_date'];
    String examDateStr = '';
    if (examDate is String) {
      examDateStr = examDate;
    } else if (examDate is Timestamp) {
      examDateStr = examDate.toDate().toIso8601String();
    }

    return ExamSeating(
      courseCode: code,
      examDate: examDateStr,
      rooms: roomsList,
    );
  }

  ExamRoom? findRoomForStudent(String studentId) {
    for (final room in rooms) {
      if (room.containsStudentId(studentId)) {
        return room;
      }
    }
    return null;
  }
}

/// Service for fetching exam seating data from Firestore
class ExamSeatingService {
  static final ExamSeatingService _instance = ExamSeatingService._internal();
  factory ExamSeatingService() => _instance;
  ExamSeatingService._internal();

  /// Test seam: an in-memory Firestore. Resolved on use, so touching this class
  /// doesn't need Firebase up.
  @visibleForTesting
  FirebaseFirestore? firestoreForTest;

  FirebaseFirestore get _firestore =>
      firestoreForTest ?? FirebaseFirestore.instance;
  final LocalCacheService _localCache = LocalCacheService();
  List<ExamSeating>? _cachedExams;
  String? _cachedCampusId;

  /// Moves on every refresh, so a load from before one is not kept.
  int _generation = 0;

  String get _cacheKey => 'exam_seating_${CampusService.campusId}';

  /// Awaitable so a reload can't read the on-disk copy before it's gone.
  Future<void> invalidateCache() async {
    forgetAccount();
    await _localCache.invalidate(_cacheKey);
  }

  void forgetAccount() {
    _generation++;
    _cachedExams = null;
    _cachedCampusId = null;
  }

  CollectionReference<Map<String, dynamic>> get _collectionRef =>
      CampusService.examSeatingRef(_firestore);

  static List<ExamSeating> _parseRawDocs(List<Map<String, dynamic>> rawDocs) {
    return readEach('EXAM_SEATING', rawDocs,
            (raw) => ExamSeating.fromMap(raw['_docId'] as String? ?? '', raw))
        .where((exam) => exam.rooms.isNotEmpty)
        .toList();
  }

  Future<List<ExamSeating>> fetchAllExamSeating() async {
    final campusId = CampusService.campusId;
    if (!StudentFeatures.instance.allows(StudentFeature.seating, campusId)) return [];
    if (_cachedExams != null && _cachedCampusId == campusId) {
      return _cachedExams!;
    }

    final generation = _generation;
    // Pinned to the campus this call started for, in case it changes mid-load.
    final cacheKey = 'exam_seating_$campusId';
    try {
      final localData = await _localCache.readIfFresh(
        cacheKey,
        // Per-campus, like professors_{campusId}: one shared stamp meant a Goa
        // upload invalidated every campus's cached seating.
        metadataRef: _firestore.doc('admin_metadata/$cacheKey'),
      );
      if (localData != null) {
        return _remember(campusId, generation, _parseRawDocs(localData));
      }

      final readAt = DateTime.now();
      final querySnapshot =
          await CampusService.examSeatingRef(_firestore, campusId).read();

      final rawDocs = querySnapshot.docs.map((doc) {
        final data = Map<String, dynamic>.from(doc.data());
        data['_docId'] = doc.id;
        return data;
      }).toList();

      if (generation == _generation) {
        await _localCache.write(cacheKey, rawDocs, readAt: readAt);
      }
      return _remember(campusId, generation, _parseRawDocs(rawDocs));
    } catch (e) {
      SecureLogger.error('EXAM_SEATING', 'Error fetching exam seating', e);
      rethrow;
    }
  }

  /// Keeps [exams] in memory only while [campusId] is still the current
  /// campus; either way the caller gets the campus it asked for.
  List<ExamSeating> _remember(
    String campusId,
    int generation,
    List<ExamSeating> exams,
  ) {
    if (!StudentFeatures.instance.allows(StudentFeature.seating, campusId)) return [];
    if (campusId == CampusService.campusId && generation == _generation) {
      _cachedExams = exams;
      _cachedCampusId = campusId;
    }
    return exams;
  }

  Future<ExamSeating?> getExamByCourseCode(String courseCode) async {
    try {
      final campus = CampusService.campusId;
      if (!StudentFeature.seating.enabled) return null;
      final docId = courseCodeToDocId(courseCode);
      final doc = await _collectionRef.doc(docId).read();

      if (!doc.exists || campus != CampusService.campusId || !StudentFeature.seating.enabled) return null;

      return ExamSeating.fromFirestore(doc);
    } catch (e) {
      SecureLogger.error('EXAM_SEATING', 'Error fetching exam', e);
      return null;
    }
  }

  Future<ExamRoom?> findRoomForStudent(
      String courseCode, String studentId) async {
    final exam = await getExamByCourseCode(courseCode);
    return exam?.findRoomForStudent(studentId);
  }

  final AuthService _authService = AuthService();

  DocumentReference<Map<String, dynamic>> _userPrefsRef(String uid) =>
      _firestore.collection(FirestoreCollections.users).doc(uid).collection(FirestoreCollections.examSeatingPrefs).doc(FirestoreCollections.data);

  Future<bool> saveUserData({
    required List<String> selectedCourseCodes,
    required String studentId,
  }) async {
    try {
      final user = _authService.currentUser;
      if (user == null || _authService.userDocId == null) {
        return false;
      }

      await _userPrefsRef(_authService.userDocId!).set({
        'selected_course_codes': selectedCourseCodes,
        'student_id': studentId,
        'campus': CampusService.currentCampus.name,
        'last_updated': FieldValue.serverTimestamp(),
      }).timeout(AppDurations.saveTimeout);

      return true;
    } catch (e) {
      SecureLogger.error('EXAM_SEATING', 'Error saving user data', e);
      return false;
    }
  }

  /// Saves only the ID, leaving the courses picked on the Exam Seating page.
  Future<bool> saveStudentId(String studentId) async {
    final uid = _authService.userDocId;
    if (uid == null) return false;
    try {
      await _userPrefsRef(uid).set({
        'student_id': studentId,
        'last_updated': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)).timeout(AppDurations.saveTimeout);
      return true;
    } catch (e) {
      SecureLogger.error('EXAM_SEATING', 'Error saving student ID', e);
      return false;
    }
  }

  Future<ExamSeatingUserData?> loadUserData() async {
    try {
      final user = _authService.currentUser;
      if (user == null || _authService.userDocId == null) {
        return null;
      }

      final doc = await _userPrefsRef(_authService.userDocId!).read();

      if (!doc.exists) {
        return null;
      }

      final data = doc.data();
      if (data == null) {
        return null;
      }

      return ExamSeatingUserData.fromMap(data);
    } catch (e) {
      // Saving over courses that were never read would lose them.
      SecureLogger.error('EXAM_SEATING', 'Error loading user data', e);
      rethrow;
    }
  }
}

/// Represents user's saved exam seating preferences
class ExamSeatingUserData {
  final List<String> selectedCourseCodes;
  final String studentId;
  final String? campus;

  ExamSeatingUserData({
    required this.selectedCourseCodes,
    required this.studentId,
    this.campus,
  });

  factory ExamSeatingUserData.fromMap(Map<String, dynamic> map) {
    return ExamSeatingUserData(
      selectedCourseCodes: List<String>.from(map['selected_course_codes'] ?? []),
      studentId: map['student_id'] ?? '',
      campus: map['campus'],
    );
  }
}
