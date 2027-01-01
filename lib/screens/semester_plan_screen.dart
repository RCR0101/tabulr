import '../services/data/student_features.dart';
import '../utils/design_constants.dart';
import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import '../models/cdc_slot.dart';
import '../services/core/semester_plan.dart';
import '../services/data/student_batch.dart';
import '../widgets/semester_destination.dart';
import '../widgets/semester_outlook.dart';
import '../services/core/degree_auditor.dart';

import '../models/academic_record.dart';
import '../models/course_history.dart';
import '../models/minor_programme.dart';
import '../models/prerequisite.dart';
import '../repositories/prerequisites_repository.dart';
import '../services/core/degree_audit_loader.dart';
import '../services/core/plan_journal.dart';
import '../services/core/semester_forecast.dart';
import '../services/data/academic_record_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/course_history_service.dart';
import '../services/data/courses_master_service.dart';
import '../utils/course_code.dart';
import '../utils/page_info_helper.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_notice.dart';
import '../widgets/semester_course_picker.dart';
import '../widgets/common/tabulr_mark.dart';
import '../widgets/plan_sync_status.dart';
import '../widgets/semester_plan_board.dart';
import 'course_screen.dart';
import 'generator_screen.dart';
import 'semester_scenario_screen.dart';
import '../services/core/semester_balance.dart';
import '../services/data/minor_service.dart';
import '../services/ui/secure_logger.dart';

class SemesterPlanScreen extends StatelessWidget {
  const SemesterPlanScreen({super.key});

  static Future<bool> confirmPreviewCopy(BuildContext context) =>
      AppDialog.confirm(
        context: context,
        title: 'Plan changed',
        message:
            'Keep your preview as a separate plan to preserve the newer edits?',
        confirmLabel: 'Save as new',
      );

  static Future<CdcSlot?> chooseRequirement(
    BuildContext context,
    List<CoreRequirement> options, {
    required Map<String, CourseMasterEntry> courses,
    required int? Function(CoreRequirement) due,
  }) => AppDialog.adaptive<CdcSlot>(
    context: context,
    title: 'Compulsory courses to plan',
    subtitle:
        'Retakes and earlier requirements come first. Pick a course to see possible semesters.',
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final r in options)
          ListTile(
            title: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [for (final code in r.slot.options) Text(code)],
            ),
            subtitle: Text(
              [
                if (r.status == CoreStatus.failed) 'Retake',
                'Semester ${r.semester}',
                if ((due(r) ?? 0) < 0) 'Earlier requirement',
                if (r.slot.options.length > 1)
                  'Choose one'
                else if (courses[normalizeCourseCode(r.slot.options.first)]
                    case final c?)
                  c.title,
              ].join(' · '),
            ),
            trailing: const Icon(Icons.add),
            onTap: () => Navigator.pop(context, r.slot),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: CampusService.campusChangeStream,
    builder: (_, _) => _CampusPlan(key: ValueKey(StudentStore.current().scope)),
  );
}

class _CampusPlan extends StatefulWidget {
  const _CampusPlan({required super.key});
  @override
  State<_CampusPlan> createState() => _SemesterPlanState();
}

class _SemesterPlanState extends State<_CampusPlan> with WatchStudentFeatures {
  final store = StudentStore.current();
  final catalog = CoursesMasterService();
  final terms = <List<String>>[];
  final courses = <String, CourseMasterEntry>{};
  final offered = <String, String>{};
  LoadedDegreeAudit? _loadedAudit;
  LoadedDegreeAudit? get audit =>
      StudentFeature.audit.enabled ? _loadedAudit : null;
  AcademicRecord record = AcademicRecord.empty;
  List<CoursePrerequisites>? prereqs;
  bool loading = true;
  bool saved = true;
  int revision = 0;
  final undo = <List<String>>[];
  late SemesterPlan plan;
  OfferingForecast? forecast;
  bool registered = false;
  String label(int i) => plan.label(i, currentStudentBatch());

  StreamSubscription<List<String>>? _updates;

  @override
  void dispose() {
    _updates?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  void _apply(List<String> rows) {
    terms
      ..clear()
      ..addAll(SemesterPlan.unpack(rows));
  }

  Future<void> _select(SemesterPlan next) async {
    final current = ++revision;
    await _updates?.cancel();
    final rows = await store.list(next.key);
    if (!mounted || current != revision) return;
    plan = next;
    undo.clear();
    _apply(rows);
    _updates = store.synced(plan.key)?.watch((rows) {
      if (!mounted ||
          plan.key != next.key ||
          listEquals(rows, SemesterPlan.pack(terms))) {
        return;
      }
      setState(() {
        undo.clear();
        _apply(rows);
      });
    });
  }

  Future<void> _choose() async {
    final choice = await chooseSemesterPlan(context, store, plan, terms);
    if (choice == null || !mounted) return;
    await _activate(choice);
  }

  Future<void> _activate(SemesterPlan choice) async {
    setState(() => loading = true);
    await _select(choice);
    if (!mounted) return;
    registered = choice.key != SemesterPlan.main;
    saved = true;
    setState(() => loading = false);
    await store.put('selectedSemesterPlan', [choice.key]);
  }

  Future<void> _preview(bool balance) async {
    final original = copyTerms(terms);
    final source = plan;
    final batch = currentStudentBatch();
    final campus = CampusService.campusId;
    final minors = MinorService()
        .getMinors()
        .then((all) => all.where((m) => m.offeredAt(campus)).toList())
        .catchError((_) => <MinorProgramme>[]);
    final result = await Navigator.push(
      context,
      MaterialPageRoute<ScenarioResult>(
        builder:
            (_) => SemesterScenarioScreen(
              original: original,
              plan: source,
              label: (i) => source.label(i, batch),
              courses: courses,
              actual: record,
              audit: audit,
              requirements: prereqs ?? [],
              forecast: forecast,
              minors: minors,
              balance: balance,
            ),
      ),
    );
    if (result == null ||
        !mounted ||
        StudentStore.current().scope != store.scope) {
      return;
    }
    if (result.name case final name?) {
      final copy = await saveSemesterCopy(store, source, name, result.terms);
      if (mounted && copy != null) await _activate(copy);
      return;
    }
    if (source.key != plan.key ||
        !listEquals(SemesterPlan.pack(original), SemesterPlan.pack(terms))) {
      final save = await SemesterPlanScreen.confirmPreviewCopy(context);
      if (!mounted || !save) return;
      final copy = await saveSemesterCopy(
        store,
        source,
        '${source.name} preview ${DateTime.now().millisecondsSinceEpoch}',
        result.terms,
      );
      if (mounted && copy != null) await _activate(copy);
      return;
    }
    await change(() => _apply(SemesterPlan.pack(result.terms)));
  }

  Future<void> load() async {
    final index = await store.list(SemesterPlan.index);
    final selected = (await store.list('selectedSemesterPlan')).firstOrNull;
    if (!mounted) return;
    final plans = SemesterPlan.decode(index, plannerStart());
    await _select(
      plans.where((p) => p.key == selected).firstOrNull ?? plans.first,
    );
    if (!mounted) return;
    registered = index.any((r) => r.startsWith('${plan.key}|'));
    await Future.wait([
      catalog
          .loadForCampus()
          .then((_) {
            for (final c in catalog.allCourses) {
              courses[normalizeCourseCode(c.courseCode)] = c;
            }
          })
          .catchError(SecureLogger.ignored('PLANNER', 'Course names unavailable')),
      CourseHistoryService()
          .load()
          .then((_) {
            forecast = OfferingForecast(CourseHistoryService().history);
            for (final c in CourseHistoryService().history.courses) {
              if (c.offerings.isNotEmpty) {
                offered[normalizeCourseCode(c.courseCode)] = Terms.label(
                  c.lastOfferedTerm,
                );
              }
            }
          })
          .catchError(SecureLogger.ignored('PLANNER', 'Course history unavailable')),
      () async {
        try {
          _loadedAudit = await loadDegreeAudit();
        } catch (_) {
          _loadedAudit = null;
        }
        record = _loadedAudit?.record ?? await AcademicRecordService().load();
      }(),
      () async {
        try {
          prereqs =
              await PrerequisitesRepository().getCoursesWithPrerequisites();
        } catch (_) {
          prereqs = null;
        }
      }(),
    ]);
    if (!mounted) return;
    if (!registered) {
      plan = SemesterPlan(plan.key, plan.name, plannerStart());
    }
    if (!registered && terms.any((term) => term.isNotEmpty)) {
      registered = saved = await plan.register(store);
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> change(VoidCallback edit, {bool remember = true}) async {
    final current = ++revision;
    if (remember) {
      undo.add(SemesterPlan.pack(terms));
      if (undo.length > 30) undo.removeAt(0);
    }
    setState(edit);
    final rows = SemesterPlan.pack(terms);
    final target = plan;
    final needsRegistration = !registered;
    final ok =
        await store.put(target.key, rows) &&
        (!needsRegistration || await target.register(store));
    if (mounted && plan.key == target.key && ok) registered = true;
    if (mounted && current == revision) setState(() => saved = ok);
  }

  List<CoreRequirement> get unplanned =>
      audit?.audit.requirements
          .where(
            (r) =>
                r.status != CoreStatus.cleared &&
                SemesterPlan.position(terms, r.slot.options) == null,
          )
          .toList() ??
      [];

  int? _due(CoreRequirement r) =>
      curriculumIndex(r.semester, currentStudentBatch(), plan.start);

  Future<void> suggest() async {
    final options = unplanned;
    // Surface failed and overdue cores first, retaining the curriculum year.
    int priority(CoreRequirement r) =>
        r.status == CoreStatus.failed ? -100 : _due(r) ?? 0;
    options.sort((a, b) => priority(a).compareTo(priority(b)));
    final slot = await SemesterPlanScreen.chooseRequirement(
      context,
      options,
      courses: courses,
      due: _due,
    );
    if (slot != null && mounted) await planCore(slot);
  }

  Future<void> planCore(CdcSlot slot) async {
    final req = unplanned.where((r) => r.slot == slot).firstOrNull;
    final pick = await pickDestination(
      context,
      plan,
      terms,
      slot,
      suggested: req == null ? null : _due(req),
      preview: (code, i) {
        final trial = [
          for (final (j, t) in terms.indexed) [...t, if (i == j) code],
        ];
        final issues =
            forecastRequirements(
              terms: trial,
              record: record,
              prerequisites: prereqs ?? [],
            )[code] ??
            [];
        return [
          if (forecast?.estimate(code, (plan.start + i) % 2 + 1)
              case final estimate?)
            estimate,
          ...issues,
        ];
      },
    );
    if (pick == null ||
        !mounted ||
        pick.index >= terms.length ||
        SemesterPlan.position(terms, slot.options) != null) {
      return;
    }
    change(() => terms[pick.index].add(pick.code));
  }

  Set<String> get planned =>
      terms.expand((t) => t).map(normalizeCourseCode).toSet();

  Future<void> add(int index) async {
    final used = planned;
    final code = await pickSemesterCourse(context, label(index), used, courses);
    if (code != null &&
        mounted &&
        index < terms.length &&
        !planned.contains(normalizeCourseCode(code))) {
      change(() => terms[index].add(code));
    }
  }

  void move(int from, String code, int to) {
    if (to >= terms.length ||
        from >= terms.length ||
        !terms[from].contains(code)) {
      return;
    }
    change(() {
      terms[from].remove(code);
      if (to >= 0) terms[to].add(code);
    });
  }

  @override
  Widget build(BuildContext context) {
    final warnings = forecastRequirements(
      terms: terms,
      record: record,
      prerequisites: prereqs ?? [],
    );
    final outstanding =
        audit?.cores.values
            .expand((v) => v)
            .where((slot) => !slot.options.any(record.hasPassed))
            .toList();
    final estimates = <String, String>{
      for (final (i, term) in terms.indexed)
        for (final code in term)
          if (forecast?.estimate(code, (plan.start + i) % 2 + 1)
              case final estimate?)
            normalizeCourseCode(code): estimate,
    };
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: 'Semester planner',
        actions: [
          if (!loading && undo.isNotEmpty)
            IconButton(
              tooltip: 'Undo plan edit',
              icon: const Icon(Icons.undo),
              onPressed:
                  () =>
                      change(() => _apply(undo.removeLast()), remember: false),
            ),
          PageInfoHelper.infoButton(context, PageInfoHelper.semesterPlan),
        ],
      ),
      body:
          loading
              ? const Center(child: TileLoader())
              : SemesterPlanBoard(
                key: ValueKey(plan.key),
                label: label,
                planName: plan.name,
                onChoosePlan: _choose,
                estimates: estimates,
                links: prereqs == null ? null : PlanLinks(prereqs!, planned),
                outlook:
                    audit == null
                        ? null
                        : SemesterOutlook(
                          data: audit!,
                          projected: projectCoursework(audit!, terms, courses),
                          checks:
                              warnings.values.where((w) => w.isNotEmpty).length,
                          unknown: planned.any(
                            (k) => (courses[k]?.credits ?? 0) <= 0,
                          ),
                        ),

                onPlanCore: planCore,
                terms: terms,
                courses: courses,
                offered: offered,
                warnings: warnings,
                outstanding: outstanding,
                syncStatus: PlanSyncStatus(
                  store.synced(plan.key),
                  label: CampusService.currentCampusDisplayName,
                ),
                notices: [
                  if (!saved)
                    const AppNotice(
                      'Couldn’t cache the plan on this device.',
                      tone: NoticeTone.error,
                    ),
                  if (courses.isEmpty)
                    const AppNotice(
                      'Course catalogue unavailable. Reopen to retry.',
                      tone: NoticeTone.warning,
                    ),
                  if (record.isEmpty || prereqs == null || prereqs!.isEmpty)
                    AppNotice(
                      [
                        if (record.isEmpty)
                          'No grade history loaded. Check previous credits manually.',
                        if (prereqs == null || prereqs!.isEmpty)
                          'Prerequisites unavailable.',
                      ].join(' '),
                    ),
                ],
                onAddCourse: add,
                onOpenCourse: (code) => CourseScreen.open(context, code),
                onMove: move,
                onAddSemester: () => change(() => terms.add([])),
                onRemoveSemester: () {
                  if (terms.length > 1 && terms.last.isEmpty) {
                    change(terms.removeLast);
                  }
                },
                onBuild: (i) {
                  final draft = (
                    number: plan.number(i, currentStudentBatch()),
                    codes: List<String>.of(terms[i]),
                    warnings: warnings,
                  );
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => GeneratorScreen(semester: draft),
                    ),
                  );
                },
                tools: [
                  (
                    label: 'What if?',
                    icon: Icons.science_outlined,
                    run: () => _preview(false),
                  ),
                  if (terms.length > 1 && planned.isNotEmpty)
                    (
                      label: 'Balance',
                      icon: Icons.balance,
                      run: () => _preview(true),
                    ),
                  if (unplanned.isNotEmpty)
                    (
                      label: 'Compulsory courses (${unplanned.length})',
                      icon: Icons.auto_awesome_outlined,
                      run: suggest,
                    ),
                ],
              ),
    );
  }
}
