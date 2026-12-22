import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../models/cgpa_data.dart';
import '../models/course_type.dart';
import '../services/core/cgpa_target_solver.dart';
import '../utils/design_constants.dart';
import '../utils/grade_utils.dart' as grade_utils;
import '../utils/page_info_helper.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/tabulr_surface.dart';

/// Works back from a target CGPA to the grades one semester has to produce.
///
/// Opens on the semester still waiting for grades with an answer already on
/// screen; the target, the order and any fixed grade redraw it as they change.
class GradePlannerScreen extends StatefulWidget {
  final CGPAData cgpaData;

  const GradePlannerScreen({super.key, required this.cgpaData});

  @override
  State<GradePlannerScreen> createState() => _GradePlannerScreenState();
}

class _GradePlannerScreenState extends State<GradePlannerScreen> {
  String? _semester;

  /// Courses being planned, the one the student is surest of first.
  List<CourseEntry> _courses = [];

  /// Grades the plan has to work around: already out, or chosen by the student.
  final Map<String, String> _fixed = {};
  double _target = 0;
  int _option = 0;
  late CgpaTargetSolution _solution;

  late final List<MapEntry<String, SemesterData>> _semesters = [
    for (final e in widget.cgpaData.orderedSemesters)
      if (_plannable(e.value).isNotEmpty) e,
  ];

  /// Withdrawn, cancelled and not-cleared courses never reach the CGPA, so
  /// there is no grade to plan for them.
  static List<CourseEntry> _plannable(SemesterData semester) => [
    for (final c in semester.courses)
      if (c.courseType == CourseType.normal &&
          !const {'NC', 'W', 'RC'}.contains(c.grade))
        c,
  ];

  static bool _awaiting(CourseEntry c) =>
      !GradeConstants.isLetterGrade(c.grade);

  @override
  void initState() {
    super.initState();
    if (_semesters.isEmpty) return;
    final open = _semesters.firstWhere(
      (e) => _plannable(e.value).any(_awaiting),
      orElse: () => _semesters.last,
    );
    _load(open.key);
  }

  void _load(String semester) {
    _semester = semester;
    _courses = _plannable(widget.cgpaData.semesters[semester]!);
    _fixed.clear();
    // Some grades out: plan the rest around them. All out: every one is open,
    // since "what would it have taken" is the only question left to ask.
    if (_courses.any(_awaiting)) {
      for (final c in _courses) {
        if (!_awaiting(c)) _fixed[c.courseCode] = c.grade!;
      }
    }
    final now = _standing;
    final cgpa = now.credits > 0 ? now.gradePoints / now.credits : 7.9;
    _target = (cgpa * 10).floor() / 10 + 0.1;
    _solve();
  }

  /// Everything outside this semester. Courses being retaken here are left out:
  /// the new grade replaces the old one (Reg 4.21).
  ({double credits, double gradePoints}) get _standing =>
      widget.cgpaData.standingBefore(
        semester: _semester,
        replacedCodes: {for (final c in _courses) c.courseCode},
      );

  List<CourseEntry> get _open => [
    for (final c in _courses)
      if (!_fixed.containsKey(c.courseCode)) c,
  ];

  /// The CGPA if every open course got [points].
  double _cgpaAt(double points) {
    var (:credits, :gradePoints) = _standing;
    for (final c in _courses) {
      final fixed = _fixed[c.courseCode];
      credits += c.credits;
      gradePoints +=
          c.credits * (fixed == null ? points : GradeConstants.pointsFor(fixed));
    }
    return credits > 0 ? gradePoints / credits : 0;
  }

  /// What this semester can still produce, rounded inwards to the two decimals
  /// a CGPA is quoted in, so both ends of the slider can really be reached.
  double get _lowest =>
      (_cgpaAt(GradeConstants.points.last) * 100 - 1e-6).ceil() / 100;
  double get _highest =>
      (_cgpaAt(GradeConstants.points.first) * 100 + 1e-6).floor() / 100;

  void _solve() {
    _target = _highest > _lowest ? _target.clamp(_lowest, _highest) : _highest;
    _option = 0;
    final standing = _standing;
    var credits = standing.credits, points = standing.gradePoints;
    for (final c in _courses) {
      final fixed = _fixed[c.courseCode];
      if (fixed == null) continue;
      credits += c.credits;
      points += c.credits * GradeConstants.pointsFor(fixed);
    }
    _solution = CgpaTargetSolver.solve(
      priorCredits: credits,
      priorGradePoints: points,
      courses: [
        for (final c in _open) (code: c.courseCode, credits: c.credits),
      ],
      targetCgpa: _target,
    );
  }

  String _gradeOf(CourseEntry c) =>
      _fixed[c.courseCode] ??
      _solution.options[_option].grades[c.courseCode] ??
      '–';

  Color _gradeColor(String grade) =>
      grade_utils.getGradeColor(grade, scheme: Theme.of(context).colorScheme);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.flag_outlined,
          title: 'Grade Planner',
          subtitle: 'The grades it takes to reach your target',
        ),
        actions: [
          PageInfoHelper.infoButton(context, PageInfoHelper.gradePlanner),
        ],
      ),
      body:
          _semesters.isEmpty
              ? const EmptyStateWidget(
                icon: Icons.school_outlined,
                title: 'No courses to plan yet',
                subtitle:
                    'Add this semester\'s courses in the CGPA calculator, then come back.',
              )
              : LayoutBuilder(
                builder: (context, box) {
                  final wide = box.maxWidth >= 900;
                  final courses = _buildCourses();
                  final options = _buildOptions();
                  return SingleChildScrollView(
                    padding: EdgeInsets.all(wide ? 24 : 16),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1200),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildTarget(),
                            const SizedBox(height: 16),
                            if (wide)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 3, child: courses),
                                  const SizedBox(width: 16),
                                  Expanded(flex: 2, child: options),
                                ],
                              )
                            else ...[
                              courses,
                              const SizedBox(height: 16),
                              options,
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
    );
  }

  Widget _buildTarget() {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final standing = _standing;
    final open = _open;
    final low = _lowest, high = _highest;
    final adjustable = open.isNotEmpty && high > low;

    final String verdict;
    if (open.isEmpty) {
      verdict = 'Every grade is fixed, so this is where you would land.';
    } else {
      final average = _solution.requiredSemesterAvg;
      final courses =
          open.length == 1 ? 'your open course' : 'your ${open.length} open courses';
      verdict =
          average <= GradeConstants.points.last
              ? 'Any pass in $courses gets you there.'
              : 'Average ${average.toStringAsFixed(2)} grade points across $courses.';
    }

    return TabulrSurface(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 24,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _semester,
                  borderRadius: AppDesign.cardBorderRadius(context),
                  style: theme.textTheme.titleMedium,
                  items: [
                    for (final e in _semesters)
                      DropdownMenuItem(value: e.key, child: Text(e.key)),
                  ],
                  onChanged: (s) => setState(() => _load(s!)),
                ),
              ),
              Text(
                standing.credits > 0
                    ? 'CGPA without it: ${(standing.gradePoints / standing.credits).toStringAsFixed(2)}'
                    : 'Your first graded semester',
                style: muted,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(adjustable ? 'Target CGPA' : 'CGPA', style: muted),
          Text(
            _target.toStringAsFixed(2),
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Text(verdict, style: theme.textTheme.bodyLarge),
          if (adjustable) ...[
            const SizedBox(height: 8),
            Slider(
              value: _target.clamp(low, high),
              min: low,
              max: high,
              divisions: ((high - low) * 100).round(),
              label: _target.toStringAsFixed(2),
              semanticFormatterCallback:
                  (v) => 'Target CGPA ${v.toStringAsFixed(2)}',
              onChanged: (v) {
                final next = (v * 100).round() / 100;
                if (next == _target) return;
                setState(() {
                  _target = next;
                  _solve();
                });
              },
            ),
            Row(
              children: [
                Expanded(
                  child: Text('${low.toStringAsFixed(2)} with all E', style: muted),
                ),
                Text('${high.toStringAsFixed(2)} with all A', style: muted),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCourses() {
    final theme = Theme.of(context);
    return TabulrSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(
            'Grades you need',
            'Drag the courses you are surest of to the top: they get the higher '
                'grades. Tap a grade to fix it.',
          ),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: _courses.length,
            onReorderItem:
                (from, to) => setState(() {
                  _courses.insert(to, _courses.removeAt(from));
                  _solve();
                }),
            itemBuilder: (context, i) {
              final c = _courses[i];
              return Material(
                key: ValueKey('${c.courseCode}|${identityHashCode(c)}'),
                color: Colors.transparent,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 16, 6),
                  child: Row(
                    children: [
                      ReorderableDragStartListener(
                        index: i,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Icon(
                            Icons.drag_indicator_rounded,
                            semanticLabel: 'Drag ${c.courseCode} to reorder',
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.courseCode, style: theme.textTheme.titleSmall),
                            Text(
                              '${c.courseTitle} · ${c.credits.toStringAsFixed(0)} '
                              '${c.isInCreditHours ? 'credit hours' : 'units'}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      _buildGradeButton(c),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _buildGradeButton(CourseEntry c) {
    final scheme = Theme.of(context).colorScheme;
    final fixed = _fixed.containsKey(c.courseCode);
    final grade = _gradeOf(c);
    return PopupMenuButton<String>(
      tooltip: fixed ? 'Fixed at $grade' : 'Fix the ${c.courseCode} grade',
      onSelected:
          (g) => setState(() {
            g.isEmpty ? _fixed.remove(c.courseCode) : _fixed[c.courseCode] = g;
            _solve();
          }),
      itemBuilder:
          (context) => [
            if (fixed)
              const PopupMenuItem(value: '', child: Text('Let the planner decide')),
            for (final g in GradeConstants.normal)
              PopupMenuItem(
                value: g,
                child: Text('$g · ${GradeConstants.pointsFor(g).toInt()} points'),
              ),
          ],
      child: Container(
        constraints: const BoxConstraints(minWidth: 72, minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: _gradeColor(grade).withValues(alpha: 0.12),
          borderRadius: AppDesign.inputBorderRadius(context),
          border: Border.all(
            color: fixed ? scheme.onSurface : _gradeColor(grade),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              grade,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              fixed ? Icons.lock_outline : Icons.arrow_drop_down,
              size: fixed ? 15 : 20,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptions() {
    final theme = Theme.of(context);
    final open = _open;
    final options = _solution.options;
    if (open.isEmpty) return const SizedBox.shrink();
    return TabulrSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(
            options.length == 1 ? 'The only way there' : 'Ways to get there',
            'Easiest first. Pick one to see it against your courses.',
          ),
          for (final (i, o) in options.indexed)
            ListTile(
              selected: i == _option,
              selectedTileColor: theme.colorScheme.primary.withValues(alpha: 0.08),
              onTap: () => setState(() => _option = i),
              leading: Icon(
                i == _option
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 20,
              ),
              title: Text(
                [for (final c in open) o.grades[c.courseCode]].join('  '),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: Text(
                o.resultingCgpa.toStringAsFixed(2),
                style: theme.textTheme.bodyMedium,
              ),
            ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _heading(String title, String subtitle) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
