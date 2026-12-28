import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../utils/datetime_utils.dart';

/// Shared by the Flutter editor and the Dart repair engine compiled for MCP.
abstract final class ScheduleClashes {
  static List<ClashWarning> detectClashes(
    List<SelectedSection> selectedSections,
    List<Course> courses, {
    String? campus,
  }) {
    List<ClashWarning> warnings = [];

    warnings.addAll(_detectRegularClassClashes(selectedSections));
    warnings.addAll(
      _detectExamClashes(selectedSections, courses, campus: campus),
    );
    return warnings;
  }

  static List<ClashWarning> _detectRegularClassClashes(
    List<SelectedSection> selectedSections,
  ) {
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

        var sectionDetails = conflictingSections
            .map((s) => '${s.courseCode}-${s.sectionId}')
            .join(', ');
        var dayEnum = DayOfWeek.values.firstWhere(
          (d) => d.toString() == day,
          orElse: () => DayOfWeek.M,
        );
        var dayName = getDayName(dayEnum);

        warnings.add(
          ClashWarning(
            type: ClashType.regularClass,
            message:
                'Class time clash on $dayName at ${TimeSlotInfo.getHourSlotName(hour)} between: $sectionDetails',
            conflictingCourses:
                conflictingSections.map((s) => s.courseCode).toList(),
            severity: ClashSeverity.error,
          ),
        );
      }
    }

    return warnings;
  }

  static List<ClashWarning> _detectExamClashes(
    List<SelectedSection> selectedSections,
    List<Course> courses, {
    String? campus,
  }) {
    List<ClashWarning> warnings = [];

    Map<String, Set<String>> midSemClashes = {};
    Map<String, Set<String>> endSemClashes = {};

    for (var selectedSection in selectedSections) {
      final course =
          courses
              .where((c) => c.courseCode == selectedSection.courseCode)
              .firstOrNull;
      if (course == null) continue; // Skip unknown course instead of throwing

      if (course.midSemExam != null) {
        String midSemKey =
            '${course.midSemExam!.date.toIso8601String()}_${course.midSemExam!.timeSlot}';
        midSemClashes[midSemKey] ??= <String>{};
        midSemClashes[midSemKey]!.add(course.courseCode);
      }

      if (course.endSemExam != null) {
        String endSemKey =
            '${course.endSemExam!.date.toIso8601String()}_${course.endSemExam!.timeSlot}';
        endSemClashes[endSemKey] ??= <String>{};
        endSemClashes[endSemKey]!.add(course.courseCode);
      }
    }

    for (var entry in midSemClashes.entries) {
      if (entry.value.length > 1) {
        var keyParts = entry.key.split('_');
        var date = DateTime.parse(keyParts[0]);
        var timeSlot = TimeSlot.values.firstWhere(
          (e) => e.toString() == keyParts[1],
        );

        warnings.add(
          ClashWarning(
            type: ClashType.midSemExam,
            message:
                'MidSem exam clash on ${formatDayMonth(date)} ${TimeSlotInfo.getTimeSlotName(timeSlot, campus: campus)}',
            conflictingCourses: entry.value.toList(),
            severity: ClashSeverity.error,
            examDate: date,
          ),
        );
      }
    }

    for (var entry in endSemClashes.entries) {
      if (entry.value.length > 1) {
        var keyParts = entry.key.split('_');
        var date = DateTime.parse(keyParts[0]);
        var timeSlot = TimeSlot.values.firstWhere(
          (e) => e.toString() == keyParts[1],
        );

        warnings.add(
          ClashWarning(
            type: ClashType.endSemExam,
            message:
                'EndSem exam clash on ${formatDayMonth(date)} ${TimeSlotInfo.getTimeSlotName(timeSlot, campus: campus)}',
            conflictingCourses: entry.value.toList(),
            severity: ClashSeverity.error,
            examDate: date,
          ),
        );
      }
    }

    return warnings;
  }
}
