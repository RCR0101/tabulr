import '../../utils/name_utils.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../../constants/app_constants.dart';
import '../../utils/error_messages.dart';
import '../ui/secure_logger.dart';
import 'campus_service.dart';
import 'local_cache_service.dart';
import 'server_reads.dart';

/// Represents a single schedule entry for a professor's class
class ProfessorScheduleEntry {
  final String courseCode;
  final String courseTitle;
  final String sectionId;
  final String room;
  final List<String> days; // e.g., ['DayOfWeek.M', 'DayOfWeek.W']
  final List<int> hours; // e.g., [1, 2]

  ProfessorScheduleEntry({
    required this.courseCode,
    required this.courseTitle,
    required this.sectionId,
    required this.room,
    required this.days,
    required this.hours,
  });

  /// Reads both spellings: functions/admin.js writes snake_case, the local
  /// cache writes camelCase.
  factory ProfessorScheduleEntry.fromJson(Map<String, dynamic> json) {
    return ProfessorScheduleEntry(
      courseCode: json['course_code'] ?? json['courseCode'] ?? '',
      courseTitle: readableTitle(json['course_title'] ?? json['courseTitle'] ?? ''),
      sectionId: json['section_id'] ?? json['sectionId'] ?? '',
      room: json['room'] ?? '',
      days: List<String>.from(json['days'] ?? []),
      hours: List<int>.from(json['hours'] ?? []),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'courseCode': courseCode,
      'courseTitle': courseTitle,
      'sectionId': sectionId,
      'room': room,
      'days': days,
      'hours': hours,
    };
  }

  List<String> get dayAbbreviations {
    return days.map((d) => d.replaceAll('DayOfWeek.', '')).toList();
  }

  String get hourRangeString {
    if (hours.isEmpty) return '';

    if (hours.length == 1) {
      return ScheduleConstants.hourSlotNames[hours.first] ?? '';
    }

    final sortedHours = List<int>.from(hours)..sort();
    final startHour = sortedHours.first;
    final endHour = sortedHours.last;
    final startTime = ScheduleConstants.hourSlotNames[startHour]?.split('-')[0] ?? '';
    final endTime = ScheduleConstants.hourSlotNames[endHour]?.split('-')[1] ?? '';
    return '$startTime-$endTime';
  }

  /// Check if this schedule entry is happening at the given day and hour
  bool isAtDayAndHour(String dayAbbr, int hour) {
    final dayMatch = days.any((d) => d.replaceAll('DayOfWeek.', '') == dayAbbr);
    final hourMatch = hours.contains(hour);
    return dayMatch && hourMatch;
  }
}

class Professor {
  final String id;
  final String name;
  final String chamber;
  final String? email;
  final String? contact;
  final List<ProfessorScheduleEntry> schedule;
  final DateTime createdAt;
  final DateTime updatedAt;

  Professor({
    required this.id,
    required this.name,
    required this.chamber,
    this.email,
    this.contact,
    required this.schedule,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Professor.fromJson(Map<String, dynamic> json) {
    return Professor(
      id: json['id'] ?? '',
      name: titleCaseName(json['name'] ?? ''),
      chamber: json['chamber'] ?? 'Unavailable',
      email: json['email'] as String?,
      contact: json['contact'] as String?,
      schedule: (json['schedule'] as List<dynamic>?)
              ?.map((e) => ProfessorScheduleEntry.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      createdAt: json['createdAt'] is Timestamp
          ? (json['createdAt'] as Timestamp).toDate()
          : DateTime.tryParse(json['createdAt']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: json['updatedAt'] is Timestamp
          ? (json['updatedAt'] as Timestamp).toDate()
          : DateTime.tryParse(json['updatedAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'chamber': chamber,
      if (email != null) 'email': email,
      if (contact != null) 'contact': contact,
      'schedule': schedule.map((e) => e.toJson()).toList(),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  bool isCurrentlyOccupied() {
    if (schedule.isEmpty) return false;

    final now = DateTime.now();
    final currentDayAbbr = _getDayAbbreviation(now.weekday);
    final currentHour = _getCurrentHourSlot(now);

    if (currentDayAbbr == null || currentHour == null) return false;

    return schedule.any((entry) => entry.isAtDayAndHour(currentDayAbbr, currentHour));
  }

  ProfessorScheduleEntry? getCurrentClass() {
    if (schedule.isEmpty) return null;

    final now = DateTime.now();
    final currentDayAbbr = _getDayAbbreviation(now.weekday);
    final currentHour = _getCurrentHourSlot(now);

    if (currentDayAbbr == null || currentHour == null) return null;

    try {
      return schedule.firstWhere(
        (entry) => entry.isAtDayAndHour(currentDayAbbr, currentHour),
      );
    } catch (e) {
      return null;
    }
  }

  Map<String, List<ProfessorScheduleEntry>> getScheduleByDay() {
    final Map<String, List<ProfessorScheduleEntry>> grouped = {};

    for (final entry in schedule) {
      for (final day in entry.dayAbbreviations) {
        grouped.putIfAbsent(day, () => []);
        grouped[day]!.add(entry);
      }
    }

    for (final day in grouped.keys) {
      grouped[day]!.sort((a, b) {
        final aMinHour = a.hours.isEmpty ? 0 : a.hours.reduce((a, b) => a < b ? a : b);
        final bMinHour = b.hours.isEmpty ? 0 : b.hours.reduce((a, b) => a < b ? a : b);
        return aMinHour.compareTo(bMinHour);
      });
    }

    return grouped;
  }

  static String? _getDayAbbreviation(int weekday) {
    if (weekday < 1 || weekday > DayConstants.singleChar.length) return null;
    return DayConstants.singleChar[weekday - 1];
  }

  static int? _getCurrentHourSlot(DateTime time) {
    final totalMinutes = time.hour * 60 + time.minute;

    // The BITS hour slot for a time (1 = 8:00, 12 = 19:00).
    for (final entry in ScheduleConstants.hourToTime.entries) {
      final start = entry.value[0] * 60 + entry.value[1];
      if (totalMinutes >= start && totalMinutes < start + 50) return entry.key;
    }

    return null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Professor &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Professor(id: $id, name: $name, chamber: $chamber, scheduleCount: ${schedule.length})';
}

class ProfessorService extends ChangeNotifier {
  static final ProfessorService _instance = ProfessorService._internal();
  factory ProfessorService() => _instance;
  ProfessorService._internal();

  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  final LocalCacheService _localCache = LocalCacheService();

  List<Professor> _professors = [];
  bool _isLoading = false;
  String? _error;

  String? _loadedCampusId;

  List<Professor> get cachedProfessors => List.unmodifiable(_professors);
  bool get isLoading => _isLoading;
  String? get error => _error;

  /// A student's correction. An admin applies it from Professor Chambers.
  Future<void> suggestChamber(Professor professor, String chamber, {required String email}) {
    return _firestore.collection(FirestoreCollections.chamberSuggestions).add({
      'campus': CampusService.campusId,
      'professorId': professor.id,
      'professorName': professor.name,
      'chamber': chamber.trim(),
      'submittedBy': email,
      'status': 'pending',
      'submittedAt': FieldValue.serverTimestamp(),
    });
  }

  /// The newest load. An older one finishing late is dropped.
  int _loadSeq = 0;

  void forgetAccount() {
    _loadSeq++;
    _professors = [];
    _loadedCampusId = null;
    _isLoading = false;
    _error = null;
  }

  Future<void> loadProfessors({bool forceRefresh = false}) async {
    final campusId = CampusService.campusId;
    // An empty directory counts as loaded: not every campus has one.
    if (!forceRefresh && _loadedCampusId == campusId) {
      // After P → H → P, H's load won't clear the spinner, so do it here.
      if (_isLoading || _error != null) {
        _isLoading = false;
        _error = null;
        notifyListeners();
      }
      return;
    }

    // Pinned to the campus this load started for, in case it changes.
    final cacheKey = 'professors_$campusId';
    final seq = ++_loadSeq;
    bool current() => seq == _loadSeq && campusId == CampusService.campusId;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      if (!forceRefresh) {
        final cached = await _localCache.readIfFresh(
          cacheKey,
          metadataRef: _firestore.doc('admin_metadata/$cacheKey'),
        );
        if (!current()) return;
        if (cached != null) {
          _professors = cached.map((m) => Professor.fromJson(m)).toList();
          _loadedCampusId = campusId;
          _error = null;
          SecureLogger.info('ProfessorService', 'Loaded ${_professors.length} professors from cache');
          _isLoading = false;
          notifyListeners();
          return;
        }
      }

      final readAt = DateTime.now();
      final snapshot = await _firestore
          .collection(FirestoreCollections.reference).doc(FirestoreCollections.professors).collection('$campusId-entries')
          .orderBy('name')
          .read();

      if (!current()) return;
      final rawDocs = snapshot.docs.map((doc) => doc.data()).toList();
      await _localCache.write(cacheKey, rawDocs, readAt: readAt);
      if (!current()) return;
      _professors = rawDocs.map((m) => Professor.fromJson(m)).toList();
      _loadedCampusId = campusId;
      _error = null; // a failed load for another campus may have set it

      SecureLogger.info('ProfessorService', 'Loaded ${_professors.length} professors');
    } catch (e) {
      SecureLogger.error('ProfessorService', 'Failed to load professors', e);
      if (current()) {
        _error = getUserFriendlyError('Failed to load professors: $e');
      }
    } finally {
      // A superseded load must not hide the spinner of the current campus's
      // load, or the empty state flashes "No professors" while it runs.
      if (current()) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> refresh() async {
    await loadProfessors(forceRefresh: true);
  }

  /// Never call this from app code.
  @visibleForTesting
  void seedForTest(List<Professor> professors) {
    _professors = professors;
    _loadedCampusId = CampusService.campusId;
    _isLoading = false;
    _error = null;
  }
}
