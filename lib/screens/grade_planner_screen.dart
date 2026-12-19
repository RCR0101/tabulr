import 'package:flutter/material.dart';
import '../models/cgpa_data.dart';
import '../models/course_type.dart';
import '../services/core/cgpa_target_solver.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/toast_service.dart';
import '../utils/design_constants.dart';
import '../models/app_theme.dart';
import '../utils/page_info_helper.dart';
import '../widgets/common/tabulr_surface.dart';
import '../utils/grade_utils.dart' as grade_utils;

class GradePlannerScreen extends StatefulWidget {
  final CGPAData cgpaData;

  const GradePlannerScreen({super.key, required this.cgpaData});

  @override
  State<GradePlannerScreen> createState() => _GradePlannerScreenState();
}

class _GradePlannerScreenState extends State<GradePlannerScreen> {
  String? _selectedSemester;
  List<CourseEntry> _rankedCourses = [];
  final TextEditingController _targetCGPAController = TextEditingController();
  List<GradeResult> _results = [];
  CgpaTargetSolution? _solution;
  bool _isCalculating = false;

  List<String> get _semestersWithCourses {
    return widget.cgpaData.semesters.entries
        .where((e) => e.value.courses.isNotEmpty)
        .map((e) => e.key)
        .toList();
  }

  /// Course codes being graded in the planned semester. Their earlier attempts,
  /// if any, are superseded (Reg 4.21), so they must not count in the prior
  /// standing the projection builds on — else a retake double-counts its credits.
  Set<String> get _plannedCodes =>
      _rankedCourses.map((c) => c.courseCode).toSet();

  /// Standing before the planned semester: one attempt per course, with the
  /// planned semester and any retaken course excluded, matching the headline CGPA.
  ({double credits, double gradePoints}) get _standing =>
      widget.cgpaData.standingBefore(
        semester: _selectedSemester,
        replacedCodes: _plannedCodes,
      );

  // CGPA as it stands before the planned semester.
  double get _currentCGPA {
    if (_selectedSemester == null) return widget.cgpaData.cgpa;
    final s = _standing;
    return s.credits > 0 ? s.gradePoints / s.credits : 0.0;
  }

  double get _priorCredits => _standing.credits;
  double get _priorGradePoints => _standing.gradePoints;

  void _onSemesterChanged(String? semester) {
    setState(() {
      _selectedSemester = semester;
      _results = [];
      _solution = null;
      if (semester != null) {
        final semesterData = widget.cgpaData.semesters[semester];
        if (semesterData != null) {
          // Only include Normal courses (not ATC)
          _rankedCourses =
              semesterData.courses
                  .where((c) => c.courseType == CourseType.normal)
                  .map((c) => c.copyWith())
                  .toList();
        }
      } else {
        _rankedCourses = [];
      }
    });
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      final item = _rankedCourses.removeAt(oldIndex);
      _rankedCourses.insert(newIndex, item);
    });
  }

  void _calculateGrades() {
    final targetText = _targetCGPAController.text.trim();
    if (targetText.isEmpty) {
      _showError('Please enter a target CGPA');
      return;
    }

    final targetCGPA = double.tryParse(targetText);
    if (targetCGPA == null || targetCGPA < 0 || targetCGPA > 10) {
      _showError('Target CGPA must be between 0 and 10');
      return;
    }

    if (_rankedCourses.isEmpty) {
      _showError('No courses to calculate grades for');
      return;
    }

    setState(() => _isCalculating = true);

    final solution = CgpaTargetSolver.solve(
      priorCredits: _priorCredits,
      priorGradePoints: _priorGradePoints,
      courses: [
        for (final c in _rankedCourses)
          (code: c.courseCode, credits: c.credits),
      ],
      targetCgpa: targetCGPA,
    );

    setState(() {
      _solution = solution;
      _results = [
        for (final o in solution.options)
          GradeResult(courseGrades: o.grades, resultingCGPA: o.resultingCgpa),
      ];
      _isCalculating = false;
    });
  }

  void _showError(String message) {
    ToastService.showError(message);
  }

  Color _getGradeColor(String grade) =>
      grade_utils.getGradeColor(grade, scheme: Theme.of(context).colorScheme);

  @override
  void dispose() {
    _targetCGPAController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveService.isMobile(context);

    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.flag_outlined,
          title: 'Grade Planner',
          subtitle: 'Plan grades to reach your target',
        ),
        actions: [
          PageInfoHelper.infoButton(context, PageInfoHelper.gradePlanner),
        ],
      ),
      body:
          _semestersWithCourses.isEmpty
              ? _buildEmptyState()
              : SingleChildScrollView(
                padding: EdgeInsets.all(isMobile ? 16 : 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1400),
                    child:
                        !isMobile && _selectedSemester != null
                            // Desktop layout - side by side
                            ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Left side - All inputs and controls
                                Expanded(
                                  flex: 3,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _buildSemesterSelector(),
                                      const SizedBox(height: 16),
                                      _buildCurrentCGPACard(),
                                      const SizedBox(height: 16),
                                      _buildCourseRankingSection(),
                                      const SizedBox(height: 16),
                                      _buildTargetInput(),
                                      const SizedBox(height: 24),
                                      _buildCalculateButton(),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 24),
                                // Right side - Results card
                                Expanded(flex: 2, child: _buildResultsCard()),
                              ],
                            )
                            // Mobile layout or no semester selected - stacked
                            : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildSemesterSelector(),
                                const SizedBox(height: 16),
                                if (_selectedSemester != null) ...[
                                  _buildCurrentCGPACard(),
                                  const SizedBox(height: 16),
                                  _buildCourseRankingSection(),
                                  const SizedBox(height: 16),
                                  _buildTargetInput(),
                                  const SizedBox(height: 24),
                                  _buildCalculateButton(),
                                  if (_results.isNotEmpty) ...[
                                    const SizedBox(height: 24),
                                    _buildResultsCard(),
                                  ],
                                ],
                              ],
                            ),
                  ),
                ),
              ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.school_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              'No Semesters with Courses',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Add courses to your semesters in the CGPA Calculator first.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSemesterSelector() {
    return TabulrSurface(
      level: TabulrSurfaceLevel.panel,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Select Semester to Plan',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            borderRadius: AppDesign.cardBorderRadius(context),
            initialValue: _selectedSemester,
            isExpanded: true,
            decoration: AppDesign.inputDecoration(
              context,
              hint: 'Choose a semester',
            ),
            hint: const Text(
              'Choose a semester',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            items:
                _semestersWithCourses.map((semester) {
                  final courseCount =
                      widget.cgpaData.semesters[semester]?.courses.length ?? 0;
                  return DropdownMenuItem(
                    value: semester,
                    child: Text(
                      '$semester ($courseCount courses)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
            onChanged: _onSemesterChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentCGPACard() {
    return TabulrSurface(
      level: TabulrSurfaceLevel.raised,
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.onPrimary.withValues(alpha: 0.2),
              borderRadius: AppDesign.cardBorderRadius(context),
            ),
            child: Icon(
              Icons.analytics_rounded,
              color: Theme.of(context).colorScheme.onPrimary,
              size: 28,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Current CGPA',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(
                      context,
                    ).colorScheme.onPrimary.withValues(alpha: 0.9),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '(excluding $_selectedSemester)',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(
                      context,
                    ).colorScheme.onPrimary.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          Text(
            _currentCGPA.toStringAsFixed(2),
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: Theme.of(context).colorScheme.onPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCourseRankingSection() {
    if (_rankedCourses.isEmpty) {
      return Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppDesign.cardBorderRadius(context),
          side: BorderSide(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: Text(
              'No Normal courses in this semester.\nATC courses are not included in CGPA.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ),
        ),
      );
    }

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: AppDesign.cardBorderRadius(context),
        side: BorderSide(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.drag_indicator_rounded,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Rank Courses by Priority',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Drag to reorder. Higher = more important for good grades.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
            const SizedBox(height: 12),
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: _rankedCourses.length,
              onReorderItem: _onReorder,
              proxyDecorator: (child, index, animation) {
                return Material(
                  elevation: 4,
                  borderRadius: AppDesign.cardBorderRadius(context),
                  child: child,
                );
              },
              itemBuilder: (context, index) {
                final course = _rankedCourses[index];
                return _buildCourseRankItem(course, index);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCourseRankItem(CourseEntry course, int index) {
    return Container(
      key: ValueKey(course.courseCode),
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.1),
        ),
      ),
      // ListTiles paint ink/background on the nearest Material; provide a
      // transparent one above the decorated box so they stay visible.
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Theme.of(context).colorScheme.primary,
                  Theme.of(context).colorScheme.primary.withValues(alpha: 0.7),
                ],
              ),
              borderRadius: AppDesign.inputBorderRadius(context),
            ),
            child: Center(
              child: Text(
                '${index + 1}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          title: Text(
            course.courseCode,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            course.courseTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.primaryContainer.withValues(alpha: 0.5),
                  borderRadius: AppDesign.inputBorderRadius(context),
                ),
                child: Text(
                  '${course.credits.toStringAsFixed(0)} ${course.isInCreditHours ? 'credit hours' : 'units'}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ReorderableDragStartListener(
                index: index,
                child: Icon(
                  Icons.drag_handle_rounded,
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTargetInput() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: AppDesign.cardBorderRadius(context),
        side: BorderSide(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Target CGPA',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _targetCGPAController,
              style: AppDesign.fieldText(context, size: 14),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: AppDesign.inputDecoration(
                context,
                hint: 'Enter target CGPA (e.g., 8.5)',
                prefixIcon: const Icon(Icons.flag_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCalculateButton() {
    return FilledButton.icon(
      onPressed:
          _isCalculating || _rankedCourses.isEmpty ? null : _calculateGrades,
      icon:
          _isCalculating
              ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Theme.of(context).colorScheme.onPrimary,
                ),
              )
              : const Icon(Icons.calculate_rounded),
      label: Text(
        _isCalculating ? 'Calculating...' : 'Find Grade Combinations',
      ),
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: AppDesign.cardBorderRadius(context),
        ),
      ),
    );
  }

  Widget _buildResultsCard() {
    final colorScheme = Theme.of(context).colorScheme;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 900),
      child: Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppDesign.cardBorderRadius(context),
          side: BorderSide(color: colorScheme.outline.withValues(alpha: 0.2)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    colorScheme.primary,
                    colorScheme.primary.withValues(alpha: 0.8),
                  ],
                ),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(
                    ThemeGeometry.of(context).cardRadius,
                  ),
                  topRight: Radius.circular(
                    ThemeGeometry.of(context).cardRadius,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.onPrimary.withValues(alpha: 0.2),
                      borderRadius: AppDesign.inputBorderRadius(context),
                    ),
                    child: Icon(
                      Icons.lightbulb_rounded,
                      color: Theme.of(context).colorScheme.onPrimary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _results.isEmpty
                          ? 'Grade Combinations'
                          : 'Top ${_results.length} Combinations',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_solution != null) _buildHeadline(context, _solution!),
            // Content
            if (_results.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.calculate_outlined,
                      size: 48,
                      color: colorScheme.outline.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No Results Yet',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: colorScheme.outline,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Enter a target CGPA and tap Calculate to see the best grade combinations.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colorScheme.outline.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _results.length,
                    itemBuilder: (context, index) {
                      return _buildResultItem(_results[index], index);
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The one number that matters most: the average grade the semester must reach
  /// (or that the target is out of reach). Shown above the combination list.
  Widget _buildHeadline(BuildContext context, CgpaTargetSolution solution) {
    final scheme = Theme.of(context).colorScheme;
    final target = _targetCGPAController.text.trim();
    final avg = solution.requiredSemesterAvg;

    final (String msg, Color color, IconData icon) =
        !solution.feasible
            ? (
              'Out of reach this semester — even straight A\'s reach only ${solution.maxAchievableCgpa.toStringAsFixed(2)}.',
              scheme.error,
              Icons.error_outline,
            )
            : avg <= 0
            ? (
              'You\'re already above $target — any passing semester holds it.',
              AppDesign.success(context),
              Icons.check_circle_outline,
            )
            : (
              'Average ${avg.toStringAsFixed(2)} across these courses to reach $target.',
              scheme.secondary,
              Icons.flag_outlined,
            );

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              msg,
              style: TextStyle(
                color: scheme.onSurface,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultItem(GradeResult result, int index) {
    final targetCGPA = double.tryParse(_targetCGPAController.text.trim()) ?? 0;
    // Round to 4 decimal places for comparison to avoid floating point precision issues
    final roundedResultCGPA = (result.resultingCGPA * 10000).round() / 10000;
    final roundedTargetCGPA = (targetCGPA * 10000).round() / 10000;
    final isTargetAchieved = roundedResultCGPA >= roundedTargetCGPA;
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: AppDesign.cardBorderRadius(context),
        side: BorderSide(
          color:
              isTargetAchieved
                  ? AppDesign.success(context).withValues(alpha: 0.5)
                  : colorScheme.outline.withValues(alpha: 0.2),
          width: isTargetAchieved ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: AppDesign.inputBorderRadius(context),
                  ),
                  child: Text(
                    '#${index + 1}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const Spacer(),
                if (isTargetAchieved)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppDesign.success(context).withValues(alpha: 0.1),
                      borderRadius: AppDesign.inputBorderRadius(context),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle,
                          color: AppDesign.success(context),
                          size: 16,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Target Achieved',
                          style: TextStyle(
                            color: AppDesign.success(context),
                            fontWeight: FontWeight.w500,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'CGPA',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.outline,
                      ),
                    ),
                    Text(
                      result.resultingCGPA.toStringAsFixed(4),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color:
                            isTargetAchieved
                                ? AppDesign.success(context)
                                : colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children:
                  _rankedCourses.map((course) {
                    final grade = result.courseGrades[course.courseCode] ?? '?';
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _getGradeColor(grade).withValues(alpha: 0.15),
                        borderRadius: AppDesign.inputBorderRadius(context),
                        border: Border.all(
                          color: _getGradeColor(grade).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            course.courseCode,
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurface.withValues(
                                alpha: 0.8,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _getGradeColor(grade),
                              borderRadius: AppDesign.buttonBorderRadius(
                                context,
                              ),
                            ),
                            child: Text(
                              grade,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class GradeResult {
  final Map<String, String> courseGrades;
  final double resultingCGPA;

  GradeResult({required this.courseGrades, required this.resultingCGPA});
}
