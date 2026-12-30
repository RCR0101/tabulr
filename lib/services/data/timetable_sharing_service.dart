import 'student_features.dart';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../../models/course.dart';
import '../../models/timetable.dart';
import 'auth_service.dart';
import 'campus_service.dart';
import 'config_service.dart';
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

  /// The term it was built in. Null for shares written before it was stored.
  final String? term;

  SharedTimetableData({
    required this.code,
    required this.name,
    required this.ownerName,
    required this.campus,
    required this.sections,
    required this.createdAt,
    this.creditBasis = CreditBasis.units,
    this.term,
  });

  SharedTimetableData named(String name) => SharedTimetableData(
        code: code,
        name: name,
        ownerName: ownerName,
        campus: campus,
        sections: sections,
        createdAt: createdAt,
        creditBasis: creditBasis,
        term: term,
      );

  /// Its sections that [catalogue] still has, and the names of those it doesn't.
  ({List<SelectedSection> here, List<String> gone}) splitBy(
    List<Course> catalogue,
  ) {
    final ids = {
      for (final c in catalogue)
        for (final s in c.addableSections) '${c.courseCode}|${s.sectionId}',
    };
    final here = <SelectedSection>[];
    final gone = <String>[];
    for (final s in sections) {
      ids.contains('${s.courseCode}|${s.sectionId}')
          ? here.add(s)
          : gone.add('${s.courseCode}-${s.sectionId}');
    }
    return (here: here, gone: gone);
  }

  /// Why this can't be used on [current] in [currentTerm], or null. The same
  /// section ids are other classes elsewhere. A null [current] takes any campus,
  /// for when only the class times matter.
  String? importProblem(Campus? current, String currentTerm) {
    final from = Campus.values.where((c) => c.code == campus).firstOrNull;
    if (current != null && from != null && from != current) {
      return 'This timetable is for ${from.displayName}. Switch to that campus, then open the link again.';
    }
    if (ConfigService.isTermPast(currentTerm: currentTerm, term: term)) {
      return 'This timetable was made for another semester, so its sections are not the same classes now.';
    }
    return null;
  }
}

class TimetableSharingService {
  static final TimetableSharingService _instance = TimetableSharingService._internal();
  factory TimetableSharingService() => _instance;
  TimetableSharingService._internal();

  @visibleForTesting
  FirebaseFirestore? firestoreForTest;

  FirebaseFirestore get _firestore =>
      firestoreForTest ?? FirebaseFirestore.instance;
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

  Map<String, dynamic> _snapshot(Timetable timetable) {
    final user = _authService.currentUser;
    final ownerName = user?.displayName ?? 'Anonymous';
    final campus = timetable.campus.code;
    final sectionsJson = timetable.selectedSections.map((s) => s.toJson()).toList();

    return {
      'name': timetable.name,
      'ownerName': ownerName,
      // Everyone with the link can read this document, so never the BITS id.
      'ownerId': user?.uid,
      'campus': campus,
      'sections': sectionsJson,
      // Without this a 2026-batch timetable reopens as a units one.
      'creditBasis': timetable.creditBasis.name,
      if (timetable.term != null && timetable.term!.isNotEmpty)
        'term': timetable.term,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }

  // A different device may have revoked this saved timetable's old link.
  Future<String> publish(Timetable week) async {
    if (!StudentFeature.sharing.enabled) throw StateError('Sharing is paused');
    final ref = _firestore.collection(FirestoreCollections.sharedTimetables).doc(week.shareId!);
    final previous = await ref.get(const GetOptions(source: Source.server));
    final code = previous.data()?['revoked'] == true ? generateShareId() : ref.id;
    await ref.parent.doc(code).set(_snapshot(week));
    return code;
  }

  Future<void> revoke(String code) => _firestore
      .collection(FirestoreCollections.sharedTimetables).doc(code).set({'revoked': true});

  Future<String> revokeAndReshare(Timetable timetable) async {
    if (!StudentFeature.sharing.enabled) throw StateError('Sharing is paused');
    final shares = _firestore.collection(FirestoreCollections.sharedTimetables);
    final batch = _firestore.batch();
    if (timetable.shareId != null) {
      final old = shares.doc(timetable.shareId);
      // Another device may have ended it already, and that can't be done twice.
      final now = await old.get(const GetOptions(source: Source.server));
      if (now.exists && now.data()?['revoked'] != true) batch.set(old, {'revoked': true});
    }
    final newCode = generateShareId();
    batch.set(shares.doc(newCode), _snapshot(timetable));
    await batch.commit();
    return newCode;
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

  /// The term [courses] are for (`2026-1`), read off their own compre dates, or
  /// null before any are set. Mirrors termOf in workers/tabulr-mcp/src/tools.js.
  static String? termOf(Iterable<Course> courses) {
    final dates = [
      for (final c in courses)
        if (c.endSemExam != null) c.endSemExam!.date,
    ]..sort();
    if (dates.isEmpty) return null;
    final mid = dates[dates.length ~/ 2];
    final half = mid.month >= 10 || mid.month <= 2 ? 1 : mid.month <= 6 ? 2 : 3;
    return '${mid.month >= 10 ? mid.year : mid.year - 1}-$half';
  }

  /// Mirrors linkCheck in workers/tabulr-mcp/src/tools.js.
  static String linkCheck(String s) =>
      s.codeUnits.fold(7, (h, c) => (h * 131 + c) % 2147483629).toRadixString(36);

  /// The timetable in a link from the MCP server, or null if [code] isn't one.
  /// The link holds the picks themselves; openLink in
  /// workers/tabulr-mcp/src/tools.js writes it. Throws a [FormatException] with
  /// a message for the student when they can't be opened.
  static Future<SharedTimetableData?> sharedFromPicks(
    String code,
    Campus campus,
    Future<List<Course>> Function() courses,
  ) async {
    final [head, ...rest] = code.trim().split('.');
    final [campusCode, ...termParts] = head.split('-');
    final linkCampus =
        Campus.values.where((c) => c.code == campusCode).firstOrNull;
    if (linkCampus == null || rest.isEmpty) return null;
    final name = rest.last.startsWith('~') ? rest.removeLast().substring(1) : '';
    if (rest.length < 2 || rest.removeLast() != linkCheck([head, ...rest].join('.'))) {
      throw const FormatException(
        'This link is incomplete or was changed on the way. Ask your assistant for it again.',
      );
    }
    if (linkCampus != campus) {
      throw FormatException(
        'This timetable is for ${linkCampus.displayName}. Switch to that campus, then open the link again.',
      );
    }
    final available = await courses();
    final term = termParts.join('-');
    final now = termOf(available);
    if (term != 'x' && now != null && term != now) {
      // The same section ids are different classes in another semester.
      throw const FormatException(
        'This timetable was made for another semester, so its sections are not the same classes now. Ask your assistant to build it again.',
      );
    }
    String squash(String s) => s.replaceAll(RegExp(r'\s'), '');
    final byCode = {for (final c in available) squash(c.courseCode): c};
    final byType = <(String, SectionType), String>{};
    final picked = <Course>{};
    final sections = <SelectedSection>[];
    for (final part in rest) {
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
        final key = (course.courseCode, section.type);
        final prior = byType[key];
        if (prior == section.sectionId) continue;
        if (prior != null) {
          throw FormatException('Choose one of $courseCode $prior or ${section.sectionId} before importing.');
        }
        byType[key] = section.sectionId;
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
      name: _linkName(name),
      ownerName: 'your AI assistant',
      campus: campus.displayName,
      sections: sections,
      createdAt: DateTime.now(),
      creditBasis: picked.every((c) => c.offersBasis(CreditBasis.units))
          ? CreditBasis.units
          : CreditBasis.hours,
    );
  }

  /// Only a suggestion, and anyone can type a link: short, plain, editable.
  static String _linkName(String raw) {
    final name = _sanitize(raw.replaceAll('_', ' '));
    if (name.isEmpty) return 'My timetable';
    return name.length > 60 ? name.substring(0, 60) : name;
  }

  Future<SharedTimetableData?> fetchSharedTimetable(String code) async {
    final picks = await sharedFromPicks(
      code,
      CampusService.currentCampus,
      CourseDataService().fetchCourses,
    );
    if (picks != null) return picks;
    if (!StudentFeature.links.enabled) throw const FormatException('Shared links are paused.');
    final trimmed = _sanitizeCode(code);
    if (trimmed.isEmpty) return null;
    final doc = await _firestore.collection(FirestoreCollections.sharedTimetables).doc(trimmed).get(const GetOptions(source: Source.server));
    if (!StudentFeature.links.enabled) throw const FormatException('Shared links are paused.');
    if (!doc.exists) return null;

    final data = doc.data()!;
    if (data['revoked'] == true) return null;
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
      term: data['term'] as String?,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}
