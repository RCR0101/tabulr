import 'dart:math';
import '../ui/secure_logger.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';
import 'auth_service.dart';
import 'campus_service.dart';
import 'course_data_service.dart';
import '../../constants/app_constants.dart';

class SharedTimetableData {
  final String code;
  final String name;
  final String ownerName;
  final String campus;
  final List<SelectedSection> sections;
  final DateTime createdAt;

  /// What the shared timetable counts in. Defaults to units for shares written
  /// before the field existed, which is what they all were.
  final CreditBasis creditBasis;

  SharedTimetableData({
    required this.code,
    required this.name,
    required this.ownerName,
    required this.campus,
    required this.sections,
    required this.createdAt,
    this.creditBasis = CreditBasis.units,
  });
}

class TimetableSharingService {
  static final TimetableSharingService _instance = TimetableSharingService._internal();
  factory TimetableSharingService() => _instance;
  TimetableSharingService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final AuthService _authService = AuthService();

  static String _generateUuid() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int byte) => byte.toRadixString(16).padLeft(2, '0');
    final b = bytes.map(hex).toList();
    return '${b[0]}${b[1]}${b[2]}${b[3]}-${b[4]}${b[5]}-${b[6]}${b[7]}-${b[8]}${b[9]}-${b[10]}${b[11]}${b[12]}${b[13]}${b[14]}${b[15]}';
  }

  String generateShareId() => _generateUuid();

  Future<void> uploadShare(String code, Timetable timetable) async {
    final user = _authService.currentUser;
    final ownerName = user?.displayName ?? 'Anonymous';
    final campus = CampusService.currentCampus.name;
    final sectionsJson = timetable.selectedSections.map((s) => s.toJson()).toList();

    await _firestore.collection(FirestoreCollections.sharedTimetables).doc(code).set({
      'name': timetable.name,
      'ownerName': ownerName,
      'ownerId': _authService.bitsDocId,
      'campus': campus,
      'sections': sectionsJson,
      // Without this the receiver rebuilds a 2026-batch timetable as a units
      // one: the com cods survive on the sections, but the timetable itself
      // reopens filtered to the wrong half of the catalogue.
      'creditBasis': timetable.creditBasis.name,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<String> revokeAndReshare(Timetable timetable) async {
    if (timetable.shareId != null) {
      try {
        await _firestore.collection(FirestoreCollections.sharedTimetables).doc(timetable.shareId).delete();
      } catch (e) {
        SecureLogger.warning('SHARING', 'Failed to delete old share before reshare (non-fatal)', {'error': e.toString()});
      }
    }

    final newCode = _generateUuid();
    await uploadShare(newCode, timetable);
    return newCode;
  }

  Future<void> deleteShare(String shareId) async {
    await _firestore.collection(FirestoreCollections.sharedTimetables).doc(shareId).delete();
  }

  static String _sanitize(String input) {
    return input
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll(RegExp(r'javascript:', caseSensitive: false), '')
        .replaceAll(RegExp(r'on\w+=', caseSensitive: false), '')
        .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '')
        .trim();
  }

  static String _sanitizeCode(String input) {
    return input.replaceAll(RegExp(r'[^a-zA-Z0-9\-]'), '').toLowerCase();
  }

  /// The timetable in a link from the MCP server, or null if [code] isn't one.
  ///
  /// Such a link holds the picks themselves (`hyderabad.CSF212_L1_P1`, written
  /// by openLink in workers/tabulr-mcp) rather than the id of a stored share.
  /// Throws a [FormatException] with a message for the student when the picks
  /// can't be opened on [campus] with [courses].
  static Future<SharedTimetableData?> sharedFromPicks(
    String code,
    Campus campus,
    Future<List<Course>> Function() courses,
  ) async {
    final parts = code.trim().split('.');
    final linkCampus =
        Campus.values.where((c) => c.code == parts.first).firstOrNull;
    if (linkCampus == null || parts.length < 2) return null;
    if (linkCampus != campus) {
      throw FormatException(
        'This timetable is for ${linkCampus.displayName}. Switch to that campus, then open the link again.',
      );
    }
    String squash(String s) => s.replaceAll(RegExp(r'\s'), '');
    final byCode = {for (final c in await courses()) squash(c.courseCode): c};
    final picked = <Course>{};
    final sections = <SelectedSection>[];
    for (final part in parts.skip(1)) {
      final [courseCode, ...ids] = part.split('_');
      final course = byCode[courseCode];
      for (final id in ids) {
        final section =
            course?.sections.where((s) => squash(s.sectionId) == id).firstOrNull;
        if (course == null || section == null) {
          throw FormatException(
            '$courseCode $id is not in the current timetable. Ask your assistant to build it again.',
          );
        }
        picked.add(course);
        sections.add(SelectedSection(
          courseCode: course.courseCode,
          sectionId: section.sectionId,
          section: section,
        ));
      }
    }
    if (sections.isEmpty) return null;
    return SharedTimetableData(
      code: code,
      name: 'AI timetable',
      ownerName: 'your AI assistant',
      campus: campus.displayName,
      sections: sections,
      createdAt: DateTime.now(),
      creditBasis: picked.every((c) => c.offersBasis(CreditBasis.units))
          ? CreditBasis.units
          : CreditBasis.hours,
    );
  }

  Future<SharedTimetableData?> fetchSharedTimetable(String code) async {
    final picks = await sharedFromPicks(
      code,
      CampusService.currentCampus,
      CourseDataService().fetchCourses,
    );
    if (picks != null) return picks;
    final trimmed = _sanitizeCode(code);
    if (trimmed.isEmpty) return null;
    final doc = await _firestore.collection(FirestoreCollections.sharedTimetables).doc(trimmed).get();
    if (!doc.exists) return null;

    final data = doc.data()!;
    final sectionsRaw = data['sections'] as List<dynamic>? ?? [];
    final sections = <SelectedSection>[];
    for (final s in sectionsRaw) {
      final map = Map<String, dynamic>.from(s as Map);
      if (map['section'] is Map) {
        map['section'] = Map<String, dynamic>.from(map['section'] as Map);
        if (map['section']['schedule'] is List) {
          map['section']['schedule'] = (map['section']['schedule'] as List)
              .map((e) => e is Map ? Map<String, dynamic>.from(e) : e)
              .toList();
        }
      }
      sections.add(SelectedSection.fromJson(map));
    }

    return SharedTimetableData(
      code: trimmed,
      name: _sanitize(data['name'] as String? ?? 'Shared Timetable'),
      ownerName: _sanitize(data['ownerName'] as String? ?? 'Unknown'),
      campus: _sanitize(data['campus'] as String? ?? ''),
      sections: sections,
      creditBasis: CreditBasis.values.asNameMap()[data['creditBasis']] ??
          CreditBasis.units,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}
