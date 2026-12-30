import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../models/timetable_stats.dart';
import 'schedule_clashes.dart';

/// Additional comparison facts. Only scheduled alternatives in this catalogue
/// count as backups. This says nothing about seats in ERP.
class WeekComparison {
  WeekComparison(this.week) : stats = TimetableStats.fromTimetable(week);
  final Timetable week;
  final TimetableStats stats;

  String get latestFinish {
    var last = 0;
    for (final s in week.selectedSections) {
      for (final entry in s.section.schedule) {
        for (final h in entry.hours) {
          if (entry.days.isNotEmpty && h > last) last = h;
        }
      }
    }
    final slot = TimeSlotInfo.getHourSlotName(last);
    return slot.isEmpty ? '—' : slot.split('-').last;
  }

  int? get closeExamPairs =>
      stats.allExams.isEmpty
          ? null
          : [
            for (final (i, a) in stats.allExams.indexed)
              for (final b in stats.allExams.skip(i + 1))
                if (b.date.difference(a.date).inDays <= 1) b,
          ].length;

  int get clashes =>
      ScheduleClashes.detectClashes(week.selectedSections, week.availableCourses).length;

  int? get withoutBackup {
    final courses = {for (final c in week.availableCourses) c.courseCode: c};
    var checked = 0, rigid = 0;
    for (final pick in week.selectedSections) {
      if (pick.section.isUnscheduled) continue;
      final course = courses[pick.courseCode];
      if (course == null ||
          !course.sections.any((s) => s.sectionId == pick.sectionId)) {
        return null;
      }
      checked++;
      final others = week.selectedSections.where((p) => p != pick).toList();
      final fits = course.sections.any((s) {
        if (s.sectionId == pick.sectionId ||
            s.type != pick.section.type ||
            s.isUnscheduled) {
          return false;
        }
        final candidate = SelectedSection(
          courseCode: pick.courseCode,
          sectionId: s.sectionId,
          section: s,
        );
        return ScheduleClashes.detectClashes([
          ...others,
          candidate,
        ], const []).isEmpty;
      });
      if (!fits) rigid++;
    }
    return checked == 0 ? null : rigid;
  }
}
