import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../models/timetable_constraints.dart';
import '../../utils/datetime_utils.dart';
import '../../utils/name_utils.dart';
import 'elective_fit.dart';
import 'plan_journal.dart';
import 'schedule_clashes.dart';
import 'timetable_repair_service.dart';
import 'week_options.dart';

/// One of the student's own backups for a section, and whether it works now.
class HotSwap {
  const HotSwap(this.code, {this.section, this.plan, this.why, this.avoiding});

  /// The course to end up in, which is the same one when [section] is set.
  final String code;
  final String? section;

  /// The week with the swap made, or null when it can't be: [why].
  final TimetableRepairPlan? plan;
  final String? why;

  /// Why it comes last, from [Registration.avoiding].
  final String? avoiding;

  String get label => section ?? code;

  /// The new sections of [code] in [plan], lecture first.
  List<SelectedSection> get taken => [
    for (final s in plan?.newSections ?? const <SelectedSection>[])
      if (s.courseCode == code && (section == null || s.sectionId == section)) s,
  ];

  List<String> get _when => [
    for (final s in taken)
      [
        if (section == null) s.sectionId,
        TimeSlotInfo.compactSchedule(s.section.schedule, longDays: true),
      ].where((t) => t.isNotEmpty).join(' '),
  ];

  List<String> get _cost => [
    if (plan!.collateralChanges.isNotEmpty)
      'also moves ${plan!.collateralChanges.map((c) => '${c.courseCode} to ${c.toSectionId}').join(', ')}',
    if (avoiding != null) avoiding!,
  ];

  /// On one line, where there is little room.
  String get detail =>
      why ?? [..._when, ..._cost].where((t) => t.isNotEmpty).join(' · ');

  /// When it meets, who teaches it and where, and what it costs: a line each.
  String get lines => why ?? [
    for (final (i, s) in taken.indexed) ...[
      _when[i],
      [s.section.instructor, roomOf(s.section.room)].where((t) => t.isNotEmpty).join(' · '),
    ],
    for (final cost in _cost) '${cost[0].toUpperCase()}${cost.substring(1)}',
  ].where((t) => t.isNotEmpty).join('\n');
}

class Registration {
  Registration(this.week) : original = week.selectedSections.map(id).toSet();
  final Set<String> original;
  bool _hasBaseline = false;
  final fallbacks = <String, List<String>>{};
  String get setupKey => 'registrationSetup.${week.term}.${week.id}';

  /// Whom and when to keep as a last resort. Instructors belong to this
  /// timetable; the hours are the account's own, set in Week preferences too.
  final avoidInstructors = <String>{};
  final avoidHours = <String>{};
  bool get avoidsAny => avoidInstructors.isNotEmpty || avoidHours.isNotEmpty;

  /// "Avoiding Rahul Nigam, Fri 4 PM", or null when [s] is fine.
  String? avoiding(Section s) {
    if (!avoidsAny) return null;
    final found = [
      for (final name in TimetableConstraints(avoidedInstructors: [...avoidInstructors]).avoidedIn(s))
        titleCaseName(name),
      for (final (day, hour) in WeekShape.slotsOf(s))
        if (avoidHours.contains('${day.name} $hour'))
          '${getDayName(day, abbreviated: true)} ${WeekShape.clock(hour)}',
    ];
    return found.isEmpty ? null : 'Avoiding ${found.join(', ')}';
  }

  bool _avoids(Section s) => avoiding(s) != null;

  Future<bool> saveAvoided({required Set<String> instructors, required Set<String> hours}) async {
    final setup = setupRows, before = {...avoidHours};
    avoidInstructors..clear()..addAll(instructors);
    avoidHours..clear()..addAll(hours);
    final saved = await Future.wait([
      store.patch(setupKey, setup, setupRows),
      if (before.length != hours.length || !before.containsAll(hours))
        store.patch('avoid', before, hours),
    ]);
    return !saved.contains(false);
  }

  void applyAvoidHours(List<String> rows) => avoidHours..clear()..addAll(rows);

  void applySetup(List<String> rows) {
    fallbacks.clear();
    avoidInstructors.clear();
    _hasBaseline = false;
    for (final row in rows) {
      final parts = row.split('|');
      if (parts.length < 2) continue;
      if (parts.first == 'baseline') {
        _hasBaseline = true;
        original
          ..clear()
          ..addAll(parts.skip(1));
      } else if (parts.first == 'avoid') {
        avoidInstructors.addAll(parts.skip(1));
      } else {
        fallbacks[parts.first] = parts.skip(1).toSet().toList();
      }
    }
  }

  List<String> get setupRows => [
    if (_hasBaseline && original.isNotEmpty)
      ['baseline', ...original].join('|'),
    if (avoidInstructors.isNotEmpty) ['avoid', ...avoidInstructors].join('|'),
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

  /// The sections ranked for [item], in order but with avoided ones last.
  List<String> chain(SelectedSection item) {
    final order = fallbacks[TimetableRepairPreferences.component(item)];
    if (order == null) return [];
    final valid = {for (final s in backups(item)) s.sectionId: s};
    return avoidedLast([for (final id in order) if (valid[id] case final s?) s])
        .map((s) => s.sectionId)
        .toList();
  }

  List<Section> avoidedLast(List<Section> sections) => [
    for (final s in sections) if (!_avoids(s)) s,
    for (final s in sections) if (_avoids(s)) s,
  ];

  /// What to take instead of a course, by its code, first choice first. The
  /// same list as in Add / Replace, kept with the student's settings.
  Map<String, List<String>> courseBackups = const {};

  /// The backups ranked for [key]: its other sections, then other courses.
  List<HotSwap> hotSwaps(String key) {
    final item = week.selectedSections.where((s) => id(s) == key).firstOrNull;
    if (item == null) return const [];
    return [
      for (final to in chain(item)) sectionSwap(item, to),
      for (final code in courseBackups[item.courseCode] ?? const <String>[])
        courseSwap(item.courseCode, code),
    ];
  }

  /// Every other section [item] could become, least upheaval first.
  List<HotSwap> sectionSwaps(SelectedSection item) =>
      [
        for (final s in backups(item)) sectionSwap(item, s.sectionId),
      ].where((s) => s.plan != null).toList()
        ..sort((a, b) {
          int moves(HotSwap s) => s.plan!.collateralChanges.length;
          final avoided = a.plan!.avoided.compareTo(b.plan!.avoided);
          if (avoided != 0) return avoided;
          final d = moves(a).compareTo(moves(b));
          return d != 0 ? d : a.plan!.disruptionScore.compareTo(b.plan!.disruptionScore);
        });

  /// [item] moved to section [to] of the same course.
  HotSwap sectionSwap(SelectedSection item, String to) {
    if (closed.contains('${item.courseCode} $to')) {
      return HotSwap(item.courseCode, section: to, why: 'Full');
    }
    final plan =
        TimetableRepairService.planClosures(
          week,
          _oneAtATime({id(item)}),
          targets: {id(item): to},
          maxPlans: 1,
        ).firstOrNull;
    return HotSwap(
      item.courseCode,
      section: to,
      plan: plan,
      why: plan == null ? 'Clashes with your week' : null,
      avoiding: _avoidingIn(plan),
    );
  }

  String? _avoidingIn(TimetableRepairPlan? plan) {
    if (plan == null || plan.avoided == 0) return null;
    final now = active;
    return plan.newSections
        .where((s) => !now.contains(id(s)))
        .map((s) => avoiding(s.section))
        .nonNulls
        .toSet()
        .join(' · ');
  }

  /// Other sections that are full stay where they are: each gets its own swap.
  TimetableRepairPreferences _oneAtATime(Set<String> full) =>
      TimetableRepairPreferences(
        registered: locked,
        closed: {...closed.difference(active), ...full},
        fallbacks: fallbacks,
        avoids: _avoids,
      );

  /// Course [from] dropped, and [to] taken in its place.
  HotSwap courseSwap(String from, String to) {
    HotSwap no(String why) => HotSwap(to, why: why);
    final course =
        week.availableCourses.where((c) => c.courseCode == to).firstOrNull;
    if (course == null || course.sections.isEmpty) {
      return no('Not offered this semester');
    }
    final rest = week.selectedSections.where((s) => s.courseCode != from).toList();
    if (rest.any((s) => s.courseCode == to)) return no('Already on your timetable');
    if (!course.offersBasis(week.creditBasis)) {
      return no('Not offered in ${week.creditBasis.label}');
    }
    final held = locked.where((k) => k.startsWith('$from '));
    if (held.isNotEmpty) return no('Unlock ${held.join(' and ')} first');

    final open = <Section>[];
    for (final type in SectionType.values) {
      final all = course.sections.where((s) => s.type == type).toList();
      if (all.isEmpty) continue;
      final free = all.where((s) => !closed.contains('$to ${s.sectionId}'));
      if (free.isEmpty) {
        return no('Every ${switch (type) {
          SectionType.L => 'lecture',
          SectionType.T => 'tutorial',
          SectionType.P => 'lab',
        }} is marked full');
      }
      final timed = free.where((s) => !s.isUnscheduled);
      open.addAll(timed.isEmpty ? free : timed);
    }
    final target = course.withSections(open);
    final codes = {for (final s in rest) s.courseCode};
    final courses = [
      for (final c in week.availableCourses)
        if (codes.contains(c.courseCode)) c,
      target,
    ];
    final plan =
        TimetableRepairService.planCourseReplacement(
          currentSections: week.selectedSections,
          availableCourses: courses,
          sourceCourseCode: from,
          replacementCourse: target,
          creditBasis: week.creditBasis,
          preferences: _oneAtATime(const {}),
          maxPlans: 5,
        ).firstOrNull;
    if (plan != null) return HotSwap(to, plan: plan, avoiding: _avoidingIn(plan));
    return no(
      ElectiveFit(core: const [], selected: rest, catalog: courses).blockedBy(target) ??
          'Clashes with your week',
    );
  }

  /// [allows], but sections already here may stay although they are full.
  bool allowsSwap(List<SelectedSection> proposed) {
    final ids = proposed.map(id).toSet();
    return ids.containsAll(locked) &&
        !ids.difference(active).any(closed.contains);
  }

  /// A course takes the position of its first (or most constrained) section.
  /// Keep components in a predictable order even as their status changes.
  Map<String, List<SelectedSection>> courseGroups({Map<String, int>? priority}) {
    final groups = <String, List<SelectedSection>>{};
    final order = priority == null ? week.selectedSections : priorityOrder(priority);
    for (final item in order) {
      groups.putIfAbsent(item.courseCode, () => []);
    }
    for (final type in const [SectionType.L, SectionType.T, SectionType.P]) {
      for (final item in week.selectedSections) {
        if (item.section.type == type) groups[item.courseCode]!.add(item);
      }
    }
    return groups;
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
    copy.avoidInstructors.addAll(avoidInstructors);
    copy.avoidHours.addAll(avoidHours);
    copy.courseBackups = courseBackups;
    copy.registered.addAll(locked);
    copy.closed.addAll(closed);
    return copy;
  }

  /// Match by component, never pair unrelated courses or guess a missing type.
  Map<String, String> get previousSections {
    final result = <String, String>{};
    final selected = locked;
    for (final item in week.selectedSections) {
      if (!selected.contains(id(item)) || original.contains(id(item))) continue;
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
        result[id(item)] = previous.single.sectionId;
      }
    }
    return result;
  }

  List<String> get swaps {
    final previous = previousSections;
    return [
      for (final item in week.selectedSections)
        if (previous[id(item)] case final from?)
          '${item.courseCode} · $from → ${item.sectionId}',
    ];
  }

  Map<String, Set<String>> get comparison => {
    'As planned': original.intersection(locked),
    'Got instead': locked.difference(original),
    'Removed from plan': original.difference(active),
    'Still pending': active.difference(locked).difference(blocked),
    'Marked full': blocked,
    'On ERP, not on this timetable': registered.difference(active),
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
    await Future.wait([
      loadMarks(),
      store.list(setupKey).then(applySetup),
      store.list('avoid').then(applyAvoidHours),
    ]);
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
    Map<String, String> availability = const {},
    Map<String, HotSwap> swaps = const {},
  }) {
    final courses = {for (final c in week.availableCourses) c.courseCode: c};
    return {
      'name': week.name,
      'busy': busy,
      'undo': undo != null && active.contains(undo) ? undo : null,
      'sync': sync,
      'theme': theme,
      'rows': [
        for (final s in ordered ?? courseGroups().values.expand((group) => group))
          {
            if (availability[id(s)] case final label?) 'availability': label,
            if (recovery[id(s)] case final hint?) 'recovery': hint,
            if (swaps[id(s)] case final swap?)
              'swap': {
                'label': swap.label,
                'detail': swap.detail,
                'id': id(swap.taken.first),
              },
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

  TimetableRepairPreferences get prefs => TimetableRepairPreferences(
    registered: locked,
    closed: {...closed, ...simulate},
    fallbacks: fallbacks,
    avoids: _avoids,
  );

  /// [key] moved to section [to], whatever is marked on those two: the student
  /// asked for exactly that. Every other locked section stays where it is.
  TimetableRepairPlan? targetedRepair(String key, String to) {
    final target = '${key.substring(0, key.lastIndexOf(' '))} $to';
    return TimetableRepairService.planClosures(
      week,
      TimetableRepairPreferences(
        registered: locked.difference({key}),
        closed: {
          ...{...closed, ...simulate}.difference({...active, target}),
          key,
        },
        fallbacks: fallbacks,
        avoids: _avoids,
      ),
      targets: {key: to},
      maxPlans: 1,
    ).firstOrNull;
  }

  List<TimetableRepairPlan> options({void Function()? limited}) =>
      TimetableRepairService.planClosures(week, prefs, onLimit: limited);

  /// A section selected on ERP but since taken off this week can't be kept by
  /// any change, so only [locked] ones count.
  bool allows(List<SelectedSection> proposed) =>
      proposed.map(id).toSet().containsAll(locked) &&
      !proposed.map(id).any(closed.contains);
}
