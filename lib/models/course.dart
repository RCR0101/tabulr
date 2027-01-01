import '../utils/course_code.dart';
import '../utils/name_utils.dart';
import '../constants/app_constants.dart';
export '../constants/app_constants.dart' show TimeSlot, ExamSlotConstants;

/// What a course counts in. The two cannot be added together — 4 units and 12
/// credit hours are the same course, described for different batches.
enum CreditBasis {
  units('units'),
  hours('credit hours');

  const CreditBasis(this.label);

  /// For prose: "12 credit hours", "over the 25 units limit".
  final String label;
}

/// One way a course is on offer: a com cod and its credits. From 2026-27 some
/// courses are printed twice, in units and in contact hours for the 2026 batch.
class CourseVariant {
  const CourseVariant({
    required this.comCode,
    required this.credits,
    required this.creditHours,
  });

  /// 0 when the booklet prints no com cod (Goa 2026-27 dropped the column).
  final int comCode;
  final double credits;
  final double creditHours;

  /// Whether this row states contact hours instead of units.
  bool get isInHours => creditHours > 0 && credits == 0;

  CreditBasis get basis => isInHours ? CreditBasis.hours : CreditBasis.units;

  /// The number this variant contributes to a timetable's total.
  double get amount => isInHours ? creditHours : credits;

  factory CourseVariant.fromJson(Map<String, dynamic> json) => CourseVariant(
        comCode: (json['com_code'] ?? json['comCode'] as num?)?.toInt() ?? 0,
        credits: ((json['credits'] ?? 0) as num).toDouble(),
        creditHours:
            ((json['credit_hours'] ?? json['creditHours'] ?? 0) as num)
                .toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'com_code': comCode,
        'credits': credits,
        'credit_hours': creditHours,
      };
}

/// A course as offered in one semester on one campus. The JSON uses snake_case
/// from the uploader and camelCase from the app.
class Course {
  final String courseCode;
  final String courseTitle;
  final double lectureCredits;
  final double practicalCredits;
  final double totalCredits;

  /// Contact hours, or 0 where the booklet prints none. Not a multiple of
  /// [totalCredits]: CHEM U101 is 3 units and 7 hours.
  final double totalCreditHours;

  /// Every com cod this course was printed under. Two for a Pilani course that
  /// also has a 2026-batch row, empty for booklets with no com code column.
  final List<int> comCodes;

  /// Stored only when the course is on offer more than one way; [variants] is
  /// what callers should read, so the ordinary case needs no special handling.
  final List<CourseVariant> _storedVariants;

  /// The ways this course can be taken, always at least one.
  List<CourseVariant> get variants => _storedVariants.isNotEmpty
      ? _storedVariants
      : [
          CourseVariant(
            comCode: comCodes.isNotEmpty ? comCodes.first : 0,
            credits: totalCredits,
            creditHours: totalCreditHours,
          )
        ];

  /// Whether a student has to pick which way to take this course.
  bool get hasVariantChoice => _storedVariants.length > 1;

  /// The variant a selection means. Falls back to the first, which is what an
  /// older saved timetable — stored before com cods existed — resolves to.
  CourseVariant variantFor(int? comCode) => variants.firstWhere(
        (v) => v.comCode == comCode,
        orElse: () => variants.first,
      );

  /// Whether this course can be taken on [basis] at all.
  bool offersBasis(CreditBasis basis) => variants.any((v) => v.basis == basis);

  /// The variant to use on [basis], or null when the course is not offered
  /// that way.
  CourseVariant? variantOn(CreditBasis basis) =>
      variants.where((v) => v.basis == basis).firstOrNull;

  /// Every section offered for this course (L, P, and T combined).
  final List<Section> sections;

  /// What can be added to a timetable: [sections], or one [Section.unlisted]
  /// for a course the booklet prints without any, like most projects.
  List<Section> get addableSections =>
      sections.isEmpty ? [Section.unlisted()] : sections;

  /// No section has a class hour, so the course can never clash. Capped per
  /// timetable (see [AppLimits.maxUnscheduledCourses]).
  bool get isUnscheduled => sections.every((s) => s.isUnscheduled);

  /// A project or thesis. The booklet usually lists these with no sections even
  /// in the term they run, unlike the other section-less courses.
  bool get isProject =>
      RegExp(r'\b(PROJECTS?|THESIS|DISSERTATION)\b', caseSensitive: false)
          .hasMatch(courseTitle);
  final ExamSchedule? midSemExam;
  final ExamSchedule? endSemExam;

  Course({
    required this.courseCode,
    required this.courseTitle,
    required this.lectureCredits,
    required this.practicalCredits,
    required this.totalCredits,
    this.totalCreditHours = 0,
    this.comCodes = const [],
    List<CourseVariant> variants = const [],
    required this.sections,
    this.midSemExam,
    this.endSemExam,
  }) : _storedVariants = variants;

  /// This course with only some of its sections to choose from.
  Course withSections(List<Section> some) => _copy(sections: some);

  Course withTitle(String title) => _copy(title: title);

  Course _copy({String? title, List<Section>? sections}) => Course(
    courseCode: courseCode,
    courseTitle: title ?? courseTitle,
    lectureCredits: lectureCredits,
    practicalCredits: practicalCredits,
    totalCredits: totalCredits,
    totalCreditHours: totalCreditHours,
    comCodes: comCodes,
    variants: _storedVariants,
    sections: sections ?? this.sections,
    midSemExam: midSemExam,
    endSemExam: endSemExam,
  );

  Map<String, dynamic> toJson() {
    return {
      'courseCode': courseCode,
      'courseTitle': courseTitle,
      'lectureCredits': lectureCredits,
      'practicalCredits': practicalCredits,
      'totalCredits': totalCredits,
      'totalCreditHours': totalCreditHours,
      'comCodes': comCodes,
      if (_storedVariants.isNotEmpty)
        'variants': [for (final v in _storedVariants) v.toJson()],
      'sections': sections.map((s) => s.toJson()).toList(),
      'midSemExam': midSemExam?.toJson(),
      'endSemExam': endSemExam?.toJson(),
    };
  }

  /// Timetables saved before the catalogue loaded may repeat the code as a title.
  static String? usableTitle(String code, Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    return normalizeCourseCode(value) == normalizeCourseCode(code)
        ? null
        : value.trim();
  }

  factory Course.fromJson(Map<String, dynamic> json, {String? courseCode, String? resolvedTitle}) {
    final code = courseCode ?? json['courseCode'] ?? '';
    final title = usableTitle(code, resolvedTitle) ??
        usableTitle(code, json['courseTitle']) ??
        usableTitle(code, json['course_title']);
    final lecture = (json['lecture_credits'] ?? json['lectureCredits'] ?? 0).toDouble();
    final practical = (json['practical_credits'] ?? json['practicalCredits'] ?? 0).toDouble();
    // Prefer the stored unit count: projects, theses and labs carry units that
    // aren't L + P. Older data has no total.
    final storedTotal = json['total_credits'] ?? json['totalCredits'] ?? json['credits'];
    return Course(
      courseCode: code,
      courseTitle: title == null ? code : readableTitle(title),
      lectureCredits: lecture,
      practicalCredits: practical,
      totalCredits: storedTotal != null
          ? (storedTotal as num).toDouble()
          : lecture + practical,
      // 0 means the booklet printed no hours. Show "not published", don't guess
      // from units.
      totalCreditHours:
          ((json['total_credit_hours'] ?? json['totalCreditHours']) as num?)
                  ?.toDouble() ??
              0,
      comCodes: [
        for (final c in (json['com_codes'] ?? json['comCodes']) as List? ??
            const [])
          (c as num).toInt()
      ],
      variants: [
        for (final v in json['variants'] as List? ?? const [])
          CourseVariant.fromJson(Map<String, dynamic>.from(v as Map))
      ],
      sections: (json['sections'] as List?)
              ?.map((s) => Section.fromJson(s))
              .toList() ??
          [],
      midSemExam: (json['mid_sem_exam'] ?? json['midSemExam']) != null
          ? ExamSchedule.fromJson(json['mid_sem_exam'] ?? json['midSemExam'])
          : null,
      endSemExam: (json['end_sem_exam'] ?? json['endSemExam']) != null
          ? ExamSchedule.fromJson(json['end_sem_exam'] ?? json['endSemExam'])
          : null,
    );
  }
}

/// One lecture, practical or tutorial section of a [Course].
class Section {
  /// E.g. "L1", "P2", "T1".
  final String sectionId;
  final SectionType type;

  /// As the booklet has it, where a name in capitals runs the course.
  final String listedInstructor;

  /// For people to read: every name written the same way.
  late final String instructor = readableNames(listedInstructor);
  final String room;
  final List<ScheduleEntry> schedule;

  Section({
    required String sectionId,
    required this.type,
    required String instructor,
    required this.room,
    required this.schedule,
  }) : sectionId = idFromStore(sectionId), listedInstructor = instructor;

  /// Stands in for the section of a course listed with none.
  static const unlistedId = 'NA';

  /// Saved timetables, the MCP server and older open tabs all know it as 'TBA'.
  static const _storedUnlistedId = 'TBA';
  static String idFromStore(String id) => id == _storedUnlistedId ? unlistedId : id;
  static String idToStore(String id) => id == unlistedId ? _storedUnlistedId : id;

  factory Section.unlisted() => Section(
        sectionId: unlistedId,
        type: SectionType.L,
        instructor: '',
        room: '',
        schedule: const [],
      );

  /// Has no class hour on any day.
  bool get isUnscheduled =>
      schedule.every((e) => e.days.isEmpty || e.hours.isEmpty);

  // Convenience getters for backward compatibility
  List<DayOfWeek> get days => schedule.expand((entry) => entry.days).toSet().toList();
  List<int> get hours => schedule.expand((entry) => entry.hours).toList();

  Map<String, dynamic> toJson() {
    return {
      'sectionId': idToStore(sectionId),
      'type': type.toString(),
      'instructor': listedInstructor,
      'room': room,
      'schedule': schedule.map((entry) => entry.toJson()).toList(),
    };
  }

  static String dedupeInstructors(String field) {
    final seen = <String>{};
    final kept = <String>[];
    for (final name in field.split(',')) {
      final trimmed = name.trim();
      if (trimmed.isEmpty) continue;
      if (seen.add(trimmed.toLowerCase())) kept.add(trimmed);
    }
    return kept.join(', ');
  }

  factory Section.fromJson(Map<String, dynamic> json) {
    return Section(
      sectionId: json['sectionId'],
      type: SectionType.values.firstWhere(
        (e) => e.toString() == json['type'],
        orElse: () => SectionType.L,
      ),
      instructor: dedupeInstructors(json['instructor'] as String? ?? ''),
      room: json['room'],
      schedule: (json['schedule'] as List? ?? const [])
          .map((entry) => ScheduleEntry.fromJson(entry))
          .toList(),
    );
  }
}

/// A set of days × hours when a section meets (cartesian: every listed day
/// at every listed hour). Multiple entries per section allow disjoint
/// day/hour blocks.
class ScheduleEntry {
  final List<DayOfWeek> days;

  /// 1-based hour indices (1 = 8:00 AM, see [TimeSlotInfo.hourSlotNames]).
  final List<int> hours;

  ScheduleEntry({
    required this.days,
    required this.hours,
  });

  Map<String, dynamic> toJson() {
    return {
      'days': days.map((d) => d.toString()).toList(),
      'hours': hours,
    };
  }

  factory ScheduleEntry.fromJson(Map<String, dynamic> json) {
    return ScheduleEntry(
      // Drop an unrecognised day: a class on the wrong weekday is worse than a
      // missing one.
      days: (json['days'] as List)
          .map((d) => DayOfWeek.values
              .cast<DayOfWeek?>()
              .firstWhere((e) => e.toString() == d, orElse: () => null))
          .whereType<DayOfWeek>()
          .toList(),
      hours: List<int>.from(json['hours']),
    );
  }
}


/// Date + time-slot for a midsem or comprehensive exam.
class ExamSchedule {
  /// Date only (time component is midnight); the actual exam window is
  /// determined by [timeSlot] and the campus.
  final DateTime date;
  final TimeSlot timeSlot;

  ExamSchedule({
    required this.date,
    required this.timeSlot,
  });

  Map<String, dynamic> toJson() {
    return {
      'date': date.toIso8601String(),
      'timeSlot': timeSlot.toString(),
    };
  }

  factory ExamSchedule.fromJson(Map<String, dynamic> json) {
    // Parse only the date part to avoid timezone issues
    final dateString = json['date'] as String;
    final dateParts = dateString.split('T')[0].split('-');
    final year = int.parse(dateParts[0]);
    final month = int.parse(dateParts[1]);
    final day = int.parse(dateParts[2]);
    
    return ExamSchedule(
      date: DateTime(year, month, day),
      // Defensive: an unrecognised slot keeps the (correct) exam date rather
      // than failing the whole timetable load. FN is a neutral fallback.
      timeSlot: TimeSlot.values.firstWhere(
        (e) => e.toString() == json['timeSlot'],
        orElse: () => TimeSlot.FN,
      ),
    );
  }
}

/// L = Lecture, P = Practical, T = Tutorial.
enum SectionType { L, P, T }

/// Monday through Saturday; [T] is Tuesday, [Th] is Thursday.
// ignore: constant_identifier_names
enum DayOfWeek { M, T, W, Th, F, S }

/// Turns hours and exam [TimeSlot]s into clock times, with per-campus exam
/// windows.
class TimeSlotInfo {
  static const Map<TimeSlot, String> timeSlotNames =
      ExamSlotConstants.defaultTimeSlotNames;

  static final Map<int, String> hourSlotNames = ScheduleConstants.hourSlotNames;

  static String getTimeSlotName(TimeSlot slot, {String? campus}) {
    if (campus != null &&
        ExamSlotConstants.campusTimeSlotNames.containsKey(campus)) {
      return ExamSlotConstants.campusTimeSlotNames[campus]![slot] ?? '';
    }
    return timeSlotNames[slot] ?? '';
  }

  static String getHourSlotName(int hour) {
    return hourSlotNames[hour] ?? '';
  }

  static String getHourRangeName(List<int> hours) {
    if (hours.isEmpty) return '';
    if (hours.length == 1) return getHourSlotName(hours.first);
    final sorted = [...hours]..sort();
    String startTime = hourSlotNames[sorted.first]?.split('-')[0] ?? '';
    String endTime = hourSlotNames[sorted.last]?.split('-')[1] ?? '';
    return '$startTime-$endTime';
  }

  static List<String> getScheduleEntryNames(List<ScheduleEntry> schedule) {
    List<String> result = [];
    for (var entry in schedule) {
      for (var day in entry.days) {
        String dayStr = day.toString().split('.').last;
        String hourStr = getHourRangeName(entry.hours);
        result.add('$dayStr $hourStr');
      }
    }
    return result;
  }

  static String getFormattedSchedule(List<ScheduleEntry> schedule) {
    if (schedule.isEmpty) return '';
    return getScheduleEntryNames(schedule).join(', ');
  }

  /// "M W F · 10 AM": days sharing an hour are grouped. [longDays] writes "Tue"
  /// instead of "T".
  static String compactSchedule(
    List<ScheduleEntry> schedule, {
    bool longDays = false,
  }) {
    if (schedule.isEmpty) return '';
    return schedule
        .map((entry) {
          final days = entry.days
              .map((d) => longDays ? DayConstants.shortLabels[d.index] : d.name)
              .join(' ');
          final hours = getHourRangeName(entry.hours);
          return hours.isEmpty ? days : '$days · $hours';
        })
        .join('  ·  ');
  }

  static List<TimeSlot> getMidSemSlots() {
    return [TimeSlot.MS1, TimeSlot.MS2, TimeSlot.MS3, TimeSlot.MS4];
  }

  static List<TimeSlot> getEndSemSlots() {
    return [TimeSlot.FN, TimeSlot.AN];
  }
}

/// A day and one of its hours. Hour 1 is 8 AM.
typedef WeekHour = (DayOfWeek, int);

/// The room, or '' when the booklet gives none.
String roomOf(String room) => room.trim() == 'TBA' ? '' : room.trim();

/// A room, or that the booklet gives none.
String roomLabel(String room) => switch (room.trim()) {
  '' || 'TBA' => 'No room listed',
  final named => named,
};
