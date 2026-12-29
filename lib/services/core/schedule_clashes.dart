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
    final dayHourMap = <(DayOfWeek, int), List<SelectedSection>>{};

    for (var selectedSection in selectedSections) {
      // Use the new schedule structure that properly handles day-hour pairings
      for (var scheduleEntry in selectedSection.section.schedule) {
        for (var day in scheduleEntry.days) {
          for (var hour in scheduleEntry.hours) {
            (dayHourMap[(day, hour)] ??= []).add(selectedSection);
          }
        }
      }
    }

    // The same sections meeting on Mon, Wed and Fri are one clash.
    final groups = <String, ({List<SelectedSection> sections, Map<DayOfWeek, List<int>> hours})>{};
    for (final MapEntry(key: (day, hour), value: sections) in dayHourMap.entries) {
      if (sections.length < 2) continue;
      final names = [for (final s in sections) '${s.courseCode} ${s.sectionId}']..sort();
      final group = groups[names.join('|')] ??= (sections: sections, hours: {});
      (group.hours[day] ??= []).add(hour);
    }

    for (final (:sections, :hours) in groups.values) {
      final names = [for (final s in sections) '${s.courseCode} ${s.sectionId}'];
      warnings.add(
        ClashWarning(
          type: ClashType.regularClass,
          message:
              '${names.take(names.length - 1).join(', ')} and ${names.last} clash on ${_when(hours)}',
          conflictingCourses: sections.map((s) => s.courseCode).toList(),
          severity: ClashSeverity.error,
        ),
      );
    }

    return warnings;
  }

  /// "Mon, Wed, Fri at 9:00-9:50 AM", with days that share their hours together.
  static String _when(Map<DayOfWeek, List<int>> hours) {
    final byTime = <String, List<String>>{};
    for (final day in DayOfWeek.values) {
      final taken = [...?hours[day]]..sort();
      final runs = <List<int>>[];
      for (final h in taken) {
        if (runs.isNotEmpty && runs.last.last == h - 1) {
          runs.last.add(h);
        } else {
          runs.add([h]);
        }
      }
      for (final run in runs) {
        (byTime[TimeSlotInfo.getHourRangeName(run)] ??= []).add(getDayName(day, abbreviated: true));
      }
    }
    return [for (final MapEntry(key: time, value: days) in byTime.entries) '${days.join(', ')} at $time'].join('; ');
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
                'Midsem clash on ${formatDayMonth(date)} ${TimeSlotInfo.getTimeSlotName(timeSlot, campus: campus)}',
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
                'Compre clash on ${formatDayMonth(date)} ${TimeSlotInfo.getTimeSlotName(timeSlot, campus: campus)}',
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
