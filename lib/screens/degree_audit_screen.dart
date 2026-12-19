import 'package:flutter/material.dart';
import '../models/academic_record.dart';
import '../repositories/prerequisites_repository.dart';
import '../services/core/bottleneck_analyzer.dart';
import '../services/core/degree_auditor.dart';
import '../services/data/academic_record_service.dart';
import '../services/data/branch_structure_service.dart';
import '../services/data/course_history_service.dart';
import '../services/data/courses_master_service.dart';
import '../services/data/profile_service.dart';
import '../services/data/student_batch.dart';
import '../utils/course_code.dart';
import '../utils/design_constants.dart';
import '../utils/page_info_helper.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/tabulr_surface.dart';

/// P1 graduation audit: the student's transcript diffed against their degree's
/// core requirements, plus how many electives they've already cleared. See
/// [DegreeAuditor] for the scope (core-backed; no invented elective targets).
class DegreeAuditScreen extends StatefulWidget {
  const DegreeAuditScreen({super.key});

  @override
  State<DegreeAuditScreen> createState() => _DegreeAuditScreenState();
}

class _DegreeAuditScreenState extends State<DegreeAuditScreen> {
  bool _loading = true;
  String? _branch; // resolved primary branch, for the "set your branch" prompt

  /// The 2026 batch's charts stop at first year until departments publish more.
  bool _laterYearsPending = false;
  DegreeAudit? _audit;
  BottleneckReport? _report;
  AcademicRecord _record = AcademicRecord.empty;

  /// Course names by normalised code. The rows fall back to codes alone.
  Map<String, String> _titles = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final profile = await ProfileService().load();
    final primary = profile.primaryBranch;
    if (primary == null || primary.isEmpty) {
      setState(() {
        _loading = false;
        _branch = null;
      });
      return;
    }

    final record = await AcademicRecordService().load();
    final service = BranchStructureService();
    final cdcs = await service.coreSlotsBySemester(
      primary,
      secondaryBranch: profile.secondaryBranch,
    );
    final dels = <String>{...await service.getDELs(primary)};
    final huels = <String>{...await service.getHUELs(primary)};
    if (profile.secondaryBranch != null &&
        profile.secondaryBranch!.isNotEmpty) {
      dels.addAll(await service.getDELs(profile.secondaryBranch!));
      huels.addAll(await service.getHUELs(profile.secondaryBranch!));
    }

    final audit = DegreeAuditor.audit(
      cdcsBySemester: cdcs,
      record: record,
      dels: dels,
      huels: huels,
    );
    final report = await _analyzeBottlenecks(audit);
    final titles = await _loadTitles();

    if (!mounted) return;
    setState(() {
      _loading = false;
      _branch = primary;
      _record = record;
      _titles = titles;
      _laterYearsPending =
          (currentStudentBatch() ?? 0) >= 2026 &&
          cdcs.entries.every((e) => e.key.startsWith('1-') || e.value.isEmpty);
      _audit = audit;
      _report = report;
    });
  }

  Future<Map<String, String>> _loadTitles() async {
    try {
      final master = CoursesMasterService();
      await master.loadForCampus();
      return {
        for (final c in master.allCourses)
          normalizeCourseCode(c.courseCode): c.title,
      };
    } catch (_) {
      return const {};
    }
  }

  /// P2: which remaining cores gate the rest and run in only one semester, plus
  /// the longest prereq chain still ahead. Best-effort — if the history or
  /// prereq data can't load, the audit above still renders.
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
    if (_branch == null) {
      return const Center(
        child: EmptyStateWidget(
          icon: Icons.badge_outlined,
          title: 'Set your branch first',
          subtitle: 'Add it under Profile, and your degree audit shows up here.',
        ),
      );
    }
    final audit = _audit;
    if (audit == null || audit.total == 0) {
      return const Center(
        child: EmptyStateWidget(
          icon: Icons.school_outlined,
          title: 'No core courses on file',
          subtitle: 'Your branch has no core-course data yet.',
        ),
      );
    }
    return DegreeAuditView(
      audit: audit,
      record: _record,
      titles: _titles,
      report: _report,
      laterYearsPending: _laterYearsPending,
    );
  }
}

/// The audit itself, given everything it shows.
class DegreeAuditView extends StatefulWidget {
  const DegreeAuditView({
    super.key,
    required this.audit,
    required this.record,
    this.titles = const {},
    this.report,
    this.laterYearsPending = false,
  });

  final DegreeAudit audit;
  final AcademicRecord record;

  /// Keyed by [normalizeCourseCode].
  final Map<String, String> titles;
  final BottleneckReport? report;
  final bool laterYearsPending;

  @override
  State<DegreeAuditView> createState() => _DegreeAuditViewState();
}

class _DegreeAuditViewState extends State<DegreeAuditView> {
  /// Null shows every course.
  CoreStatus? _only;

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
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Padding(
            padding: const EdgeInsets.all(AppDesign.spacingMd),
            child: LayoutBuilder(
              builder: (context, box) {
                final columns = box.maxWidth >= 720 ? 2 : 1;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: _gap,
                  children: [
                    _overview(wide: columns == 2),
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
                      'Core (CDC) courses only. The branch data has no elective '
                      'or total-credit requirement, so electives are counted but '
                      'not marked as remaining.',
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
    final (_, done, _) = _look(CoreStatus.cleared);
    final left = audit.total - audit.cleared;

    final progress = Row(
      mainAxisSize: wide ? MainAxisSize.min : MainAxisSize.max,
      children: [
        SizedBox.square(
          dimension: 92,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CircularProgressIndicator(
                value: audit.fractionCleared,
                strokeWidth: 9,
                strokeCap: StrokeCap.round,
                backgroundColor: done.withValues(alpha: 0.15),
                color: done,
              ),
              Center(
                child: Text(
                  '${(audit.fractionCleared * 100).floor()}%',
                  style: AppDesign.tabular(
                    text.titleLarge!.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppDesign.spacingLg),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${audit.cleared} of ${audit.total} core courses cleared',
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppDesign.spacingXs),
              Text(
                audit.coreComplete ? 'All your core courses are done.' : '$left left',
                style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
    final stats = IntrinsicHeight(child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppDesign.spacingSm,
      children: [
        _stat('To retake', audit.failed, _look(CoreStatus.failed).$2),
        _stat('Discipline electives', audit.clearedDels, scheme.primary),
        _stat('Humanities electives', audit.clearedHuels, scheme.tertiary),
      ],
    ));

    return TabulrSurface(
      padding: const EdgeInsets.all(AppDesign.spacingLg),
      child: wide
          ? Row(
              children: [
                Expanded(flex: 5, child: progress),
                const SizedBox(width: AppDesign.spacingLg),
                Expanded(flex: 6, child: stats),
              ],
            )
          : Column(
              children: [
                progress,
                const SizedBox(height: AppDesign.spacingLg),
                stats,
              ],
            ),
    );
  }

  Widget _stat(String label, int count, Color color) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Container(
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
              style: text.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filters() {
    final audit = widget.audit;
    Widget chip(String label, int count, CoreStatus? status) => ChoiceChip(
      showCheckmark: false,
      label: Text('$label · $count'),
      selected: _only == status,
      onSelected: (_) => setState(() => _only = status),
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
