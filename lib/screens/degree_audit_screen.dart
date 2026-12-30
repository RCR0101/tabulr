import '../services/data/student_features.dart';
import 'package:flutter/material.dart';
import '../models/academic_record.dart';
import '../models/elective_requirements.dart';
import '../repositories/prerequisites_repository.dart';
import '../services/core/bottleneck_analyzer.dart';
import '../services/core/degree_audit_loader.dart';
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
import '../widgets/common/app_tappable.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/tabulr_surface.dart';
import 'course_screen.dart';
import '../widgets/degree_card.dart';
import '../widgets/degree_wall.dart';
import '../widgets/semester_destination.dart';
import '../services/core/timetable_service.dart';
import '../services/data/config_service.dart';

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
  CoreStatus? _statusFilter;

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
        label: 'Filter: All core courses',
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
          if (mounted) setState(() => _statusFilter = CoreStatus.failed);
        },
      ),
      CommandPaletteEntry(
        label: 'Filter: To do',
        subtitle: 'Show remaining untaken core courses',
        icon: Icons.hourglass_empty_rounded,
        category: CommandCategory.context,
        onSelect: () {
          if (mounted) setState(() => _statusFilter = CoreStatus.pending);
        },
      ),
      CommandPaletteEntry(
        label: 'Filter: Cleared',
        subtitle: 'Show completed core courses',
        icon: Icons.check_circle_outline_rounded,
        category: CommandCategory.context,
        onSelect: () {
          if (mounted) setState(() => _statusFilter = CoreStatus.cleared);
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
    if (audit == null || audit.total == 0) {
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
  final CoreStatus? statusFilter;
  final ValueChanged<CoreStatus?>? onStatusFilterChanged;

  @override
  State<DegreeAuditView> createState() => _DegreeAuditViewState();
}

class _DegreeAuditViewState extends State<DegreeAuditView> {
  /// Local fallback when the caller doesn't control the status filter.
  CoreStatus? _localOnly;
  CoreStatus? get _only =>
      widget.onStatusFilterChanged != null ? widget.statusFilter : _localOnly;

  static const double _gap = AppDesign.spacingMd;

  (IconData, Color, String) _look(CoreStatus status) {
    final scheme = Theme.of(context).colorScheme;
    return switch (status) {
      // success() is the theme's secondary, which is grey in some themes.
      CoreStatus.cleared => (
        Icons.check_rounded,
        Color.lerp(Colors.green, scheme.primary, 0.2)!,
        'Cleared',
      ),
      CoreStatus.failed => (Icons.replay_rounded, scheme.error, 'Retake'),
      CoreStatus.pending => (
        Icons.hourglass_empty_rounded,
        scheme.onSurfaceVariant,
        'To do',
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final semesters = [
      for (final e in widget.audit.bySemester.entries)
        if (_only == null || e.value.any((r) => r.status == _only))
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
                  children: [
                    if (widget.degree != null) widget.degree!,
                    _overview(wide: columns == 2),
                    if (widget.record.isNotEmpty)
                      _electivesSection(wide: box.maxWidth >= 820),
                    if (widget.record.isEmpty)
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
                    if (showReport) _planAhead(report),
                    _filters(),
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
                                  semesters[i],
                              ],
                            ),
                          ),
                      ],
                    ),
                    Text(
                      widget.electiveReq != null
                          ? 'Core (CDC) status uses your branch chart. Elective targets '
                              '(Bulletin 2025–26): discipline ${widget.electiveReq!.delTargetLabel}, '
                              'humanities ${widget.electiveReq!.huelTargetLabel}, '
                              'open ${widget.electiveReq!.opelTargetLabel}.'
                          : 'Core (CDC) courses only. Elective targets shown here are '
                              'from Bulletin 2025–26 (2025 & earlier batches).',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _overview({required bool wide}) {
    final audit = widget.audit;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final left = audit.total - audit.cleared;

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
    final req = widget.electiveReq;
    String fmtUnits(double u) => u == u.truncateToDouble() ? '${u.toInt()} U' : '${u.toStringAsFixed(1)} U';
    final delTile = _stat(
      'Discipline electives',
      audit.clearedDels,
      scheme.primary,
      subtitle: req != null
          ? '${fmtUnits(audit.delUnitsCleared)} · ${req.delTargetLabel}'
          : fmtUnits(audit.delUnitsCleared),
    );
    final huelTile = _stat(
      'Humanities electives',
      audit.clearedHuels,
      scheme.tertiary,
      subtitle: req != null
          ? '${fmtUnits(audit.huelUnitsCleared)} · ${req.huelTargetLabel}'
          : fmtUnits(audit.huelUnitsCleared),
    );
    final opelTile = _stat(
      'Open electives',
      audit.clearedOpels,
      scheme.secondary,
      subtitle: req != null
          ? '${fmtUnits(audit.opelUnitsCleared)} · ${req.opelTargetLabel}'
          : fmtUnits(audit.opelUnitsCleared),
    );
    final retakeTile = _stat(
      'To retake',
      audit.failed,
      _look(CoreStatus.failed).$2,
    );
    final stats = wide
        ? IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppDesign.spacingSm,
              children: [
                Expanded(child: retakeTile),
                Expanded(child: delTile),
                Expanded(child: huelTile),
                Expanded(child: opelTile),
              ],
            ),
          )
        : Column(
            spacing: AppDesign.spacingSm,
            children: [
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppDesign.spacingSm,
                  children: [
                    Expanded(child: retakeTile),
                    Expanded(child: delTile),
                  ],
                ),
              ),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppDesign.spacingSm,
                  children: [
                    Expanded(child: huelTile),
                    Expanded(child: opelTile),
                  ],
                ),
              ),
            ],
          );

    return TabulrSurface(
      padding: const EdgeInsets.all(AppDesign.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          progress,
          const SizedBox(height: AppDesign.spacingLg),
          stats,
        ],
      ),
    );
  }

  Widget _stat(String label, int count, Color color, {String? subtitle}) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(AppDesign.spacingSm + 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$count',
            style: AppDesign.tabular(
              text.titleLarge!.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: text.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppDesign.tabular(
                text.labelSmall!.copyWith(
                  color: color.withValues(alpha: 0.9),
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _electivesSection({required bool wide}) {
    final audit = widget.audit;
    final req = widget.electiveReq;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    String fmtUnits(double u) =>
        u == u.truncateToDouble() ? '${u.toInt()} U' : '${u.toStringAsFixed(1)} U';

    Widget groupCard({
      required String title,
      required IconData icon,
      required Color color,
      required List<ClearedElective> items,
      required double units,
      String? target,
    }) {
      return TabulrSurface(
        padding: const EdgeInsets.all(AppDesign.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(icon, size: 17, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: AppDesign.pillBorderRadius,
                  ),
                  child: Text(
                    '${items.length} · ${fmtUnits(units)}',
                    style: AppDesign.tabular(
                      text.labelSmall!.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (target != null) ...[
              const SizedBox(height: 2),
              Text(
                'Bulletin 2025–26: $target',
                style: text.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppDesign.spacingSm),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'None cleared yet.',
                  style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              )
            else
              for (final (i, item) in items.indexed) ...[
                if (i > 0)
                  Divider(
                    height: 12,
                    color: scheme.outlineVariant.withValues(alpha: 0.45),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: AppTappable(
                                  onTap:
                                      () => CourseScreen.open(
                                        context,
                                        item.courseCode,
                                      ),
                                  child: Text(
                                    item.courseCode,
                                    style: text.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: scheme.primary,
                                    ),
                                  ),
                                ),
                              ),
                              if (item.overflowFrom != null) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.primary.withValues(alpha: 0.12),
                                    borderRadius: AppDesign.pillBorderRadius,
                                  ),
                                  child: Text(
                                    item.overflowFrom == 'DEL'
                                        ? 'extra discipline elective'
                                        : 'from ${item.overflowFrom}',
                                    style: text.labelSmall?.copyWith(
                                      color: scheme.primary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          Text(
                            widget.titles[normalizeCourseCode(item.courseCode)] ??
                                item.courseTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          item.grade ?? '—',
                          style: AppDesign.tabular(
                            text.labelMedium!.copyWith(
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        ),
                        Text(
                          '${item.semester} · ${fmtUnits(item.credits)}',
                          style: AppDesign.tabular(
                            text.labelSmall!.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
          ],
        ),
      );
    }

    final delCard = groupCard(
      title: 'Discipline',
      icon: Icons.school_outlined,
      color: scheme.primary,
      items: audit.delCourses,
      units: audit.delUnitsCleared,
      target: req?.delTargetLabel,
    );
    final huelCard = groupCard(
      title: 'Humanities',
      icon: Icons.library_books_outlined,
      color: scheme.tertiary,
      items: audit.huelCourses,
      units: audit.huelUnitsCleared,
      target: req?.huelTargetLabel,
    );
    final opelCard = groupCard(
      title: 'Open',
      icon: Icons.explore_outlined,
      color: scheme.secondary,
      items: audit.opelCourses,
      units: audit.opelUnitsCleared,
      target: req?.opelTargetLabel,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppDesign.spacingSm,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            'Electives completed',
            style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _gap,
            children: [
              Expanded(child: delCard),
              Expanded(child: huelCard),
              Expanded(child: opelCard),
            ],
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: _gap,
            children: [delCard, huelCard, opelCard],
          ),
      ],
    );
  }

  Widget _filters() {
    final audit = widget.audit;
    Widget chip(String label, int count, CoreStatus? status) => ChoiceChip(
      showCheckmark: false,
      label: Text('$label · $count'),
      selected: _only == status,
      onSelected: (_) {
        if (widget.onStatusFilterChanged != null) {
          widget.onStatusFilterChanged!(status);
        } else {
          setState(() => _localOnly = status);
        }
      },
    );
    return Wrap(
      spacing: AppDesign.spacingSm,
      runSpacing: AppDesign.spacingSm,
      children: [
        chip('All', audit.total, null),
        for (final (status, count) in [
          (CoreStatus.failed, audit.failed),
          (CoreStatus.pending, audit.pending),
          (CoreStatus.cleared, audit.cleared),
        ])
          if (count > 0 || _only == status) chip(_look(status).$3, count, status),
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
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    ),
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

  Widget _semesterCard(String semester, List<CoreRequirement> reqs) {
    final text = Theme.of(context).textTheme;
    final cleared = reqs.where((r) => r.status == CoreStatus.cleared).length;
    final done = _look(CoreStatus.cleared).$2;
    return TabulrSurface(
      padding: const EdgeInsets.all(AppDesign.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Semester $semester',
                  style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                '$cleared/${reqs.length}',
                style: AppDesign.tabular(
                  text.labelMedium!.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDesign.spacingSm),
          ClipRRect(
            borderRadius: AppDesign.chipBorderRadius(context),
            child: LinearProgressIndicator(
              value: reqs.isEmpty ? 0 : cleared / reqs.length,
              minHeight: 5,
              backgroundColor: done.withValues(alpha: 0.15),
              color: done,
            ),
          ),
          const SizedBox(height: AppDesign.spacingSm),
          for (final r in reqs)
            if (_only == null || r.status == _only) _requirement(r),
        ],
      ),
    );
  }

  Widget _requirement(CoreRequirement r) {
    final (icon, color, word) = _look(r.status);
    // A cleared choice names the course taken; an open one lists them all.
    final codes = r.clearedBy != null ? [r.clearedBy!] : r.slot.options;
    final grade = codes
        .map(widget.record.gradeFor)
        .whereType<String>()
        .firstOrNull;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          _badge(icon, color),
          const SizedBox(width: AppDesign.spacingSm + 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, code) in codes.indexed)
                  _course(code, prefix: i > 0 ? 'or ' : ''),
              ],
            ),
          ),
          if (r.status != CoreStatus.cleared)
            IconButton(
              tooltip: 'Plan ${codes.join(" / ")}',
              icon: const Icon(Icons.playlist_add_rounded),
              onPressed: () => planFromAudit(context, r.slot),
            ),
          const SizedBox(width: AppDesign.spacingSm),
          Text(
            grade == null ? word : '$word · $grade',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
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
