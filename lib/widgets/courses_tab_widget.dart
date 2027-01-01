import 'package:flutter/material.dart';
import '../models/academic_record.dart';
import '../models/course.dart';
import '../models/credit_mix.dart';
import '../models/timetable.dart';
import 'course_list_widget.dart';
import 'exam_dates_widget.dart';
import '../utils/design_constants.dart';
import 'common/app_tab_bar.dart';

class CoursesTabWidget extends StatefulWidget {
  final List<Course> courses;
  final List<SelectedSection> selectedSections;
  final Function(String, String, bool) onSectionToggle;
  /// Projects on a timetable saved before they were added as courses.
  final int projectCount;
  final ValueChanged<int> onProjectCountChanged;

  /// Marks courses the student has already cleared.
  final AcademicRecord record;

  /// Every course, whatever [courses] is narrowed to by a search: what is on the
  /// timetable still counts, and is still listed under My Plan.
  final List<Course> allCourses;

  /// The editor's "allow section clashes" bypass — forwarded so a conflicting
  /// section's Add button stays tappable.
  final bool allowSectionClash;

  /// Hours the student wants free; see [CourseListWidget.avoid].
  final Set<String> avoid;

  /// What this timetable counts in, so a course offered both ways is shown and
  /// added on the same basis as the timetable holding it.
  final CreditBasis creditBasis;

  /// Drops every course counted in one basis — the way out of a mixed
  /// timetable.
  final void Function(CreditBasis basis)? onRemoveBasis;

  /// Takes every course off. Null where it is offered elsewhere.
  final VoidCallback? onClear;

  /// Optional shortcut offered when the timetable exceeds its semester cap.
  final VoidCallback? onTrimToFit;

  const CoursesTabWidget({
    super.key,
    required this.courses,
    List<Course>? allCourses,
    required this.selectedSections,
    required this.onSectionToggle,
    required this.projectCount,
    required this.onProjectCountChanged,
    this.record = AcademicRecord.empty,
    this.allowSectionClash = false,
    this.avoid = const {},
    this.creditBasis = CreditBasis.units,
    this.onRemoveBasis,
    this.onClear,
    this.onTrimToFit,
    this.whenEmpty,
    this.query = '',
    this.isHidden = false,
  }) : allCourses = allCourses ?? courses;

  /// Behind the filters, whose button then shows what they found.
  final bool isHidden;

  /// As [CourseListWidget.query], for the Catalog tab.
  final String query;

  /// As [CourseListWidget.whenEmpty], for the Catalog tab.
  final ({String title, String detail, String? action, VoidCallback? onAction})? whenEmpty;

  @override
  State<CoursesTabWidget> createState() => _CoursesTabWidgetState();
}

class _CoursesTabWidgetState extends State<CoursesTabWidget>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _showExamSchedule = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void didUpdateWidget(CoursesTabWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isHidden && !widget.isHidden) _tabController.index = 0;
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// The warning that a timetable mixes units and credit hours, offering to
  /// drop either side.
  Widget _buildMixWarning(CreditMix mix) {
    final scheme = Theme.of(context).colorScheme;
    final unitCount = mix.coursesFor(CreditBasis.units).length;
    final hourCount = mix.coursesFor(CreditBasis.hours).length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        border: Border(
          bottom: BorderSide(color: scheme.error.withValues(alpha: 0.4)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.report_problem_outlined,
                size: 16,
                color: scheme.onErrorContainer,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'This timetable mixes units and credit hours',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scheme.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            "If you joined in 2026 or later you register in credit hours. Everyone else uses units. You can only use one, so remove the courses that aren't yours.",
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: scheme.onErrorContainer.withValues(alpha: 0.9),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _removeButton('$unitCount in units', CreditBasis.units, scheme),
              _removeButton(
                '$hourCount in credit hours',
                CreditBasis.hours,
                scheme,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _removeButton(String what, CreditBasis basis, ColorScheme scheme) {
    return OutlinedButton.icon(
      onPressed:
          widget.onRemoveBasis == null
              ? null
              : () => widget.onRemoveBasis!(basis),
      icon: const Icon(Icons.delete_outline, size: 15),
      label: Text('Remove $what', style: const TextStyle(fontSize: 12)),
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.onErrorContainer,
        side: BorderSide(color: scheme.onErrorContainer.withValues(alpha: 0.5)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        minimumSize: const Size(0, 32),
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  Widget _buildStickyCreditsBar(CreditMix mix) {
    final selectedCoursesCodes =
        widget.selectedSections.map((s) => s.courseCode).toSet();
    // The two bases are kept apart because they are different quantities —
    // adding them would report a number that matches no rule the registrar has.
    final courseCredits = mix.amountFor(CreditBasis.units);
    final creditHours = mix.amountFor(CreditBasis.hours);

    final scheme = Theme.of(context).colorScheme;
    final inHours = widget.creditBasis == CreditBasis.hours;

    // Older timetables count projects instead of listing them: 3 units each,
    // with no hours figure.
    final projectCredits = widget.projectCount * 3;
    // Measured on this timetable's own basis against that basis's ceiling.
    // Reading units off an hours timetable gives 0, which never trips the cap.
    final total = inHours ? creditHours : courseCredits + projectCredits;
    final cap = capFor(widget.creditBasis);
    final isOver = total > cap;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedContainer(
      duration: reduceMotion ? Duration.zero : AppDesign.motionFast,
      curve: AppDesign.curveStandard,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color:
            isOver
                ? scheme.errorContainer
                : scheme.primaryContainer.withValues(
                  alpha: AppDesign.opacityLow,
                ),
        border: Border(
          bottom: BorderSide(
            color: scheme.outline.withValues(alpha: AppDesign.opacityLow),
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Icon(
                  Icons.school,
                  size: 16,
                  color: isOver ? scheme.error : scheme.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text:
                              '${total % 1 == 0 ? total.toInt() : total.toStringAsFixed(1)}'
                              '/${cap.toInt()} ${widget.creditBasis.label}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: isOver ? scheme.error : scheme.primary,
                          ),
                        ),
                        // Only when the timetable is not already reporting in
                        // hours. The quantities stay visibly separate.
                        if (!inHours && creditHours > 0)
                          TextSpan(
                            text:
                                '  + ${creditHours % 1 == 0 ? creditHours.toInt() : creditHours.toStringAsFixed(1)} credit hours',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: scheme.tertiary,
                            ),
                          ),
                        if (selectedCoursesCodes.isNotEmpty)
                          TextSpan(
                            text:
                                '  (${selectedCoursesCodes.length} course${selectedCoursesCodes.length != 1 ? 's' : ''})',
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          if (isOver && widget.onTrimToFit != null) ...[
            const SizedBox(width: 6),
            ActionChip(
              visualDensity: VisualDensity.compact,
              backgroundColor: scheme.error.withValues(alpha: 0.12),
              side: BorderSide(color: scheme.error.withValues(alpha: 0.35)),
              avatar: Icon(
                Icons.content_cut_rounded,
                size: 13,
                color: scheme.error,
              ),
              label: Text(
                'Trim to Fit',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: scheme.error,
                ),
              ),
              onPressed: widget.onTrimToFit,
            ),
          ],
          // Only on timetables saved while projects were a bare count.
          if (!inHours && widget.projectCount > 0)
            InputChip(
              visualDensity: VisualDensity.compact,
              label: Text(
                '${widget.projectCount} older '
                'project${widget.projectCount == 1 ? '' : 's'} · $projectCredits',
                style: const TextStyle(fontSize: 11),
              ),
              tooltip: 'Remove these and add the project from the catalog instead',
              deleteButtonTooltipMessage: 'Remove',
              onDeleted: () => widget.onProjectCountChanged(0),
            ),
        ],
      ),
    );
  }

  Widget _buildPlanPanel() {
    final scheme = Theme.of(context).colorScheme;
    final selectedCount =
        widget.selectedSections.map((s) => s.courseCode).toSet().length;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          decoration: BoxDecoration(
            color: scheme.surface,
            border: Border(
              bottom: BorderSide(color: scheme.outline.withValues(alpha: 0.12)),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _showExamSchedule
                      ? 'Exam schedule'
                      : '$selectedCount selected course${selectedCount == 1 ? '' : 's'}',
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (widget.onClear != null && selectedCount > 0 && !_showExamSchedule)
                TextButton.icon(
                  onPressed: widget.onClear,
                  icon: const Icon(Icons.clear_all_rounded, size: 17),
                  label: const Text('Clear all'),
                  style: TextButton.styleFrom(
                    textStyle: Theme.of(context).textTheme.labelMedium,
                    foregroundColor: scheme.error,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              TextButton.icon(
                onPressed:
                    selectedCount == 0
                        ? null
                        : () => setState(
                          () => _showExamSchedule = !_showExamSchedule,
                        ),
                icon: Icon(
                  _showExamSchedule
                      ? Icons.arrow_back_rounded
                      : Icons.event_outlined,
                  size: 17,
                ),
                label: Text(
                  _showExamSchedule ? 'Courses' : 'Exams',
                  style: const TextStyle(fontSize: 12),
                ),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child:
                _showExamSchedule
                    ? Padding(
                      key: const ValueKey('plan-exams'),
                      padding: const EdgeInsets.all(8),
                      child: ExamDatesWidget(
                        selectedSections: widget.selectedSections,
                        courses: widget.allCourses,
                      ),
                    )
                    : CourseListWidget(
                      key: const ValueKey('plan-courses'),
                      courses: widget.allCourses,
                      selectedSections: widget.selectedSections,
                      onSectionToggle: widget.onSectionToggle,
                      showOnlySelected: true,
                      allowSectionClash: widget.allowSectionClash,
                      creditBasis: widget.creditBasis,
                    ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final mix = CreditMix.of(widget.selectedSections, widget.allCourses);
    final selectedCount =
        widget.selectedSections.map((s) => s.courseCode).toSet().length;

    return Column(
      children: [
        if (mix.isMixed) _buildMixWarning(mix),
        _buildStickyCreditsBar(mix),
        AppTabBar(
          controller: _tabController,
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
          tabs: [
            Tab(text: 'Catalog  ${widget.courses.length}'),
            Tab(text: 'My Plan  $selectedCount'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              CourseListWidget(
                query: widget.query,
                courses: widget.courses,
                catalog: widget.allCourses,
                whenEmpty: widget.whenEmpty,
                selectedSections: widget.selectedSections,
                onSectionToggle: widget.onSectionToggle,
                record: widget.record,
                showOnlySelected: false,
                allowSectionClash: widget.allowSectionClash,
                avoid: widget.avoid,
                creditBasis: widget.creditBasis,
              ),
              _buildPlanPanel(),
            ],
          ),
        ),
      ],
    );
  }
}
