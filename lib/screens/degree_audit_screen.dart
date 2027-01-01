import '../widgets/common/hover_nudge.dart';
import '../services/data/student_features.dart';
import 'package:flutter/material.dart';
import '../models/academic_record.dart';
import '../models/elective_requirements.dart';
import '../repositories/prerequisites_repository.dart';
import '../services/core/bottleneck_analyzer.dart';
import '../services/core/degree_audit_loader.dart';
import '../services/core/audit_semesters.dart';
import '../widgets/audit_course_row.dart';
import '../widgets/elective_progress_summary.dart';
import '../services/core/degree_auditor.dart';
import '../services/data/course_history_service.dart';
import '../services/data/courses_master_service.dart';
import '../services/data/profile_service.dart';
import '../services/data/student_batch.dart';
import '../utils/course_code.dart';
import '../utils/design_constants.dart';
import '../utils/page_info_helper.dart';
import '../widgets/app_tools.dart';
import '../widgets/command_palette.dart';
import '../models/elective_pool.dart';
import '../widgets/common/app_action_row.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/tabulr_surface.dart';
import 'course_screen.dart';
import '../widgets/degree_card.dart';
import '../widgets/degree_wall.dart';
import '../widgets/semester_destination.dart';
import '../services/core/timetable_service.dart';
import '../services/data/config_service.dart';
import '../models/audit_group.dart';
import '../models/admin_todo.dart' show countOf;

/// The student's transcript against their degree's core courses, plus electives
/// cleared. See [DegreeAuditor].
class DegreeAuditScreen extends StatefulWidget {
  const DegreeAuditScreen({super.key});

  @override
  State<DegreeAuditScreen> createState() => _DegreeAuditScreenState();
}

class _DegreeAuditScreenState extends State<DegreeAuditScreen> with WatchStudentFeatures {
  bool _active = StudentFeature.audit.enabled;
  int _request = 0;

  @override
  void featuresChanged() {
    if (_active == StudentFeature.audit.enabled) return;
    _active = StudentFeature.audit.enabled;
    _request++;
    if (_active) _reload();
    super.featuresChanged();
  }

  bool _loading = true;
  bool _failed = false;
  String? _branch; // resolved primary branch, for the "set your branch" prompt
  AuditGroup? _statusFilter;

  /// The 2026 batch's charts stop at first year until departments publish more.
  bool _laterYearsPending = false;
  DegreeAudit? _audit;
  BottleneckReport? _report;
  ElectiveRequirement? _electiveReq;
  AcademicRecord _record = AcademicRecord.empty;

  /// Course names by normalised code. The rows fall back to codes alone.
  Map<String, String> _titles = const {};
  Map<String, double> _units = const {};

  /// For the wall: what each course asks for first, and what is being taken.
  Map<String, List<List<String>>> _needs = const {};
  Set<String> _current = const {};

  @override
  void initState() {
    super.initState();
    if (_active) _load();
    CommandPaletteActions.registerTool(AppTool.degreeAudit, () => !_active ? [] : [
      CommandPaletteEntry(
        label: 'Filter: All courses',
        subtitle: _statusFilter == null ? 'Current filter' : 'Clear status filter',
        icon: Icons.list_alt_rounded,
        category: CommandCategory.context,
        onSelect: () {
          if (mounted) setState(() => _statusFilter = null);
        },
      ),
      CommandPaletteEntry(
        label: 'Filter: To retake',
        subtitle: 'Show failed core courses needing a retake',
        icon: Icons.replay_rounded,
        category: CommandCategory.context,
        onSelect: () {
          if (mounted) setState(() => _statusFilter = AuditGroup.retake);
        },
      ),
      CommandPaletteEntry(
        label: 'Filter: To do',
        subtitle: 'Show remaining untaken core courses',
        icon: Icons.hourglass_empty_rounded,
        category: CommandCategory.context,
        onSelect: () {
          if (mounted) setState(() => _statusFilter = AuditGroup.todo);
        },
      ),
      CommandPaletteEntry(
        label: 'Filter: Cleared',
        subtitle: 'Show courses cleared in each semester',
        icon: Icons.check_circle_outline_rounded,
        category: CommandCategory.context,
        onSelect: () {
          if (mounted) setState(() => _statusFilter = AuditGroup.cleared);
        },
      ),
      CommandPaletteEntry(
        label: 'Reload Degree Audit',
        subtitle: 'Refresh transcript and core requirements',
        icon: Icons.refresh_rounded,
        category: CommandCategory.context,
        onSelect: () {
          if (!mounted) return;
          setState(() => _loading = true);
          _load();
        },
      ),
    ]);
  }

  @override
  void dispose() {
    CommandPaletteActions.unregisterTool(AppTool.degreeAudit);
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() => _loading = true);
    _load();
  }

  Future<void> _load() async {
    if (!_active) return;
    final request = ++_request;
    LoadedDegreeAudit? result;
    try {
      result = await loadDegreeAudit();
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
      return;
    }
    if (!mounted || request != _request) return;
    final loaded = result;
    _failed = false;
    if (loaded == null) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _branch = null;
      });
      return;
    }
    final audit = loaded.audit;
    // Each falls back to nothing, so none of them can hold up the audit.
    final (report, (titles, units), needs, current) =
        await (
          _analyzeBottlenecks(audit),
          _loadTitles(),
          _loadNeeds(),
          _loadCurrent(),
        ).wait;

    if (!mounted || request != _request) return;
    setState(() {
      _loading = false;
      _branch = loaded.primaryBranch;
      _record = loaded.record;
      _titles = titles;
      _units = units;
      _needs = needs;
      _current = current;
      _laterYearsPending =
          (loaded.batch ?? 0) >= 2026 &&
          loaded.cores.entries.every((e) => e.key.startsWith('1-') || e.value.isEmpty);
      _audit = audit;
      _report = report;
      _electiveReq = loaded.electiveReq;
    });
  }

  Future<(Map<String, String>, Map<String, double>)> _loadTitles() async {
    try {
      final master = CoursesMasterService();
      await master.loadForCampus();
      return (
        {
          for (final c in master.allCourses)
            normalizeCourseCode(c.courseCode): c.title,
        },
        {
          for (final c in master.allCourses)
            if (c.effectiveCredits > 0)
              normalizeCourseCode(c.courseCode): c.effectiveCredits,
        },
      );
    } catch (_) {
      return const (<String, String>{}, <String, double>{});
    }
  }

  Future<Map<String, List<List<String>>>> _loadNeeds() async {
    try {
      return {
        for (final c
            in await PrerequisitesRepository().getCoursesWithPrerequisites())
          normalizeCourseCode(c.courseCode): [
            for (final g in c.groups)
              if (g.isNotEmpty) [for (final o in g.options) o.courseCode],
          ],
      };
    } catch (_) {
      return const {};
    }
  }

  /// The courses on the timetable every page opens on, while its term lasts.
  Future<Set<String>> _loadCurrent() async {
    try {
      final timetable = await startingTimetable(
        await TimetableService().getAllTimetables(),
      );
      if (timetable == null || ConfigService().isPastTerm(timetable.term)) {
        return const {};
      }
      return {
        for (final s in timetable.selectedSections)
          normalizeCourseCode(s.courseCode),
      };
    } catch (_) {
      return const {};
    }
  }

  /// Which remaining cores hold up the rest. If the data can't load, the audit
  /// above still shows.
  Future<BottleneckReport?> _analyzeBottlenecks(DegreeAudit audit) async {
    final remaining = <String>{
      for (final r in [
        ...audit.pendingRequirements,
        ...audit.failedRequirements,
      ])
        normalizeCourseCode(r.slot.options.first),
    };
    if (remaining.isEmpty) return null;

    try {
      await CourseHistoryService().load();
      final history = CourseHistoryService().history;
      final parity = <String, OfferingParity>{
        for (final t in history.courses)
          normalizeCourseCode(t.courseCode): BottleneckAnalyzer.parityOf(
            t.offerings.map((o) => o.term),
          ),
      };

      final withPrereqs =
          await PrerequisitesRepository().getCoursesWithPrerequisites();
      final edges = <String, Set<String>>{
        for (final cp in withPrereqs)
          normalizeCourseCode(cp.courseCode): {
            for (final g in cp.groups)
              for (final o in g.options) normalizeCourseCode(o.courseCode),
          },
      };

      return BottleneckAnalyzer.analyze(
        remaining: remaining,
        parity: parity,
        prereqEdges: edges,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!StudentFeature.audit.enabled) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'Degree Audit'),
        body: const Center(child: Padding(padding: EdgeInsets.all(24),
          child: Text('Degree Audit is paused for this campus. Check the official curriculum. Your academic record and semester plans are unchanged.'))),
      );
    }
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.fact_check_outlined,
          title: 'Degree Audit',
          subtitle: 'Core & elective completion',
        ),
        actions: [
          PageInfoHelper.infoButton(context, PageInfoHelper.degreeAudit),
        ],
      ),
      body:
          _loading
              ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: const TimetableListSkeleton(count: 4),
                ),
              )
              : _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_failed) {
      return Center(
        child: EmptyStateWidget(
          icon: Icons.cloud_off_outlined,
          title: "Couldn't load your degree audit",
          subtitle: 'Your grades are safe. Check your connection and try again.',
          actionLabel: 'Try again',
          actionIcon: Icons.refresh,
          onAction: () {
            setState(() => _loading = true);
            _load();
          },
        ),
      );
    }
    if (_branch == null) {
      return SetDegreePrompt(onReturn: _reload);
    }
    final audit = _audit;
    if (audit == null || (audit.total == 0 && !_record.hasCourses)) {
      return Center(
        child: EmptyStateWidget(
          icon: Icons.school_outlined,
          title: 'No core courses on file',
          subtitle: 'Your branch has no core-course data yet.',
          actionLabel: 'Open Profile',
          onAction: () => openProfile(context, _reload),
        ),
      );
    }
    final profile = ProfileService().cached;
    return DegreeAuditView(
      degree: DegreeCard(
        branches: [
          _branch!,
          if (profile.secondaryBranch != null) profile.secondaryBranch!,
        ],
        detail: joinedLabel(clampedStudentBatch()),
        onChange: () => openProfile(context, _reload),
      ),
      audit: audit,
      record: _record,
      titles: _titles,
      units: _units,
      needs: _needs,
      current: _current,
      report: _report,
      electiveReq: _electiveReq,
      laterYearsPending: _laterYearsPending,
      statusFilter: _statusFilter,
      onStatusFilterChanged: (status) => setState(() => _statusFilter = status),
    );
  }
}

/// The audit itself, given everything it shows.
class DegreeAuditView extends StatefulWidget {
  const DegreeAuditView({
    super.key,
    this.degree,
    required this.audit,
    required this.record,
    this.titles = const {},
    this.units = const {},
    this.needs = const {},
    this.current = const {},
    this.report,
    this.electiveReq,
    this.laterYearsPending = false,
    this.statusFilter,
    this.onStatusFilterChanged,
  });

  /// The degree it is for, shown first.
  final Widget? degree;
  final DegreeAudit audit;
  final AcademicRecord record;

  /// Keyed by [normalizeCourseCode].
  final Map<String, String> titles;

  /// See [DegreeWall].
  final Map<String, double> units;
  final Map<String, List<List<String>>> needs;
  final Set<String> current;
  final BottleneckReport? report;
  final ElectiveRequirement? electiveReq;
  final bool laterYearsPending;
  final AuditGroup? statusFilter;
  final ValueChanged<AuditGroup?>? onStatusFilterChanged;

  @override
  State<DegreeAuditView> createState() => _DegreeAuditViewState();
}

class _DegreeAuditViewState extends State<DegreeAuditView> {
  /// Local fallback when the caller doesn't control the status filter.
  AuditGroup? _localOnly;
  AuditGroup? get _only =>
      widget.onStatusFilterChanged != null ? widget.statusFilter : _localOnly;

  static const double _gap = AppDesign.spacingMd;

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final bySemester = auditSemesters(widget.audit, widget.record);
    final courses = bySemester.values.expand((rows) => rows);
    final semesters = [
      for (final e in bySemester.entries)
        if (e.value.any((row) => _shows(row)))
          _semesterCard(e.key, e.value),
    ];
    final showReport = report != null &&
        (report.bottlenecks.isNotEmpty || report.criticalPathLength > 1);

    return SingleChildScrollView(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: AppDesign.boardBounds,
          child: Padding(
            padding: const EdgeInsets.all(AppDesign.spacingMd),
            child: LayoutBuilder(
              builder: (context, box) {
                final columns = box.maxWidth >= 720 ? 2 : 1;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: _gap,
                  // Each card is drawn once and then only moves.
                  children: [for (final card in <Widget>[
                    if (widget.degree != null) widget.degree!,
                    if (widget.audit.total > 0)
                      _overview()
                    else
                      _note(Icons.info_outline_rounded, 'Core requirements are unavailable for this branch. Showing your saved courses.'),

                    if (showReport) _planAhead(report),
                    if (widget.record.isNotEmpty && widget.audit.total > 0)
                      _electivesSection(wide: box.maxWidth >= 820),
                    if (!widget.record.hasCourses)
                      _note(
                        Icons.calculate_outlined,
                        'Add your grades in the CGPA Calculator to see what '
                        'you have cleared.',
                      ),
                    if (widget.laterYearsPending)
                      _note(
                        Icons.info_outline_rounded,
                        'First year only. Years 2 to 4 of the 2026 curriculum '
                        'will be counted once departments publish them.',
                      ),
                    Text('Courses by semester', style: Theme.of(context).textTheme.titleMedium),
                    _filters(courses),
                    // Dealt left to right, so the semesters still read in order.
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: _gap,
                      children: [
                        for (var c = 0; c < columns; c++)
                          Expanded(
                            child: Column(
                              spacing: _gap,
                              children: [
                                for (var i = c; i < semesters.length; i += columns)
                                  RepaintBoundary(child: semesters[i]),
                              ],
                            ),
                          ),
                      ],
                    ),
                    Text(
                      widget.electiveReq != null
                          ? 'Core status uses your branch chart. Elective targets come from the 2025–26 Bulletin.'
                          : 'Core status uses your branch chart. Elective targets are unavailable for this curriculum.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ]) RepaintBoundary(child: card)],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _overview() {
    final audit = widget.audit;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final left = audit.total - audit.cleared;
    final retaking = audit.failedRequirements
        .where((r) => r.slot.options.map(normalizeCourseCode).any(widget.current.contains))
        .length;

    final progress = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${audit.cleared} of ${audit.total} core courses cleared',
          style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(
          audit.coreComplete
              ? 'All your core courses are done.'
              : '$left left. Tap a course to see what it needs.',
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppDesign.spacingMd),
        DegreeWall(
          audit: audit,
          titles: widget.titles,
          units: widget.units,
          needs: widget.needs,
          current: widget.current,
          onOpenCourse: (code) => CourseScreen.open(context, code),
        ),
      ],
    );
    return TabulrSurface(
      padding: const EdgeInsets.all(AppDesign.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          progress,
          if (audit.failed > 0)
            TextButton.icon(
              onPressed: () => _filter(
                _only == AuditGroup.retake ? null : AuditGroup.retake,
              ),
              icon: Icon(Icons.replay, color: scheme.error),
              label: Text(
                _only == AuditGroup.retake
                    ? 'Show all courses'
                    : [
                        '${countOf(audit.failed, 'core course')} to retake',
                        // Blue on the wall, like the rest of the timetable.
                        if (retaking > 0) '$retaking on your timetable',
                      ].join(', '),
                style: TextStyle(color: scheme.error),
              ),
            ),
        ],
      ),
    );
  }

  bool _shows(AuditCourse row) => _only == null || row.group == _only;

  void _filter(AuditGroup? status) {
    if (widget.onStatusFilterChanged != null) {
      widget.onStatusFilterChanged!(status);
    } else {
      setState(() => _localOnly = status);
    }
  }

  final _expanded = <ElectivePool>{};

  Widget _electivesSection({required bool wide}) {
    final audit = widget.audit;
    final req = widget.electiveReq;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    Widget group(ElectivePool pool) {
      final items = switch (pool) {
        ElectivePool.discipline => audit.delCourses,
        ElectivePool.humanities => audit.huelCourses,
        ElectivePool.open => audit.opelCourses,
      };
      final open = _expanded.contains(pool);
      final summary = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ElectiveProgressSummary(
              pool: pool,
              audit: audit,
              requirements: req,
            ),
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(width: 8),
            Icon(open ? Icons.expand_less : Icons.expand_more),
          ],
        ],
      );
      return TabulrSurface(
        child: Column(
          children: [
            if (items.isEmpty)
              Padding(padding: const EdgeInsets.all(12), child: summary)
            else
              AppActionRow(
                expanded: open,
                padding: const EdgeInsets.all(12),
                onTap: () => setState(() {
                  if (!_expanded.remove(pool)) _expanded.add(pool);
                }),
                child: summary,
              ),
            if (open)
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 0, 2, 2),
                child: Column(
                  children: [
                    for (final item in items) ...[
                      Divider(
                        height: 1,
                        indent: AuditCourseRow.inset,
                        endIndent: AuditCourseRow.inset,
                        color: scheme.outlineVariant,
                      ),
                      AuditCourseRow(
                        code: _pretty(item.courseCode),
                        title: _title(item.courseCode, item.courseTitle),
                        credits: item.credits,
                        inHours: widget.record.attemptFor(item.courseCode)?.entry.isInCreditHours ?? false,
                        grade: item.grade,
                        cleared: true,
                        semester: item.semester,
                        note: switch (item.overflowFrom) {
                          'DEL' => 'Extra discipline elective',
                          null => null,
                          final pool => 'From $pool',
                        },
                        onOpen: () => CourseScreen.open(context, item.courseCode),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text('Electives', style: text.titleMedium),
        if (req == null)
          Text('Elective targets unavailable', style: text.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          )),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _gap,
            children: [
              for (final pool in ElectivePool.values)
                Expanded(child: group(pool)),
            ],
          )
        else
          for (final pool in ElectivePool.values) group(pool),
      ],
    );
  }

  Widget _filters(Iterable<AuditCourse> courses) {
    Widget chip(String label, int count, AuditGroup? status) => ChoiceChip(
      showCheckmark: false,
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      label: Text('$label · $count'),
      selected: _only == status,
      onSelected: (_) => _filter(status),
    );
    return Wrap(
      spacing: AppDesign.spacingSm,
      runSpacing: AppDesign.spacingSm,
      children: [
        chip('All', courses.length, null),
        for (final group in AuditGroup.values)
          if (courses.where((c) => c.group == group).length case final count
              when count > 0 || _only == group)
            chip(group.label, count, group),
      ],
    );
  }

  Widget _planAhead(BottleneckReport report) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final warning = AppDesign.warning(context);
    return TabulrSurface(
      padding: const EdgeInsets.all(AppDesign.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppDesign.spacingSm + 4,
        children: [
          Text(
            'Plan these early',
            style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          for (final b in report.bottlenecks)
            Row(
              children: [
                _badge(Icons.schedule_rounded, warning),
                const SizedBox(width: AppDesign.spacingSm + 4),
                Expanded(
                  child: _course(
                    b.code,
                    note: '${b.parity.label}. ${b.gatesDownstream} later core '
                        'course${b.gatesDownstream == 1 ? ' needs' : 's need'} it.',
                  ),
                ),
              ],
            ),
          if (report.criticalPathLength > 1)
            Wrap(
              spacing: AppDesign.spacingXs,
              runSpacing: AppDesign.spacingXs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Take in this order, at least '
                  '${report.criticalPathLength} semesters:',
                  style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                for (final (i, code) in report.criticalPath.indexed) ...[
                  if (i > 0)
                    HoverNudge(child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    )),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: AppDesign.chipBorderRadius(context),
                    ),
                    child: Text(
                      _pretty(code),
                      style: text.labelSmall?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  /// In line with the text of the rows, whose highlight reaches further out.
  static Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AuditCourseRow.inset),
    child: child,
  );

  Widget _semesterCard(String semester, List<AuditCourse> rows) {
    final text = Theme.of(context).textTheme;
    final cleared = rows.where((row) => row.cleared).length;
    final visible = rows.where((row) => _shows(row)).toList();
    final done = AuditCourseRow.clearedColor(Theme.of(context));
    return TabulrSurface(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDesign.spacingMd - AuditCourseRow.inset,
        vertical: AppDesign.spacingMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _inset(Row(
            children: [
              Expanded(
                child: Text(
                  semester.startsWith('ST ') ? semester : 'Semester $semester',
                  style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                '$cleared/${rows.length}',
                style: AppDesign.tabular(
                  text.labelMedium!.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          )),
          const SizedBox(height: AppDesign.spacingSm),
          _inset(ClipRRect(
            borderRadius: AppDesign.chipBorderRadius(context),
            child: LinearProgressIndicator(
              value: cleared / rows.length,
              minHeight: 5,
              backgroundColor: done.withValues(alpha: 0.15),
              color: done,
            ),
          )),
          const SizedBox(height: AppDesign.spacingSm),
          for (final (i, row) in visible.indexed) ...[
            if (i > 0)
              _inset(
                Divider(
                  height: 1,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
            _semesterRow(row),
          ],
        ],
      ),
    );
  }

  String _title(String code, String fallback) {
    final title = widget.titles[normalizeCourseCode(code)];
    return title == null || title.isEmpty ? fallback : title;
  }

  Widget _planButton(CoreRequirement r) => IconButton(
    tooltip: 'Plan ${r.slot.options.join(" / ")}',
    icon: const Icon(Icons.playlist_add_rounded),
    onPressed: () => planFromAudit(context, r.slot),
  );

  Widget _semesterRow(AuditCourse row) {
    final course = row.entry;
    final core = row.core;
    final code = course?.courseCode ?? core?.clearedBy ?? core!.slot.options.first;
    final key = normalizeCourseCode(code);
    final needsPlan = core != null && core.status != CoreStatus.cleared;
    return AuditCourseRow(
      code: _pretty(code),
      title: _title(code, course?.courseTitle ?? ''),
      credits: course?.credits ?? widget.units[key],
      inHours: course?.isInCreditHours ?? false,
      grade: course?.grade,
      pendingLabel: course == null ? 'To do' : 'Pending',
      cleared: row.cleared,
      category: core == null ? row.category : 'CDC',
      onOpen: () => CourseScreen.open(context, code),
      plan: needsPlan ? _planButton(core) : null,
      alternatives: needsPlan && core.slot.isChoice
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final option in core.slot.options)
                  if (normalizeCourseCode(option) != key)
                    _course(option, prefix: 'or '),
              ],
            )
          : null,
    );
  }

  Widget _badge(IconData icon, Color color) => Container(
    width: 28,
    height: 28,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      shape: BoxShape.circle,
    ),
    child: Icon(icon, size: 16, color: color),
  );

  /// [BottleneckAnalyzer] works in codes without spaces; people don't.
  static String _pretty(String code) => code.replaceFirstMapped(
    RegExp(r'^([A-Z]+)([A-Z]\d)'),
    (m) => '${m[1]} ${m[2]}',
  );

  Widget _course(String code, {String prefix = '', String? note}) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final title = widget.titles[normalizeCourseCode(code)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$prefix${_pretty(code)}',
          style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        if (title != null && title.isNotEmpty)
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
        if (note != null) Text(note, style: muted),
      ],
    );
  }

  Widget _note(IconData icon, String message) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppDesign.spacingSm + 4),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: scheme.onSecondaryContainer),
          const SizedBox(width: AppDesign.spacingSm + 4),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: scheme.onSecondaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}
