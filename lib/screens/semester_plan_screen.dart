import '../widgets/common/app_search_field.dart';
import '../widgets/common/app_dialog.dart';
import '../utils/page_info_helper.dart';
import 'dart:async';
import '../widgets/plan_sync_status.dart';
import 'package:flutter/material.dart';
import '../constants/app_constants.dart';
import '../models/academic_record.dart';
import '../models/course_history.dart';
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
import '../widgets/app_tools.dart';
import 'course_screen.dart';
import 'generator_screen.dart';

class SemesterPlanScreen extends StatelessWidget {
  const SemesterPlanScreen({super.key});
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

class _SemesterPlanState extends State<_CampusPlan> {
  final store = StudentStore.current();
  final catalog = CoursesMasterService();
  final terms = <List<String>>[];
  final courses = <String,CourseMasterEntry>{};
  final offered = <String,String>{};
  LoadedDegreeAudit? audit;
  AcademicRecord record = AcademicRecord.empty;
  List<CoursePrerequisites>? prereqs;
  bool loading = true;
  bool saved = true;
  int revision = 0;

  StreamSubscription<List<String>>? _updates;

  @override
  void dispose() {
    _updates?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _updates = store.synced('semesters')?.watch((rows) {
      if (mounted) setState(() => _apply(rows));
    });
    load();
  }

  void _apply(List<String> rows) {
    terms..clear()..addAll(rows.isEmpty ? List.generate(4, (_) => <String>[]) :
        rows.map((row) => row.split('|').where((s) => s.isNotEmpty).toList()));
  }

  Future<void> load() async {
    final rows = await store.list('semesters');
    if (!mounted) return;
    _apply(rows);
    await Future.wait([
      catalog.loadForCampus().then((_) {
        for (final c in catalog.allCourses) {
          courses[normalizeCourseCode(c.courseCode)] = c;
        }
      }).catchError((_) {}),
      CourseHistoryService().load().then((_) {
        for (final c in CourseHistoryService().history.courses) {
          if (c.offerings.isNotEmpty) offered[normalizeCourseCode(c.courseCode)] = Terms.label(c.lastOfferedTerm);
        }
      }).catchError((_) {}),
      () async {
        try {
          audit = await loadDegreeAudit();
        } catch (_) {
          audit = null;
        }
        record = audit?.record ?? await AcademicRecordService().load();
      }(),
      () async {
        try {
          prereqs = await PrerequisitesRepository().getCoursesWithPrerequisites();
        } catch (_) {
          prereqs = null;
        }
      }(),
    ]);
    if (mounted) setState(() => loading = false);
  }

  Future<void> change(VoidCallback edit) async {
    final current = ++revision;
    setState(edit);
    final ok = await store.put('semesters', terms.map((t) => t.join('|')).toList());
    if (mounted && current == revision) setState(() => saved = ok);
  }

  Set<String> get planned => terms.expand((t) => t).map(normalizeCourseCode).toSet();

  Future<void> add(int index) async {
    final used = planned;
    String query = '';
    final code = await AppDialog.sheet<String>(
      context: context,
      showDragHandle: false,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: StatefulBuilder(builder: (context, update) {
          final hits = catalog.searchIndex.search(query)
              .where((m) => !used.contains(normalizeCourseCode(m.code))).take(30).toList();
          return SizedBox(height: 480, child: Column(children: [
            Padding(padding: const EdgeInsets.all(16), child: AppSearchField(
              autofocus: true, onChanged: (s) => update(() => query = s),
              hint: 'Search by course code or title',
            )),
            if (hits.isEmpty) const Text('No new matches in this catalogue'),
            Expanded(child: ListView(children: [
              for (final match in hits)
                ListTile(title: Text(match.code),
                  subtitle: Text(courses[normalizeCourseCode(match.code)]?.title ?? ''),
                  trailing: const Icon(Icons.add),
                  onTap: () => Navigator.pop(context, match.code)),
            ])),
          ]));
        }),
      ));
    if (code != null && mounted && index < terms.length &&
        !planned.contains(normalizeCourseCode(code))) {
      change(() => terms[index].add(code));
    }
  }

  Widget termCard(int i, Map<String,List<String>> warnings) {
    final term = terms[i];
    var units = 0.0, hours = 0.0;
    var unknown = 0;
    for (final code in term) {
      final c = courses[normalizeCourseCode(code)];
      if (c == null || c.effectiveCredits <= 0) {
        unknown++;
      } else if (c.isInCreditHours) {
        hours += c.creditHours;
      } else {
        units += c.credits;
      }
    }
    final over = hours > AppLimits.semesterCreditHourCap || units > AppLimits.semesterCreditCap;
    final scheme = Theme.of(context).colorScheme;
    final load = [
      if (units > 0) '${units.toStringAsFixed(1)} units',
      if (hours > 0) '${hours.toStringAsFixed(1)} credit hours',
      if (unknown > 0) '$unknown without credits',
      if (over) 'Over cap',
      if (units > 0 && hours > 0) 'Mixed credit systems',
    ];
    return Card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ListTile(
        title: Text('Semester ${i + 1}', style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(load.isEmpty ? 'No courses yet' : load.join(' · '),
            style: TextStyle(color: over ? scheme.error : scheme.onSurfaceVariant)),
        trailing: IconButton(tooltip: 'Add course to semester ${i+1}',
          icon: const Icon(Icons.add_circle_outline), onPressed: () => add(i))),
      for (final code in term) Builder(builder: (context) {
        final key = normalizeCourseCode(code);
        return ListTile(
          title: Text(code),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(courses[key]?.title ?? 'Outside the current catalogue'),
            if (offered[key] != null) Text('Last offered · ${offered[key]}'),
            for (final line in warnings[code] ?? const <String>[])
              Text(line, style: TextStyle(color: scheme.error)),
          ]),
          onTap: () => CourseScreen.open(context, code),
          trailing: PopupMenuButton<int>(
            clipBehavior: Clip.antiAlias,
            tooltip: 'Move or remove $code',
            onSelected: (to) {
              if (to >= terms.length || i >= terms.length || !terms[i].contains(code)) return;
              change(() {
                terms[i].remove(code);
                if (to >= 0) terms[to].add(code);
              });
            },
            itemBuilder: (_) => [
              for (int j = 0; j < terms.length; j++)
                if (i != j) PopupMenuItem(value: j, child: Text('Move to semester ${j+1}')),
              const PopupMenuItem(value: -1, child: Text('Remove')),
            ]),
        );
      }),
      if (term.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: TextButton.icon(
          icon: const Icon(Icons.auto_awesome_mosaic_outlined, size: 18),
          label: const Text('Build this semester'),
          onPressed: () {
            final draft = (number: i + 1, codes: List<String>.of(term), warnings: warnings);
            Navigator.push(context, MaterialPageRoute<void>(
              builder: (_) => GeneratorScreen(semester: draft)));
          },
        )),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final warnings = forecastRequirements(terms: terms, record: record,
        prerequisites: prereqs ?? []);
    final assigned = planned;
    final outstanding = audit?.cores.values.expand((v) => v)
        .where((slot) => !slot.options.any(record.hasPassed)).toList();
    final covered = outstanding?.where((slot) =>
        slot.options.any((o) => assigned.contains(normalizeCourseCode(o)))).length;
    return Scaffold(appBar: AppBar(title: const Text('Semester planner'),
      actions: [PageInfoHelper.infoButton(context, PageInfoHelper.semesterPlan)]),
      body: loading ? const Center(child: CircularProgressIndicator()) :
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 960),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            PlanSyncStatus(store.synced('semesters'), label: CampusService.currentCampusDisplayName),
            if (!saved) const Text('Couldn’t cache the plan on this device.'),
            const Text('Assumes earlier courses are passed. Offerings and eligibility can change.'),
            if (courses.isEmpty) const Text('Course catalogue unavailable. Reopen to retry.'),
            if (record.isEmpty) const Text('No grade history loaded. Check previous credits manually.'),
            if (prereqs == null || prereqs!.isEmpty) const Text('Prerequisites unavailable.'),
            if (outstanding != null)
              ExpansionTile(title: Text('$covered of ${outstanding.length} remaining core requirements planned'),
                children: [
                  for (final slot in outstanding)
                    ListTile(title: Text(slot.options.join(' / ')),
                        leading: Icon(slot.options.any((o) => assigned.contains(normalizeCourseCode(o)))
                            ? Icons.check_circle_outline : Icons.radio_button_unchecked)),
                ]),
            Wrap(spacing: 8, children: [
              for (final tool in [AppTool.degreeAudit, AppTool.minors])
                TextButton(onPressed: () => AppTools.of(tool).pushOn(Navigator.of(context)),
                    child: Text(AppTools.of(tool).label)),
            ]),
            LayoutBuilder(builder: (context, box) => Wrap(children: [
              for (var i = 0; i < terms.length; i++)
                SizedBox(width: box.maxWidth / (box.maxWidth >= 720 ? 2 : 1),
                    child: termCard(i, warnings)),
            ])),
            Wrap(children: [
              TextButton.icon(onPressed: () => change(() => terms.add([])),
                icon: const Icon(Icons.add), label: const Text('Add semester')),
              if (terms.length > 1 && terms.last.isEmpty)
                TextButton(onPressed: () => change(terms.removeLast),
                    child: const Text('Remove empty semester')),
            ]),
          ]))));
  }
}
