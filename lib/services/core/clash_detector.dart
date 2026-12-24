import '../../constants/app_constants.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../utils/datetime_utils.dart';
import '../data/campus_service.dart';

/// Detects class and exam clashes between selected sections.
class ClashDetector {
  /// Returns all class-time and exam clashes among [selectedSections].
  static List<ClashWarning> detectClashes(List<SelectedSection> selectedSections, List<Course> courses) {
    List<ClashWarning> warnings = [];

    warnings.addAll(_detectRegularClassClashes(selectedSections));
    warnings.addAll(_detectExamClashes(selectedSections, courses));
    return warnings;
  }

  static List<ClashWarning> _detectRegularClassClashes(List<SelectedSection> selectedSections) {
    List<ClashWarning> warnings = [];
    Map<String, List<SelectedSection>> dayHourMap = {};

    for (var selectedSection in selectedSections) {
      // Use the new schedule structure that properly handles day-hour pairings
      for (var scheduleEntry in selectedSection.section.schedule) {
        for (var day in scheduleEntry.days) {
          for (var hour in scheduleEntry.hours) {
            String key = '${day.toString()}_$hour';
            dayHourMap[key] ??= [];
            dayHourMap[key]!.add(selectedSection);
          }
        }
      }
    }

    for (var entry in dayHourMap.entries) {
      if (entry.value.length > 1) {
        // Always flag time conflicts, regardless of course
        var conflictingSections = entry.value;
        var dayHour = entry.key.split('_');
        var day = dayHour[0];
        var hour = int.parse(dayHour[1]);

        var sectionDetails = conflictingSections.map((s) => '${s.courseCode}-${s.sectionId}').join(', ');
        var dayEnum = DayOfWeek.values.firstWhere(
          (d) => d.toString() == day,
          orElse: () => DayOfWeek.M,
        );
        var dayName = getDayName(dayEnum);

        warnings.add(ClashWarning(
          type: ClashType.regularClass,
          message: 'Class time clash on $dayName at ${TimeSlotInfo.getHourSlotName(hour)} between: $sectionDetails',
          conflictingCourses: conflictingSections.map((s) => s.courseCode).toList(),
          severity: ClashSeverity.error,
        ));
      }
    }

    return warnings;
  }

  /// Looks up a course by code, or null when it is gone. Pass [index] when
  /// checking many courses.
  static Course? _findCourse(List<Course> courses, String courseCode,
      [Map<String, Course>? index]) {
    if (index != null) return index[courseCode];
    for (final c in courses) {
      if (c.courseCode == courseCode) return c;
    }
    return null;
  }

  /// Looks up a section by id within [course], returning null when not found.
  static Section? _findSection(Course course, String sectionId) {
    for (final s in course.sections) {
      if (s.sectionId == sectionId) return s;
    }
    return null;
  }

  static List<ClashWarning> _detectExamClashes(List<SelectedSection> selectedSections, List<Course> courses) {
    List<ClashWarning> warnings = [];

    Map<String, Set<String>> midSemClashes = {};
    Map<String, Set<String>> endSemClashes = {};

    for (var selectedSection in selectedSections) {
      final course = _findCourse(courses, selectedSection.courseCode);
      if (course == null) continue; // Skip unknown course instead of throwing

      if (course.midSemExam != null) {
        String midSemKey = '${course.midSemExam!.date.toIso8601String()}_${course.midSemExam!.timeSlot}';
        midSemClashes[midSemKey] ??= <String>{};
        midSemClashes[midSemKey]!.add(course.courseCode);
      }

      if (course.endSemExam != null) {
        String endSemKey = '${course.endSemExam!.date.toIso8601String()}_${course.endSemExam!.timeSlot}';
        endSemClashes[endSemKey] ??= <String>{};
        endSemClashes[endSemKey]!.add(course.courseCode);
      }
    }

    for (var entry in midSemClashes.entries) {
      if (entry.value.length > 1) {
        var keyParts = entry.key.split('_');
        var date = DateTime.parse(keyParts[0]);
        var timeSlot = TimeSlot.values.firstWhere((e) => e.toString() == keyParts[1]);

        warnings.add(ClashWarning(
          type: ClashType.midSemExam,
          message: 'MidSem exam clash on ${formatExamDate(date)} ${TimeSlotInfo.getTimeSlotName(timeSlot, campus: CampusService.campusId)}',
          conflictingCourses: entry.value.toList(),
          severity: ClashSeverity.error,
          examDate: date,
        ));
      }
    }

    for (var entry in endSemClashes.entries) {
      if (entry.value.length > 1) {
        var keyParts = entry.key.split('_');
        var date = DateTime.parse(keyParts[0]);
        var timeSlot = TimeSlot.values.firstWhere((e) => e.toString() == keyParts[1]);

        warnings.add(ClashWarning(
          type: ClashType.endSemExam,
          message: 'EndSem exam clash on ${formatExamDate(date)} ${TimeSlotInfo.getTimeSlotName(timeSlot, campus: CampusService.campusId)}',
          conflictingCourses: entry.value.toList(),
          severity: ClashSeverity.error,
          examDate: date,
        ));
      }
    }

    return warnings;
  }

  /// Whether [newSection] can be added without a clash. [evaluateAdd] also
  /// gives the reason.
  static bool canAddSection(SelectedSection newSection, List<SelectedSection> currentSections, List<Course> courses) {
    return evaluateAdd(newSection, currentSections, courses).isAllowed;
  }

  /// Checks adding [newSection] and gives the reason when refused: duplicate
  /// type first, then class clash, then exam clash, as only exam clashes are
  /// overridable. [allowExamClash] and [allowSectionClash] permit those
  /// clashes; duplicate types are never allowed.
  static AddSectionCheck evaluateAdd(
    SelectedSection newSection,
    List<SelectedSection> currentSections,
    List<Course> courses, {
    bool allowExamClash = false,
    bool allowSectionClash = false,
  }) {
    // One L, one P and one T per course.
    final duplicates = currentSections.where(
      (s) => s.courseCode == newSection.courseCode && s.section.type == newSection.section.type
    );
    if (duplicates.isNotEmpty) {
      final typeName = getSectionTypeName(newSection.section.type).toLowerCase();
      return AddSectionCheck.blocked(
        AddBlockReason.duplicateSectionType,
        '${newSection.courseCode} already has a $typeName section '
        '(${duplicates.first.sectionId}). Remove it before adding ${newSection.sectionId}.',
        conflictingCourses: [newSection.courseCode],
      );
    }

    // A course with no class hours can't clash, so nothing else would stop a
    // timetable filling up with them.
    bool unscheduled(SelectedSection s) =>
        _findCourse(courses, s.courseCode)?.isUnscheduled ??
        s.section.isUnscheduled;
    if (unscheduled(newSection)) {
      final others = {
        for (final s in currentSections)
          if (s.courseCode != newSection.courseCode && unscheduled(s))
            s.courseCode,
      };
      if (others.length >= AppLimits.maxUnscheduledCourses) {
        return AddSectionCheck.blocked(
          AddBlockReason.tooManyUnscheduled,
          'You can add up to ${AppLimits.maxUnscheduledCourses} courses with no '
          'class hours. Remove one of ${others.join(', ')} first.',
          conflictingCourses: others.toList(),
        );
      }
    }

    // Only conflicts the new section itself causes — a pre-existing clash
    // elsewhere in the timetable must not block unrelated additions.
    if (!allowSectionClash) {
      final classConflicts = checkScheduleConflicts(newSection.section, currentSections);
      if (classConflicts.isNotEmpty) {
        final first = classConflicts.first;
        return AddSectionCheck.blocked(
          AddBlockReason.classClash,
          '${newSection.courseCode}-${newSection.sectionId} meets ${getDayName(first.day)} '
          '${first.time}, when ${first.conflictingCourse}-${first.conflictingSectionId} already meets.',
          conflictingCourses: classConflicts.map((c) => c.conflictingCourse).toSet().toList(),
        );
      }
    }

    if (!allowExamClash) {
      final examClash = _firstExamClash(newSection, currentSections, courses);
      if (examClash != null) return examClash;
    }

    return const AddSectionCheck.allowed();
  }

  /// First exam collision between [newSection]'s course and any selected course,
  /// or null when there is none. Unknown courses are skipped rather than thrown.
  static AddSectionCheck? _firstExamClash(
    SelectedSection newSection,
    List<SelectedSection> currentSections,
    List<Course> courses,
  ) {
    final newCourse = _findCourse(courses, newSection.courseCode);
    if (newCourse == null) return null;

    for (final existingSection in currentSections) {
      if (existingSection.courseCode == newSection.courseCode) continue;

      final existingCourse = _findCourse(courses, existingSection.courseCode);
      if (existingCourse == null) continue;

      final mid = newCourse.midSemExam;
      final otherMid = existingCourse.midSemExam;
      if (mid != null && otherMid != null && _examTimesConflict(mid, otherMid)) {
        return AddSectionCheck.blocked(
          AddBlockReason.examClash,
          'Midsem clash: ${newCourse.courseCode} and ${existingCourse.courseCode} both sit on '
          '${formatExamDate(mid.date)}, ${TimeSlotInfo.getTimeSlotName(mid.timeSlot, campus: CampusService.campusId)}.',
          conflictingCourses: [existingCourse.courseCode],
        );
      }

      final end = newCourse.endSemExam;
      final otherEnd = existingCourse.endSemExam;
      if (end != null && otherEnd != null && _examTimesConflict(end, otherEnd)) {
        return AddSectionCheck.blocked(
          AddBlockReason.examClash,
          'Compre clash: ${newCourse.courseCode} and ${existingCourse.courseCode} both sit on '
          '${formatExamDate(end.date)}, ${TimeSlotInfo.getTimeSlotName(end.timeSlot, campus: CampusService.campusId)}.',
          conflictingCourses: [existingCourse.courseCode],
        );
      }
    }

    return null;
  }

  /// Short exam date, e.g. "15 Dec". Shared with the UI so the toast, the
  /// warning banner and the clash list all phrase dates the same way.
  static String formatExamDate(DateTime date) => formatDayMonth(date);

  static bool _examTimesConflict(ExamSchedule exam1, ExamSchedule exam2) {
    return exam1.date.day == exam2.date.day &&
           exam1.date.month == exam2.date.month &&
           exam1.date.year == exam2.date.year &&
           exam1.timeSlot == exam2.timeSlot;
  }

  // ── Add/Swap screen conflict-detection methods ──────────────────────

  static List<ConflictInfo> checkScheduleConflicts(
    Section section,
    List<SelectedSection> currentTimetableSections,
  ) {
    final conflicts = <ConflictInfo>[];

    for (final scheduleEntry in section.schedule) {
      for (final day in scheduleEntry.days) {
        for (final hour in scheduleEntry.hours) {
          for (final currentSelected in currentTimetableSections) {
            for (final currentScheduleEntry in currentSelected.section.schedule) {
              if (currentScheduleEntry.days.contains(day) && currentScheduleEntry.hours.contains(hour)) {
                conflicts.add(ConflictInfo(
                  conflictingCourse: currentSelected.courseCode,
                  conflictingSectionId: currentSelected.sectionId,
                  day: day,
                  time: TimeSlotInfo.getHourSlotName(hour),
                ));
              }
            }
          }
        }
      }
    }

    return conflicts;
  }

  static List<ConflictInfo> checkExamConflicts(
    Course newCourse,
    List<SelectedSection> currentTimetableSections,
    List<Course> availableCourses, [
    Map<String, Course>? courseIndex,
  ]) {
    final conflicts = <ConflictInfo>[];

    if (newCourse.midSemExam != null) {
      for (final currentSelected in currentTimetableSections) {
        final currentCourse = _findCourse(availableCourses, currentSelected.courseCode, courseIndex);
        if (currentCourse == null) continue;

        if (currentCourse.midSemExam != null) {
          if (examDatesConflict(newCourse.midSemExam!, currentCourse.midSemExam!)) {
            conflicts.add(ConflictInfo(
              conflictingCourse: currentSelected.courseCode,
              conflictingSectionId: 'Mid-Sem Exam',
              day: DayOfWeek.M,
              time: 'Mid-Sem Exam: ${TimeSlotInfo.getTimeSlotName(newCourse.midSemExam!.timeSlot, campus: CampusService.campusId)}',
            ));
          }
        }
      }
    }

    if (newCourse.endSemExam != null) {
      for (final currentSelected in currentTimetableSections) {
        final currentCourse = _findCourse(availableCourses, currentSelected.courseCode, courseIndex);
        if (currentCourse == null) continue;

        if (currentCourse.endSemExam != null) {
          if (examDatesConflict(newCourse.endSemExam!, currentCourse.endSemExam!)) {
            conflicts.add(ConflictInfo(
              conflictingCourse: currentSelected.courseCode,
              conflictingSectionId: 'Comprehensive Exam',
              day: DayOfWeek.M,
              time: 'Comprehensive Exam: ${TimeSlotInfo.getTimeSlotName(newCourse.endSemExam!.timeSlot, campus: CampusService.campusId)}',
            ));
          }
        }
      }
    }

    return conflicts;
  }

  /// Check if two exam schedules conflict (same date + overlapping time slots).
  static bool examDatesConflict(ExamSchedule exam1, ExamSchedule exam2) {
    if (exam1.date.year == exam2.date.year &&
        exam1.date.month == exam2.date.month &&
        exam1.date.day == exam2.date.day) {
      return examTimeSlotsOverlap(exam1.timeSlot, exam2.timeSlot);
    }
    return false;
  }

  static bool examTimeSlotsOverlap(TimeSlot slot1, TimeSlot slot2) {
    if (slot1 == slot2) return true;

    final midSemSlots = [TimeSlot.MS1, TimeSlot.MS2, TimeSlot.MS3, TimeSlot.MS4];
    if (midSemSlots.contains(slot1) && midSemSlots.contains(slot2)) {
      return false;
    }

    final compSlots = [TimeSlot.FN, TimeSlot.AN];
    if (compSlots.contains(slot1) && compSlots.contains(slot2)) {
      return false;
    }

    return false;
  }

  /// Find a conflict-free section combination for a course, or null if none exists.
  static Map<SectionType, String>? findSafeCombination(
    Course course,
    List<SelectedSection> currentTimetableSections,
    List<Course> availableCourses, [
    Map<String, Course>? courseIndex,
  ]) {
    final Map<SectionType, List<Section>> sectionsByType = {};
    for (final section in course.sections) {
      sectionsByType.putIfAbsent(section.type, () => []).add(section);
    }

    final requiredTypes = sectionsByType.keys.toSet();

    final combinations = generateCombinations(sectionsByType, requiredTypes.toList());

    for (final combination in combinations) {
      if (isCombinationSafe(course, combination, currentTimetableSections, availableCourses, courseIndex)) {
        return combination;
      }
    }

    return null;
  }

  /// Codes of the [courses] that have a clash-free choice of sections beside
  /// [sections]. Hands back a frame every few milliseconds, since a course with
  /// many sections has many combinations. Null once [cancelled] says so.
  static Future<Set<String>?> coursesThatFit(
    List<Course> courses,
    List<SelectedSection> sections,
    List<Course> availableCourses, {
    required bool Function() cancelled,
  }) async {
    final index = {for (final c in availableCourses) c.courseCode: c};
    final found = <String>{};
    final clock = Stopwatch()..start();
    for (final course in courses) {
      if (clock.elapsedMilliseconds > 8) {
        await Future<void>.delayed(Duration.zero);
        if (cancelled()) return null;
        clock.reset();
      }
      if (findSafeCombination(course, sections, availableCourses, index) !=
          null) {
        found.add(course.courseCode);
      }
    }
    return cancelled() ? null : found;
  }

  /// Generate all cartesian-product combinations of section type -> section ID.
  static List<Map<SectionType, String>> generateCombinations(
    Map<SectionType, List<Section>> sectionsByType,
    List<SectionType> types,
  ) {
    if (types.isEmpty) return [{}];

    final currentType = types.first;
    final remainingTypes = types.sublist(1);
    final sectionsForType = sectionsByType[currentType] ?? [];

    final subCombinations = generateCombinations(sectionsByType, remainingTypes);
    final allCombinations = <Map<SectionType, String>>[];

    for (final section in sectionsForType) {
      for (final subCombination in subCombinations) {
        final newCombination = Map<SectionType, String>.from(subCombination);
        newCombination[currentType] = section.sectionId;
        allCombinations.add(newCombination);
      }
    }

    return allCombinations;
  }

  /// Check whether a particular section combination can be added without conflicts.
  static bool isCombinationSafe(
    Course course,
    Map<SectionType, String> combination,
    List<SelectedSection> currentTimetableSections,
    List<Course> availableCourses, [
    Map<String, Course>? courseIndex,
  ]) {
    for (final entry in combination.entries) {
      final section = _findSection(course, entry.value);
      if (section == null) return false; // Invalid combination references a missing section

      final classConflicts = checkScheduleConflicts(section, currentTimetableSections);
      if (classConflicts.isNotEmpty) return false;
    }

    final examConflicts = checkExamConflicts(course, currentTimetableSections, availableCourses, courseIndex);
    if (examConflicts.isNotEmpty) return false;

    final sectionsInCombination = combination.entries
        .map((entry) => _findSection(course, entry.value))
        .whereType<Section>()
        .toList();

    for (int i = 0; i < sectionsInCombination.length; i++) {
      for (int j = i + 1; j < sectionsInCombination.length; j++) {
        if (sectionsConflict(sectionsInCombination[i], sectionsInCombination[j])) {
          return false;
        }
      }
    }

    return true;
  }

  static bool sectionsConflict(Section section1, Section section2) {
    for (final schedule1 in section1.schedule) {
      for (final schedule2 in section2.schedule) {
        for (final day1 in schedule1.days) {
          if (schedule2.days.contains(day1)) {
            for (final hour1 in schedule1.hours) {
              if (schedule2.hours.contains(hour1)) {
                return true;
              }
            }
          }
        }
      }
    }
    return false;
  }

  /// Human-readable name for a SectionType.
  static String getSectionTypeName(SectionType type) {
    switch (type) {
      case SectionType.L:
        return 'Lecture';
      case SectionType.P:
        return 'Practical';
      case SectionType.T:
        return 'Tutorial';
    }
  }
}

// ── Add-validation result ───────────────────────────────────────────

/// Why [ClashDetector.evaluateAdd] refused an add.
enum AddBlockReason {
  /// Already holds the most courses with no class hours a timetable may have.
  tooManyUnscheduled,

  /// The course already has a section of this type selected.
  duplicateSectionType,

  /// The section meets in a grid cell that is already occupied.
  classClash,

  /// The course shares an exam date + slot with a selected course.
  examClash,
}

/// Outcome of an add attempt, carrying the reason so the UI can explain the
/// refusal rather than showing a generic "clashes with your timetable".
class AddSectionCheck {
  /// Null when the add is permitted.
  final AddBlockReason? blockedBy;

  /// User-facing explanation, naming the courses and the colliding slot.
  /// Empty when [isAllowed].
  final String message;

  /// Course codes already in the timetable that caused the refusal.
  final List<String> conflictingCourses;

  const AddSectionCheck.allowed()
      : blockedBy = null,
        message = '',
        conflictingCourses = const [];

  const AddSectionCheck.blocked(
    this.blockedBy,
    this.message, {
    this.conflictingCourses = const [],
  });

  bool get isAllowed => blockedBy == null;

  /// Only exam clashes can be overridden: two sections can't share a class
  /// hour.
  bool get isOverridable => blockedBy == AddBlockReason.examClash;
}

// ── Data classes used by add/swap conflict detection ────────────────

/// Details of a single day+hour or exam conflict between two sections.
class ConflictInfo {
  final String conflictingCourse;
  final String conflictingSectionId;
  final DayOfWeek day;
  final String time;

  ConflictInfo({
    required this.conflictingCourse,
    required this.conflictingSectionId,
    required this.day,
    required this.time,
  });
}
