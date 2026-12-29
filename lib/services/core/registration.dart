import '../../models/course.dart';
import '../../models/timetable.dart';
import 'plan_journal.dart';
import 'schedule_clashes.dart';
import 'timetable_repair_service.dart';

class Registration {
  Registration(this.week) : original = week.selectedSections.map(id).toSet();
  final Set<String> original;
  bool _hasBaseline = false;
  final fallbacks = <String, List<String>>{};
  String get setupKey => 'registrationSetup.${week.term}.${week.id}';

  void applySetup(List<String> rows) {
    fallbacks.clear();
    _hasBaseline = false;
    for (final row in rows) {
      final parts = row.split('|');
      if (parts.length < 2) continue;
      if (parts.first == 'baseline') {
        _hasBaseline = true;
        original
          ..clear()
          ..addAll(parts.skip(1));
      } else {
        fallbacks[parts.first] = parts.skip(1).toSet().toList();
      }
    }
  }

  List<String> get setupRows => [
    if (_hasBaseline && original.isNotEmpty)
      ['baseline', ...original].join('|'),
    for (final e in fallbacks.entries)
      if (e.value.isNotEmpty) [e.key, ...e.value].join('|'),
  ];

  Future<bool> saveChain(SelectedSection item, List<String> order) async {
    final before = setupRows;
    fallbacks[TimetableRepairPreferences.component(item)] = order;
    return store.patch(setupKey, before, setupRows);
  }

  Future<bool> saveBaseline({bool reset = false}) async {
    if (!reset && _hasBaseline) return true;
    final before = setupRows;
    if (reset) {
      original
        ..clear()
        ..addAll(active);
    }
    _hasBaseline = true;
    final ok = await store.patch(setupKey, before, setupRows);
    if (!ok) _hasBaseline = false;
    return ok;
  }

  List<Section> backups(SelectedSection item) {
    final course =
        week.availableCourses
            .where((c) => c.courseCode == item.courseCode)
            .firstOrNull;
    return course?.sections
            .where(
              (s) =>
                  s.type == item.section.type &&
                  !s.isUnscheduled &&
                  s.sectionId != item.sectionId,
            )
            .toList() ??
        [];
  }

  List<String> chain(SelectedSection item) {
    final valid = backups(item).map((s) => s.sectionId).toSet();
    return (fallbacks[TimetableRepairPreferences.component(item)] ??
            const <String>[])
        .where(valid.contains)
        .toList();
  }

  List<SelectedSection> priorityOrder(Map<String, int> counts) {
    final items = week.selectedSections;
    final positions = {for (final (i, s) in items.indexed) id(s): i};
    int score(String k) =>
        registered.contains(k)
            ? 100000
            : closed.contains(k)
            ? -1
            : counts[k] ?? 99999;
    return [...items]..sort((a, b) {
      final d = score(id(a)).compareTo(score(id(b)));
      return d != 0 ? d : positions[id(a)]!.compareTo(positions[id(b)]!);
    });
  }

  Registration practice() {
    final copy = Registration(
      week.copyWith(
        selectedSections: [...week.selectedSections],
        clashWarnings: [],
      ),
    );
    copy.fallbacks.addAll(fallbacks);
    copy.registered.addAll(locked);
    copy.closed.addAll(closed);
    return copy;
  }

  /// Match by component, never pair unrelated courses or guess a missing type.
  List<String> get swaps {
    final result = <String>[];
    for (final item in week.selectedSections) {
      if (!locked.contains(id(item)) || original.contains(id(item))) continue;
      final sections =
          week.availableCourses
              .where((c) => c.courseCode == item.courseCode)
              .firstOrNull
              ?.sections;
      if (sections == null) continue;
      final previous = sections.where(
        (s) =>
            s.type == item.section.type &&
            original.contains('${item.courseCode} ${s.sectionId}'),
      );
      if (previous.length == 1) {
        result.add(
          '${item.courseCode} · ${previous.single.sectionId} → ${item.sectionId}',
        );
      }
    }
    return result;
  }

  Map<String, Set<String>> get comparison => {
    'As planned': original.intersection(locked),
    'Selected instead': locked.difference(original),
    'Removed from plan': original.difference(active),
    'Still pending': active.difference(locked).difference(blocked),
    'Marked full': blocked,
    'Selected outside current plan': registered.difference(active),
  };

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
  Future<void> loadMarks() => store.list(key).then(apply);

  Future<void> load() async {
    await Future.wait([loadMarks(), store.list(setupKey).then(applySetup)]);
  }

  void apply(List<String> rows) {
    registered.clear();
    closed.clear();
    for (final value in rows) {
      if (value.startsWith('+')) registered.add(value.substring(1));
      if (value.startsWith('-')) closed.add(value.substring(1));
    }
    simulate.removeAll({...registered, ...closed});
  }

  String status(String id) =>
      registered.contains(id)
          ? 'registered'
          : closed.contains(id)
          ? 'full'
          : 'open';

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
    List<SelectedSection>? ordered,
    Map<String, String> recovery = const {},
  }) {
    final courses = {for (final c in week.availableCourses) c.courseCode: c};
    return {
      'name': week.name,
      'busy': busy,
      'undo': undo != null && active.contains(undo) ? undo : null,
      'sync': sync,
      'theme': theme,
      'rows': [
        for (final s in ordered ?? week.selectedSections)
          {
            if (recovery[id(s)] case final hint?) 'recovery': hint,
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
    for (final clash in ScheduleClashes.detectClashes(
      week.selectedSections,
      week.availableCourses,
      campus: week.campus.code,
    )) {
      if (clash.examDate != null && clash.severity == ClashSeverity.error) {
        return '${clash.message} · ${clash.conflictingCourses.join(", ")}. Changing sections won’t move exams.';
      }
    }
    final excluded = prefs.closed;
    final fixed = week.selectedSections.where(
      (s) => registered.contains(id(s)),
    );
    for (final item in week.selectedSections.where(
      (s) => excluded.contains(id(s)),
    )) {
      final course =
          week.availableCourses
              .where((c) => c.courseCode == item.courseCode)
              .firstOrNull;
      if (course == null) {
        return '${item.courseCode} is missing from this catalogue.';
      }
      final alternatives = course.sections.where(
        (s) =>
            s.type == item.section.type &&
            !s.isUnscheduled &&
            item.sectionId != s.sectionId,
      );
      if (alternatives.isEmpty) {
        return 'No scheduled alternative for ${id(item)} in this catalogue.';
      }
      final choices = alternatives.where(
        (s) => !excluded.contains('${item.courseCode} ${s.sectionId}'),
      );
      if (choices.isEmpty) {
        return 'Every alternative for ${id(item)} is marked full or under test.';
      }
      final blockers = <String>{};
      for (final option in choices) {
        final candidate = SelectedSection(
          courseCode: item.courseCode,
          sectionId: option.sectionId,
          section: option,
        );
        final conflicts = fixed.where(
          (s) => ScheduleClashes.detectClashes([s, candidate], []).isNotEmpty,
        );
        if (conflicts.isEmpty) {
          blockers.clear();
          break;
        }
        blockers.addAll(conflicts.map(id));
      }
      if (blockers.isNotEmpty) {
        return 'Every available replacement for ${id(item)} clashes with a locked section '
            '(${blockers.join(", ")}). Check ERP before unlocking.';
      }
    }
    return null;
  }

  Future<bool> save() => store.put(key, [
    for (final k in registered) '+$k',
    for (final k in closed) '-$k',
  ]);
  void mark(String k, String state) {
    registered.remove(k);
    closed.remove(k);
    simulate.remove(k);
    if (state == 'registered') registered.add(k);
    if (state == 'full') closed.add(k);
  }

  TimetableRepairPreferences get prefs => _preferences();

  TimetableRepairPreferences _preferences({String? replacing}) =>
      TimetableRepairPreferences(
        registered: locked,
        closed: {...closed, ...simulate, if (replacing != null) replacing},
        fallbacks: fallbacks,
      );

  /// Preview and confirmation must use the same constraints without
  /// turning a proposed swap into a simulated closure.
  TimetableRepairPlan? targetedRepair(String key, String to) =>
      TimetableRepairService.planClosures(
        week,
        _preferences(replacing: key),
        targets: {key: to},
        maxPlans: 1,
      ).firstOrNull;

  List<TimetableRepairPlan> options({void Function()? limited}) =>
      TimetableRepairService.planClosures(week, prefs, onLimit: limited);

  /// A section selected on ERP but since taken off this week can't be kept by
  /// any change, so only [locked] ones count.
  bool allows(List<SelectedSection> proposed) =>
      proposed.map(id).toSet().containsAll(locked) &&
      !proposed.map(id).any(closed.contains);
}
