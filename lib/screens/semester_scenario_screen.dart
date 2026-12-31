import '../services/data/student_features.dart';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../models/cdc_slot.dart';
import '../models/academic_record.dart';
import '../models/course_type.dart';
import '../models/minor_programme.dart';
import '../models/minor_progress.dart';
import '../models/prerequisite.dart';
import '../services/core/degree_audit_loader.dart';
import '../services/core/semester_balance.dart';
import '../services/core/semester_load.dart';
import '../services/core/semester_forecast.dart';
import '../services/core/semester_plan.dart';
import '../services/core/semester_scenario.dart';
import '../services/data/courses_master_service.dart';
import '../utils/area_accent.dart';
import '../utils/course_code.dart';
import '../utils/page_info_helper.dart';
import '../widgets/requirement_status.dart';
import '../widgets/elective_progress_summary.dart';
import '../utils/course_utils.dart' show wholeOrDecimal;
import '../widgets/common/accent_panel.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_dropdown.dart';
import '../widgets/common/app_notice.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/semester_course_picker.dart';

typedef ScenarioResult = ({List<List<String>> terms, String? name});

class SemesterScenarioScreen extends StatefulWidget {
  const SemesterScenarioScreen({
    super.key,
    required this.original,
    required this.plan,
    required this.label,
    required this.courses,
    required this.actual,
    required this.audit,
    required this.requirements,
    required this.forecast,
    required this.minors,
    required this.balance,
  });
  final List<List<String>> original;
  final SemesterPlan plan;
  final String Function(int) label;
  final Map<String, CourseMasterEntry> courses;
  final AcademicRecord actual;
  final LoadedDegreeAudit? audit;
  final List<CoursePrerequisites> requirements;
  final OfferingForecast? forecast;
  final Future<List<MinorProgramme>> minors;
  final bool balance;
  @override
  State<SemesterScenarioScreen> createState() => _ScenarioState();
}

class _ScenarioState extends State<SemesterScenarioScreen>
    with WatchStudentFeatures {
  LoadedDegreeAudit? get _audit =>
      StudentFeature.audit.enabled ? widget.audit : null;
  /// Only some of these can count towards a minor.
  late final Set<String> _degreeCodes = {
    for (final slots in widget.audit?.cores.values ?? const <List<CdcSlot>>[])
      for (final slot in slots) ...slot.options.map(normalizeCourseCode),
  };
  static const _contentWidth = 820.0;
  static const _gutter = 16.0;
  late List<List<String>> terms = copyTerms(widget.original);
  final pins = <String>{};
  final grades = <String, String>{};
  int? cutoff;
  int psIndex(List<List<String>> rows) => rows.indexWhere(
    (t) => t.any((c) => normalizeCourseCode(c) == 'BITSF412'),
  );
  int through(List<List<String>> rows) {
    if (cutoff != -2) return cutoff ?? rows.length;
    final ps = psIndex(rows);
    return ps < 0 ? rows.length : ps;
  }

  MinorProgramme? minor;
  String? message;
  @override
  void initState() {
    super.initState();
    if (widget.balance) balance();
  }

  void balance() {
    if (widget.requirements.isEmpty) {
      message =
          'Load prerequisites before balancing. Manual previews are still available.';
      return;
    }
    final next = balancePlan(
      terms: terms,
      courses: widget.courses,
      record: widget.actual,
      requirements: widget.requirements,
      start: widget.plan.start,
      forecast: widget.forecast,
      pinned: pins,
    );
    message =
        listEquals(SemesterPlan.pack(terms), SemesterPlan.pack(next))
            ? 'No single move improved the load within the available constraints.'
            : 'Review the proposed moves below. Check actual offerings before registering.';
    terms = next;
  }

  VoidCallback? _undoReset;

  void _reset() {
    final oldTerms = terms;
    final oldGrades = {...grades};
    final oldPins = {...pins};
    final oldCutoff = cutoff;
    final oldMessage = message;
    edit(() {
      _undoReset =
          () => edit(() {
            terms = oldTerms;
            grades
              ..clear()
              ..addAll(oldGrades);
            pins
              ..clear()
              ..addAll(oldPins);
            cutoff = oldCutoff;
            message = oldMessage;
          });
      terms = copyTerms(widget.original);
      grades.clear();
      pins.clear();
      cutoff = null;
    });
  }

  void edit(VoidCallback fn) => setState(() {
    _undoReset = null;
    message = null;
    fn();
  });
  Set<String> get used =>
      terms.expand((t) => t).map(normalizeCourseCode).toSet();
  List<String> get changes {
    Map<String, int> positions(List<List<String>> rows) => {
      for (final (i, row) in rows.indexed)
        for (final c in row) c: i,
    };
    final from = positions(widget.original), to = positions(terms);
    return [
      for (final c in {...from.keys, ...to.keys})
        if (from[c] != to[c])
          '$c · ${from[c] == null ? "Added" : widget.label(from[c]!)} → ${to[c] == null ? "Removed" : widget.label(to[c]!)}',
    ];
  }

  Future<void> add(int i) async {
    final code = await pickSemesterCourse(
      context,
      widget.label(i),
      used,
      widget.courses,
    );
    if (mounted && code != null && !used.contains(normalizeCourseCode(code))) {
      edit(() => terms[i].add(code));
    }
  }

  Future<void> repeat() async {
    final taken =
        widget.actual.attempts.values
            .where(
              (a) =>
                  a.entry.countsTowardCgpa &&
                  !used.contains(normalizeCourseCode(a.entry.courseCode)),
            )
            .toList();
    final code = await AppDialog.adaptive<String>(
      context: context,
      title: 'Repeat a course',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (taken.isEmpty)
            const Text('No other graded courses are available.'),
          for (final a in taken)
            ListTile(
              title: Text(a.entry.courseCode),
              subtitle: Text(a.entry.courseTitle),
              trailing: Text(a.entry.grade!),
              onTap: () => Navigator.pop(context, a.entry.courseCode),
            ),
        ],
      ),
    );
    if (code == null || !mounted) return;
    await _place(code, repeatCourse: true);
  }

  Future<void> grade(String code) async {
    final key = normalizeCourseCode(code);
    final choice = await AppDialog.adaptive<String>(
      context: context,
      title: 'Expected grade · $code',
      subtitle:
          'Only this preview uses the grade. A repeat replaces the previous letter grade.',
      content: Wrap(
        spacing: 6,
        runSpacing: 8,
        children: [
          for (final g in [...GradeConstants.normal, 'Clear'])
            OutlinedButton(
              onPressed: () => Navigator.pop(context, g),
              child: Text(g),
            ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    edit(() {
      if (choice == 'Clear') {
        grades.remove(key);
      } else {
        grades[key] = choice;
      }
    });
  }

  Future<void> finish(bool copy) async {
    String? name;
    if (copy) {
      name =
          (await AppDialog.input(
            context: context,
            title: 'Save as a new plan',
            initialValue: '${widget.plan.name} alternative',
            confirmLabel: 'Save',
          ))?.trim();
      if (name == null || name.isEmpty || !mounted) return;
    }
    Navigator.pop(context, (terms: terms, name: name));
  }

  SemesterScenario project(List<List<String>> rows, {bool trial = false}) =>
      SemesterScenario(
        terms: rows.take(through(rows)).toList(),
        courses: widget.courses,
        actual: widget.actual,
        audit: _audit,
        grades: trial ? grades : const {},
      );
  String score(double? v) => v?.toStringAsFixed(2) ?? '—';
  @override
  Widget build(BuildContext context) {
    final before = project(widget.original),
        after = project(terms, trial: true);
    final warnings = forecastRequirements(
      terms: terms,
      record: widget.actual,
      prerequisites: widget.requirements,
      grades: grades,
    );
    final originalIssues = forecastRequirements(
      terms: widget.original,
      record: widget.actual,
      prerequisites: widget.requirements,
    );
    int checks(Map<String, List<String>> w) =>
        w.values
            .expand((l) => l)
            .where((line) => line != 'Already passed')
            .length;
    final moves = changes;
    final dirty = moves.isNotEmpty || terms.length != widget.original.length;
    Widget comparison(
      String label,
      Object from,
      Object to, {
      String suffix = '',
    }) => RequirementRow(
      label,
      RequirementBadge(
        from == to ? '$to$suffix' : '$from → $to$suffix',
        state: from == to ? RequirementState.neutral : RequirementState.planned,
      ),
    );
    final ps = psIndex(terms);
    return Scaffold(
      appBar: AppBar(
        title: const Text('What if?'),
        actions: [
          TextButton(
            onPressed: _undoReset ?? _reset,
            child: Text(_undoReset != null ? 'Undo reset' : 'Reset'),
          ),
          PageInfoHelper.infoButton(context, PageInfoHelper.semesterScenario),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: _gutter,
            vertical: 12,
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: _contentWidth - 2 * _gutter,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Only course placements are saved. Grades stay in this preview.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  LayoutBuilder(
                    builder: (context, box) {
                      final narrow =
                          box.maxWidth <
                          240 * MediaQuery.textScalerOf(context).scale(14) / 14;
                      final copy = AppButton(
                        label: 'Save as new',
                        compact: true,
                        variant: AppButtonVariant.secondary,
                        onTap: dirty ? () => finish(true) : null,
                      );
                      final apply = AppButton(
                        label: 'Apply to plan',
                        compact: true,
                        onTap: dirty ? () => finish(false) : null,
                      );
                      return narrow
                          ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 6,
                            children: [apply, copy],
                          )
                          : Row(
                            spacing: 8,
                            children: [
                              Expanded(child: copy),
                              Expanded(child: apply),
                            ],
                          );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _contentWidth),
          child: ListView(
            padding: const EdgeInsets.all(_gutter),
            children: [
              AccentPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${widget.plan.name} → Preview',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 10),
                    AppDropdown<int>(
                      value: cutoff ?? -1,
                      isExpanded: true,
                      onChanged: (n) => edit(() => cutoff = n == -1 ? null : n),
                      items: [
                        const DropdownMenuItem(
                          value: -1,
                          child: Text('End of plan'),
                        ),
                        if (ps >= 0 || cutoff == -2)
                          DropdownMenuItem(
                            value: -2,
                            child: Text(
                              ps < 0
                                  ? 'PS-II absent · end of plan'
                                  : 'Before PS-II',
                            ),
                          ),
                        for (int i = 0; i < terms.length; i++)
                          DropdownMenuItem(
                            value: i + 1,
                            child: Text('Through ${widget.label(i)}'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (widget.requirements.isNotEmpty)
                      comparison(
                        'Requirement warnings',
                        checks(originalIssues),
                        checks(warnings),
                      )
                    else
                      const AppNotice.inline('Prerequisites unavailable'),
                    if (after.degree case final d?) ...[
                      if (before.degree!.cleared != d.cleared)
                        comparison(
                          'Core courses',
                          before.degree!.cleared,
                          d.cleared,
                          suffix: ' of ${d.total}',
                        ),
                      for (final (name, old, value) in [
                        (
                          'Discipline',
                          before.degree!.delUnitsCleared,
                          d.delUnitsCleared,
                        ),
                        (
                          'Humanities',
                          before.degree!.huelUnitsCleared,
                          d.huelUnitsCleared,
                        ),
                        (
                          'Open',
                          before.degree!.opelUnitsCleared,
                          d.opelUnitsCleared,
                        ),
                      ])
                        if (old != value)
                          comparison(
                            name,
                            wholeOrDecimal(old),
                            wholeOrDecimal(value),
                            suffix: ' units',
                          ),
                    ],
                    if (after.loads.any((l) => l.unknown > 0 || l.hours > 0))
                      const Text(
                        'Unknown credits and contact hours are excluded from unit totals.',
                      ),
                    if (grades.isNotEmpty)
                      comparison('CGPA', score(before.cgpa), score(after.cgpa)),
                    const SizedBox(height: 6),
                    Text(
                      'Assumes passes unless graded. CGPA uses only letter grades with compatible credits. Verify eligibility with your department.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ExpansionTile(
                title: const Text('All requirements'),
                tilePadding: const EdgeInsets.symmetric(horizontal: 10),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (after.degree case final d?) ...[
                    if (d.total > 0)
                      comparison(
                        'Core courses',
                        before.degree!.cleared,
                        d.cleared,
                        suffix: ' of ${d.total}',
                      )
                    else
                      const AppNotice.inline('Core targets unavailable'),
                    const SizedBox(height: 12),
                    if (_audit?.electiveReq == null)
                      const AppNotice.inline('Elective targets unavailable'),
                    ElectiveProgressGroup(
                      audit: d,
                      actual: _audit!.audit,
                      compare: before.degree,
                      requirements: _audit?.electiveReq,
                    ),
                    if (d.total > d.cleared)
                      ExpansionTile(
                        tilePadding: const EdgeInsets.symmetric(horizontal: 10),
                        backgroundColor: Colors.transparent,
                        collapsedBackgroundColor: Colors.transparent,
                        shape: const Border(),
                        collapsedShape: const Border(),
                        title: Text('Remaining cores (${d.total - d.cleared})'),
                        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final r in [
                            ...d.failedRequirements,
                            ...d.pendingRequirements,
                          ])
                            RequirementRow(
                              r.slot.options.join(' or '),
                              RequirementBadge(
                                r.slot.options.any(after.record.hasFailed)
                                    ? 'Retake'
                                    : r.slot.isChoice
                                    ? 'Choose one'
                                    : 'To do',
                                state: RequirementState.remaining,
                              ),
                            ),
                        ],
                      ),
                  ] else
                    const Text(
                      'Degree projection unavailable. Check your branch in Profile.',
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppButton(
                    label: 'Balance workload',
                    icon: Icons.balance,
                    compact: true,
                    onTap:
                        grades.containsValue('E') ? null : () => edit(balance),
                  ),
                  TextButton.icon(
                    onPressed: repeat,
                    icon: const Icon(Icons.replay),
                    label: const Text('Try a repeat'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (grades.containsValue('E'))
                const AppNotice(
                  'Clear failing grade assumptions to balance automatically.',
                ),
              if (message != null) AppNotice(message!),
              if (moves.isNotEmpty)
                ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 10),
                  title: const Text('Proposed changes'),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final move in moves) Text(move)],
                ),
              for (final (i, row) in terms.indexed) ...[
                const SizedBox(height: 12),
                _term(i, row, warnings),
              ],
              TextButton.icon(
                onPressed: () => edit(() => terms.add([])),
                icon: const Icon(Icons.add),
                label: const Text('Add semester'),
              ),
              const SizedBox(height: 12),
              Text(
                'Pin courses to keep them in place. Balancing skips mixed or unknown loads and placement or thesis terms.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              _minorPanel(before, after),
            ],
          ),
        ),
      ),
    );
  }

  Widget _minorPanel(
    SemesterScenario before,
    SemesterScenario after,
  ) => TabulrSurface(
    padding: const EdgeInsets.all(16),
    child: FutureBuilder<List<MinorProgramme>>(
      future: widget.minors,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const LinearProgressIndicator();
        }
        final all = snap.data ?? [];
        if (all.isEmpty) return const Text('Minor catalogue unavailable.');
        final m = minor;
        final p = m == null ? null : MinorProgress.of(m, after.record, degreeCodes: _degreeCodes);
        final matches = m == null ? <String, String>{} : after.overlap(m);
        final previous =
            m == null
                ? null
                : MinorProgress.of(m, before.record, degreeCodes: _degreeCodes).countedCourses;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDropdown<MinorProgramme>(
              value: m,
              hint: const Text('Check a minor'),
              isExpanded: true,
              items: [
                for (final item in all)
                  DropdownMenuItem(
                    value: item,
                    child: Text(item.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(() => minor = value),
            ),
            if (m != null && p != null) ...[
              RequirementRow(
                'Courses',
                Text(
                  '${previous == p.countedCourses ? "" : "$previous → "}${p.countedCourses} of ${m.minCourses ?? m.courseCount}',
                ),
              ),
              if (m.minUnits != null)
                RequirementRow(
                  'Listed units',
                  Text(
                    '${p.unitsAreComplete ? "" : "At least "}${p.clearedUnits} / ${m.minUnits}',
                  ),
                ),
              if (m.needsReview)
                const AppNotice.inline('Requirements pending verification'),
              for (final (i, group) in m.groups.indexed)
                if ((i < p.groups.length
                        ? p.groups[i].remaining
                        : group.required ?? 0)
                    case final remaining when remaining > 0)
                  RequirementRow(
                    group.name,
                    RequirementBadge(
                      '$remaining more needed',
                      state: RequirementState.remaining,
                    ),
                  ),
              if (matches.isNotEmpty) ...[
                Text(
                  'Elective overlap',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    for (final match in matches.entries)
                      RequirementBadge(
                        '${match.key} · ${match.value}',
                        state: RequirementState.neutral,
                      ),
                  ],
                ),
              ],
              ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 10),
                title: const Text('Explore minor courses'),
                children: [
                  for (final group in m.groups) ...[
                    Text(
                      group.name,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    for (final c in group.courses)
                      for (final code in c.codes)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(code),
                          subtitle: Text(
                            [
                              if (c.title.isNotEmpty) c.title,
                              if (_pool(code) != null)
                                'Potential ${_pool(code)}',
                            ].join(' · '),
                          ),
                          trailing:
                              c.codes.any(after.record.hasPassed)
                                  ? const Icon(Icons.check_circle_outline)
                                  : used.contains(normalizeCourseCode(code))
                                  ? const Text('Planned')
                                  : IconButton(
                                    tooltip: 'Try $code',
                                    icon: const Icon(Icons.add),
                                    onPressed: () => _place(code),
                                  ),
                        ),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    ),
  );
  String? _pool(String code) {
    final audit = _audit;
    if (audit == null) return null;
    final key = normalizeCourseCode(code);
    if (audit.dels.map(normalizeCourseCode).contains(key)) return 'DEL';
    if (audit.huels.map(normalizeCourseCode).contains(key)) return 'HUEL';
    return null;
  }

  Future<void> _place(String code, {bool repeatCourse = false}) async {
    final i = await AppDialog.adaptive<int>(
      context: context,
      title: repeatCourse ? 'Repeat $code' : 'Try $code',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var j = 0; j < terms.length; j++)
            ListTile(
              title: Text(widget.label(j)),
              onTap: () => Navigator.pop(context, j),
            ),
        ],
      ),
    );
    if (mounted && i != null && !used.contains(normalizeCourseCode(code))) {
      edit(() => terms[i].add(code));
      if (repeatCourse) await grade(code);
    }
  }

  SemesterLoad load(List<String> row) =>
      SemesterLoad.of(row.map((c) => widget.courses[normalizeCourseCode(c)]));
  Widget _term(int i, List<String> row, Map<String, List<String>> warnings) {
    final old = load(i < widget.original.length ? widget.original[i] : []);
    final next = load(row);
    final scheme = Theme.of(context).colorScheme;
    final color =
        next.over || next.mixed ? scheme.error : AreaAccent.of(context);
    return TabulrSurface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.label(i),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Add to ${widget.label(i)}',
                onPressed: () => add(i),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          Text(
            '${old.label} → ${next.label}${next.over ? " · Over cap" : ""}${next.mixed ? " · Mixed credits" : ""}',
            style: TextStyle(color: color),
          ),
          if (!next.mixed)
            LinearProgressIndicator(
              value: (next.hours > 0
                      ? next.hours / AppLimits.semesterCreditHourCap
                      : next.units / AppLimits.semesterCreditCap)
                  .clamp(0, 1),
              color: color,
            ),
          for (final code in row) _course(i, code, warnings[code] ?? []),
        ],
      ),
    );
  }

  Widget _course(int i, String code, List<String> issues) {
    final key = normalizeCourseCode(code);
    final pinned = pins.contains(key);
    final previous = widget.actual.attemptFor(code)?.entry;
    final info = widget.courses[key];
    final estimate = widget.forecast?.estimate(
      code,
      (widget.plan.start + i) % 2 + 1,
    );
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('$code${grades[key] == null ? "" : " · ${grades[key]}"}'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(info?.title ?? previous?.courseTitle ?? 'Outside the catalogue'),
          if (estimate != null) Text(estimate),
          if (previous != null)
            Text('Previous result · ${previous.grade ?? "—"}'),
          for (final issue in issues)
            Text(
              issue,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
      leading: IconButton(
        tooltip: pinned ? 'Unpin $code' : 'Pin $code',
        onPressed:
            () => edit(() {
              if (!pins.remove(key)) pins.add(key);
            }),
        icon: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined, size: 18),
      ),
      trailing: PopupMenuButton<int>(
        tooltip: 'Edit $code',
        onSelected: (to) {
          if (to == -2) {
            grade(code);
            return;
          }
          edit(() {
            terms[i].remove(code);
            if (to < 0) {
              pins.remove(key);
              grades.remove(key);
            } else {
              terms[to].add(code);
            }
          });
        },
        itemBuilder:
            (_) => [
              if (info?.type != 'ATC' &&
                  previous?.courseType != CourseType.atc &&
                  !placementCourse(code))
                const PopupMenuItem(value: -2, child: Text('Expected grade')),
              for (var j = 0; j < terms.length; j++)
                if (j != i)
                  PopupMenuItem(
                    value: j,
                    child: Text('Move to ${widget.label(j)}'),
                  ),
              const PopupMenuItem(
                value: -1,
                child: Text('Remove from preview'),
              ),
            ],
      ),
    );
  }
}
