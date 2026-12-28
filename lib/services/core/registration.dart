import '../../models/course.dart';
import '../../models/timetable.dart';
import 'plan_journal.dart';
import 'schedule_clashes.dart';
import 'timetable_repair_service.dart';

class Registration {
  Registration(this.week);
  final Timetable week;
  final registered = <String>{};
  final closed = <String>{};
  final simulate = <String>{};
  late final store = PlanJournal.forWeek(week).store;
  String get key => 'registration.${week.term}.${week.id}';
  static String id(SelectedSection s) => '${s.courseCode} ${s.sectionId}';
  Set<String> get active => week.selectedSections.map(id).toSet();
  Set<String> get locked => registered.intersection(active);
  Set<String> get blocked => closed.intersection(active);
  Future<void> load() async => apply(await store.list(key));
  void apply(List<String> rows) {
    registered.clear();
    closed.clear();
    for (final value in rows) {
      if (value.startsWith('+')) registered.add(value.substring(1));
      if (value.startsWith('-')) closed.add(value.substring(1));
    }
    simulate.removeAll({...registered,...closed});
  }
  String status(String id) => registered.contains(id) ? 'registered' :
      closed.contains(id) ? 'full' : 'open';

  int? comCode(SelectedSection s, Course? course) {
    final value = s.comCode ?? course?.variantOn(week.creditBasis)?.comCode;
    return value != null && value > 0 ? value : null;
  }

  /// Wire format shared with web/registration-companion.js. Only send the
  /// visible checklist, never user or sync credentials.
  Map<String, Object?> companionData({
    required bool busy,
    required String? undo,
    required String sync,
    required Map<String, String> theme,
  }) {
    final courses = {for (final c in week.availableCourses) c.courseCode: c};
    return {
      'name': week.name,
      'busy': busy,
      'undo': undo != null && active.contains(undo) ? undo : null,
      'sync': sync,
      'theme': theme,
      'rows': [
        for (final s in week.selectedSections)
          {
            'id': id(s),
            'state': status(id(s)),
            'code': comCode(s, courses[s.courseCode]),
            'course': s.courseCode,
            'title': courses[s.courseCode]?.courseTitle ?? s.courseCode,
            'schedule': TimeSlotInfo.compactSchedule(s.section.schedule),
            'instructor': s.section.instructor,
          },
      ],
    };
  }

  String? explainFailure() {
    for (final clash in ScheduleClashes.detectClashes(week.selectedSections,
        week.availableCourses, campus: week.campus.code)) {
      if (clash.examDate != null && clash.severity == ClashSeverity.error) {
        return '${clash.message} · ${clash.conflictingCourses.join(", ")}. Changing sections won’t move exams.';
      }
    }
    final excluded = prefs.closed;
    final fixed = week.selectedSections.where((s) => registered.contains(id(s)));
    for (final item in week.selectedSections.where((s) => excluded.contains(id(s)))) {
      final course = week.availableCourses.where((c) => c.courseCode == item.courseCode).firstOrNull;
      if (course == null) return '${item.courseCode} is missing from this catalogue.';
      final alternatives = course.sections.where((s) => s.type == item.section.type &&
          !s.isUnscheduled && item.sectionId != s.sectionId);
      if (alternatives.isEmpty) return 'No scheduled alternative for ${id(item)} in this catalogue.';
      final choices = alternatives.where((s) => !excluded.contains('${item.courseCode} ${s.sectionId}'));
      if (choices.isEmpty) return 'Every alternative for ${id(item)} is marked full or under test.';
      final blockers = <String>{};
      for (final option in choices) {
        final candidate = SelectedSection(courseCode: item.courseCode,
            sectionId: option.sectionId, section: option);
        final conflicts = fixed.where((s) =>
            ScheduleClashes.detectClashes([s, candidate], []).isNotEmpty);
        if (conflicts.isEmpty) { blockers.clear(); break; }
        blockers.addAll(conflicts.map(id));
      }
      if (blockers.isNotEmpty) {
        return 'Every available replacement for ${id(item)} clashes with a locked section '
            '(${blockers.join(", ")}). Check ERP before unlocking.';
      }
    }
    return null;
  }

  Future<bool> save() => store.put(key,[
    for(final k in registered) '+$k', for(final k in closed) '-$k',
  ]);
  void mark(String k, String state) {
    registered.remove(k);
    closed.remove(k);
    simulate.remove(k);
    if (state=='registered') registered.add(k);
    if (state=='full') closed.add(k);
  }
  TimetableRepairPreferences get prefs => TimetableRepairPreferences(
    registered:locked, closed:{...closed,...simulate});
  List<TimetableRepairPlan> options({void Function()? limited}) =>
    TimetableRepairService.planClosures(week,prefs,onLimit:limited);
  bool allows(List<SelectedSection> proposed) =>
    proposed.map(id).toSet().containsAll(registered) && !proposed.map(id).any(closed.contains);
}
