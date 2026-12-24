import 'package:flutter/material.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import '../services/ui/secure_logger.dart';
import '../models/course.dart';
import '../utils/course_utils.dart';
import '../models/timetable_constraints.dart';
import '../services/core/timetable_generator.dart';
import '../services/core/timetable_generator_controller.dart';
import '../services/core/timetable_ranker.dart';
import '../services/core/clash_detector.dart';
import '../services/ui/toast_service.dart';
import '../services/ui/responsive_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/auto_load_cdc_service.dart';
import '../services/data/academic_record_service.dart';
import '../repositories/prerequisites_repository.dart';
import '../models/academic_record.dart';
import '../models/prerequisite.dart';
import '../models/prerequisite_status.dart';
import 'auto_load_cdc_dialog.dart';
import 'credit_basis_notice.dart';
import '../models/timetable.dart' as tt_model;
import '../screens/timetable_comparison_screen.dart';
import '../utils/page_transitions.dart';
import '../utils/design_constants.dart';
import 'common/app_tab_bar.dart';
import 'common/app_dialog.dart';
import 'common/app_button.dart';
import 'generated_timetable_card.dart';
import 'generator/constraints_panel.dart';
import 'generator/generator_results_views.dart';
import 'generator/ranking_importance_panel.dart';

import '../models/app_theme.dart';
class TimetableGeneratorWidget extends StatefulWidget {
  final List<Course> availableCourses;
  final Function(GeneratedTimetable) onTimetableSelected;

  /// Electives the student saved, offered as optional courses in one tap.
  final Set<String> shortlist;

  /// Courses in the timetable this was opened from.
  final Set<String> currentCourses;
  final CreditBasis creditBasis;

  const TimetableGeneratorWidget({
    super.key,
    required this.availableCourses,
    required this.onTimetableSelected,
    this.shortlist = const {},
    this.currentCourses = const {},
    this.creditBasis = CreditBasis.units,
  });

  @override
  State<TimetableGeneratorWidget> createState() => _TimetableGeneratorWidgetState();
}

class _TimetableGeneratorWidgetState extends State<TimetableGeneratorWidget>
    with SingleTickerProviderStateMixin {
  final TimetableGeneratorController _ctrl = TimetableGeneratorController();
  final ValueNotifier<bool> _isAutoLoadingCDCs = ValueNotifier(false);

  /// Which results are picked for comparison. A ValueNotifier, so ticking one
  /// doesn't rebuild the form.
  final ValueNotifier<Set<int>> _compareSelection = ValueNotifier(const {});
  TabController? _tabController;
  final _mandatorySearch = TextEditingController();
  final _optionalSearch = TextEditingController();

  // For the prerequisite warning, which stays quiet if either is missing.
  AcademicRecord _record = AcademicRecord.empty;
  final Map<String, CoursePrerequisites> _prereqByCode = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    if (widget.creditBasis != _ctrl.creditBasis) {
      _ctrl.setCreditBasis(widget.creditBasis);
    }
    _loadPrereqData();
  }

  Future<void> _loadPrereqData() async {
    try {
      final record = await AcademicRecordService().load();
      // No CGPA record means every verdict is "unknown", so there's nothing to
      // warn about — skip the prereq fetch entirely.
      if (!record.isNotEmpty) return;
      final withPrereqs = await PrerequisitesRepository().getCoursesWithPrerequisites();
      if (!mounted) return;
      setState(() {
        _record = record;
        for (final c in withPrereqs) {
          _prereqByCode[c.courseCode] = c;
        }
      });
    } catch (_) {
      // Prereq warnings are advisory; a load failure must not break generation.
    }
  }

  @override
  void dispose() {
    _tabController?.dispose();
    _mandatorySearch.dispose();
    _optionalSearch.dispose();
    _compareSelection.dispose();
    _isAutoLoadingCDCs.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  /// Rebuilds a panel only when its slice of the controller changes.
  Widget _watch(Listenable slice, Widget Function() build) =>
      ListenableBuilder(listenable: slice, builder: (_, __) => build());

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveService.isMobile(context) || ResponsiveService.isTablet(context);

    if (isMobile) {
      return Column(
          children: [
            AppTabBar(
              controller: _tabController,
              tabs: const [Tab(text: 'Choices'), Tab(text: 'Results')],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Configuration Tab
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: _form(),
                  ),
                  // Results Tab
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: _watch(_ctrl.results, _buildResultsPanel),
                  ),
                ],
              ),
            ),
          ],
        );
    }

    // Desktop layout
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 1,
          child: _form(),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 2,
          child: _watch(_ctrl.results, _buildResultsPanel),
        ),
      ],
    );
  }

  Widget _form() => Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                children: [
                  _watch(_ctrl.courses, _buildConfigurationPanel),
                  const SizedBox(height: 16),
                  // Courses too: the instructor lists come from them.
                  _watch(
                    Listenable.merge([_ctrl.courses, _ctrl.constraints]),
                    _buildConstraintsPanel,
                  ),
                ],
              ),
            ),
          ),
          _watch(
            Listenable.merge([_ctrl.courses, _ctrl.results]),
            () => GenerateButton(
              enabled: _ctrl.mandatoryCourses.isNotEmpty,
              isGenerating: _ctrl.isGenerating,
              onGenerate: _generateTimetables,
            ),
          ),
        ],
      );

  Widget _buildConfigurationPanel() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(ThemeGeometry.of(context).cardRadius),
                  topRight: Radius.circular(ThemeGeometry.of(context).cardRadius),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.menu_book_outlined,
                    color: Theme.of(context).colorScheme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Your courses',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildCourseSelection(),
                  _buildPrereqWarning(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConstraintsPanel() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      // A transparent Material, or the card's colour hides the checkboxes' ink.
      child: Material(
        type: MaterialType.transparency,
        borderRadius: AppDesign.cardBorderRadius(context),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(ThemeGeometry.of(context).cardRadius),
                topRight: Radius.circular(ThemeGeometry.of(context).cardRadius),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.tune,
                  color: Theme.of(context).colorScheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  'What you want from the week',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                ConstraintsPanel(
                  controller: _ctrl,
                  availableCourses: widget.availableCourses,
                ),
                _watch(
                  _ctrl.importance,
                  () => RankingImportancePanel(
                    importance: _ctrl.axisImportance,
                    onChanged: _ctrl.setAxisImportance,
                    onReset: _ctrl.clearAxisImportance,
                    folded: true,
                  ),
                ),
              ],
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _buildResultsPanel() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(ThemeGeometry.of(context).cardRadius),
                  topRight: Radius.circular(ThemeGeometry.of(context).cardRadius),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.view_list,
                    color: Theme.of(context).colorScheme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Generated Timetables',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const Spacer(),
                  if (_ctrl.rankedTimetables.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                        borderRadius: AppDesign.cardBorderRadius(context),
                      ),
                      child: Text(
                        '${_ctrl.rankedTimetables.length} found',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // The switcher only animates because the two branches have different
            // keys.
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeIn,
                child: _ctrl.rankedTimetables.isEmpty
                    ? KeyedSubtree(
                        key: const ValueKey('results-empty'),
                        child: EmptyResults(
                          isGenerating: _ctrl.isGenerating,
                          result: _ctrl.rankingResult,
                          relaxations: _ctrl.hardConstraintRelaxations,
                          onRelax: _applyRelaxation,
                        ),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('results-list'),
                        child: _buildGeneratedTimetables(),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Adds the student's CDCs to the mandatory list, moving any that were
  /// optional.
  Future<void> _autoAddCDCs() async {
    final result = await AppDialog.open<AutoLoadCDCResult>(
        context: context,
        builder: (_) => const AutoLoadCDCDialog(),
      );
    if (result == null || !mounted) return;

    _isAutoLoadingCDCs.value = true;
    try {
      // Codes, not sections: the generator picks those.
      final all = await AutoLoadCDCService().loadCDCCodesForDegree(
        primaryBranch: result.primaryBranch,
        secondaryBranch: result.secondaryBranch,
        semester: result.semester,
        availableCourses: widget.availableCourses,
        chosen: result.chosen,
        batch: result.batch,
      );
      if (!mounted) return;

      final untimed = {
        for (final c in widget.availableCourses)
          if (c.isUnscheduled) c.courseCode,
      };
      final codes = all.where((c) => !untimed.contains(c)).toList();
      final leftOut = all.where(untimed.contains).join(', ');
      final added = _ctrl.addMandatoryCourses(codes);

      if (added > 0) {
        ToastService.showSuccess(
            'Added $added CDC${added > 1 ? 's' : ''} to mandatory courses'
            '${leftOut.isEmpty ? '' : '. Left out $leftOut: no class times yet'}');
      } else if (codes.isNotEmpty) {
        ToastService.showInfo('All CDCs for that branch and year are already added');
      } else if (leftOut.isNotEmpty) {
        ToastService.showInfo('No class times yet for $leftOut');
      } else {
        ToastService.showInfo('No CDC courses found for the selected branch and year');
      }
    } catch (e) {
      SecureLogger.error('UI', 'Could not auto-add CDCs', e);
      if (mounted) {
        ToastService.showError(
          'Couldn\'t add your compulsory courses. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) _isAutoLoadingCDCs.value = false;
    }
  }

  /// Which basis to generate in. Switching clears the selection, as those
  /// courses can't be in the other run.
  Widget _buildBasisToggle() {
    final hasHoursCourses = widget.availableCourses.any(
        (c) => c.offersBasis(CreditBasis.hours));
    // Hidden where no course is offered that way — every campus but Pilani,
    // and Pilani before 2026-27.
    if (!hasHoursCourses) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
      children: [
        const Text('Count in:', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(width: 10),
        SegmentedButton<CreditBasis>(
          segments: const [
            ButtonSegment(value: CreditBasis.units, label: Text('Units')),
            ButtonSegment(
                value: CreditBasis.hours, label: Text('Credit hours')),
          ],
          selected: {_ctrl.creditBasis},
          showSelectedIcon: false,
          onSelectionChanged: (s) async {
            final basis = s.first;
            if (_ctrl.mandatoryCourses.isNotEmpty ||
                _ctrl.optionalCourses.isNotEmpty) {
              final ok = await AppDialog.confirm(
                context: context,
                title: 'Switch to ${basis.label}?',
                message: 'The courses you have picked are counted in '
                    '${_ctrl.creditBasis.label} and cannot be part of a '
                    '${basis.label} timetable, so they will be cleared.',
                confirmLabel: 'Switch',
              );
              if (!ok || !mounted) return;
            }
            setState(() => _ctrl.setCreditBasis(basis));
          },
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
        ),
      ],
    ));
  }

  Widget _buildCourseSelection() {
    double sumOn(List<String> codes) => codes.fold(0.0, (sum, code) {
      final c = widget.availableCourses.firstWhere((c) => c.courseCode == code,
        orElse: () => Course(courseCode: code, courseTitle: '', lectureCredits: 0, practicalCredits: 0, totalCredits: 0, sections: []));
      return sum + (c.variantOn(_ctrl.creditBasis)?.amount ?? 0);
    });
    final mandatoryCredits = sumOn(_ctrl.mandatoryCourses);
    final optionalCredits = sumOn(_ctrl.optionalCourses);
    final unit = _ctrl.creditBasis == CreditBasis.hours ? 'credit hours' : 'units';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Same notice as the timetable editor: the generator is the other place
        // the basis gets chosen, and its toggle defaults to credits too.
        CreditBasisNotice(
          noticeId: 'generator',
          courses: widget.availableCourses,
          toggleHint: "Set it with the 'Count in' toggle below",
          // The notice sits directly above the toggle it points at; without
          // this they read as one block.
          margin: const EdgeInsets.fromLTRB(0, 0, 0, 12),
        ),
        _buildBasisToggle(),
        _courseListHeader(
          mandatory: true,
          title: 'Must take',
          amount: '${mandatoryCredits.toStringAsFixed(1)} $unit',
          hint: 'In every timetable you get',
          actions: [
            if (_fromTimetable.isNotEmpty)
              ActionChip(
                avatar: const Icon(Icons.event_note_outlined, size: 18),
                label: Text('Use my timetable\'s courses (${_fromTimetable.length})'),
                onPressed: () => _ctrl.addMandatoryCourses(_fromTimetable),
              ),
            ValueListenableBuilder<bool>(
              valueListenable: _isAutoLoadingCDCs,
              builder: (context, loading, _) => ActionChip(
                avatar: loading
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.playlist_add_check, size: 18),
                label: const Text('Add my core courses'),
                onPressed: loading ? null : _autoAddCDCs,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildCourseSearchField(
          targetList: _ctrl.mandatoryCourses,
          otherList: _ctrl.optionalCourses,
          search: _mandatorySearch,
          onPick: _ctrl.addMandatoryCourse,
        ),
        const SizedBox(height: 8),
        _buildCourseBadges(
          _ctrl.mandatoryCourses,
          isMandatory: true,
          onRemove: _ctrl.removeMandatoryCourse,
        ),
        const SizedBox(height: 16),
        _courseListHeader(
          mandatory: false,
          title: 'Optional',
          amount: '${optionalCredits.toStringAsFixed(1)} $unit',
          hint: 'Added when they fit your week and unit limit',
          actions: [
            if (_shortlisted.isNotEmpty)
              ActionChip(
                avatar: const Icon(Icons.star_outline_rounded, size: 18),
                label: const Text('Add shortlist'),
                onPressed: () => _shortlisted.forEach(_ctrl.addOptionalCourse),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _buildCourseSearchField(
          targetList: _ctrl.optionalCourses,
          otherList: _ctrl.mandatoryCourses,
          search: _optionalSearch,
          onPick: _ctrl.addOptionalCourse,
        ),
        _buildOptionalTargetSelector(),
        const SizedBox(height: 8),
        _buildOptionalCoursesRanking(),
      ],
    );
  }

  /// What one course is worth on the basis this run counts in, e.g. "10 credit
  /// hours" or "3 units". Whole numbers stay whole.
  String _amountLabel(Course course) {
    final amount = course.variantOn(_ctrl.creditBasis)?.amount ?? 0;
    final n = amount % 1 == 0 ? amount.toInt().toString() : amount.toStringAsFixed(1);
    return _ctrl.creditBasis == CreditBasis.hours ? '$n credit hours' : '$n units';
  }

  /// Shortlisted courses running now that this run could still include.
  List<String> get _shortlisted => [
    for (final c in widget.availableCourses)
      if (widget.shortlist.contains(c.courseCode) &&
          c.sections.isNotEmpty &&
          c.offersBasis(_ctrl.creditBasis) &&
          !_ctrl.mandatoryCourses.contains(c.courseCode) &&
          !_ctrl.optionalCourses.contains(c.courseCode))
        c.courseCode,
  ];

  /// Courses from the open timetable that this run could still include.
  List<String> get _fromTimetable => [
    for (final c in widget.availableCourses)
      if (widget.currentCourses.contains(c.courseCode) &&
          !c.isUnscheduled &&
          c.offersBasis(_ctrl.creditBasis) &&
          !_ctrl.mandatoryCourses.contains(c.courseCode))
        c.courseCode,
  ];

  Widget _courseListHeader({
    required bool mandatory,
    required String title,
    required String amount,
    required String hint,
    required List<Widget> actions,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(amount, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
            ),
            _buildClearAllButton(mandatory: mandatory),
          ],
        ),
        Text(hint, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      ],
    );
  }

  /// Empties one course list. Disabled rather than hidden when the list is
  /// already empty, so the header doesn't reflow every time a course is added.
  Widget _buildClearAllButton({required bool mandatory}) {
    final list = mandatory ? _ctrl.mandatoryCourses : _ctrl.optionalCourses;
    return TextButton.icon(
      onPressed: list.isEmpty
          ? null
          : () => setState(() => _ctrl.clearCourses(mandatory: mandatory)),
      icon: const Icon(Icons.clear_all, size: 18),
      label: const Text('Clear'),
      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
    );
  }

  /// "Any N of M electives" — cap how many optionals the generator includes.
  /// Only meaningful once there are at least two optionals to choose between.
  Widget _buildOptionalTargetSelector() {
    final m = _ctrl.optionalCourses.length;
    if (m < 2) return const SizedBox.shrink();

    // The controller clamps a stale target (optionals removed) on read, so this
    // no longer writes to it mid-build.
    final target = _ctrl.optionalTarget;

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              target == null ? 'Include: as many as fit' : 'Include: any $target of $m',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Fewer',
            onPressed: () {
              // as-many (null) → one below M, then down to 1, no lower.
              final current = _ctrl.optionalTarget ?? m;
              _ctrl.optionalTarget = (current - 1).clamp(1, m);
            },
            icon: const Icon(Icons.remove_circle_outline, size: 20),
          ),
          Text(
            target?.toString() ?? 'All',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'More',
            onPressed: () {
              // Stepping up past M-1 means "all", represented as null.
              final current = _ctrl.optionalTarget ?? m;
              final next = current + 1;
              _ctrl.optionalTarget = next >= m ? null : next;
            },
            icon: const Icon(Icons.add_circle_outline, size: 20),
          ),
        ],
      ),
    );
  }

  /// Lists the prerequisites each selected course still needs. Never blocks
  /// generation.
  Widget _buildPrereqWarning() {
    if (_prereqByCode.isEmpty) return const SizedBox.shrink();

    final warnings = <String, List<String>>{};
    for (final code in [..._ctrl.mandatoryCourses, ..._ctrl.optionalCourses]) {
      final prereqs = _prereqByCode[code];
      if (prereqs == null) continue;
      final status = PrerequisiteStatus.of(prereqs, _record);
      if (status.isMet == false) {
        warnings[code] = status.outstanding.map((g) => g.label).toList();
      }
    }

    if (warnings.isEmpty) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppDesign.warning(context).withValues(alpha: 0.1),
          borderRadius: AppDesign.cardBorderRadius(context),
          border: Border.all(color: AppDesign.warning(context).withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.rule, size: 18, color: AppDesign.warning(context)),
                const SizedBox(width: 6),
                Text(
                  'Prerequisite check',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppDesign.warning(context)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              "Your CGPA record doesn't show these as cleared yet:",
              style: TextStyle(fontSize: 11, color: scheme.onSurface.withValues(alpha: 0.7)),
            ),
            const SizedBox(height: 6),
            ...warnings.entries.map((e) => Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: RichText(
                text: TextSpan(
                  style: TextStyle(fontSize: 12, color: scheme.onSurface.withValues(alpha: 0.9)),
                  children: [
                    TextSpan(text: '${e.key} ', style: const TextStyle(fontWeight: FontWeight.w600)),
                    TextSpan(
                      text: e.value.isEmpty ? 'prerequisites not met' : 'needs ${e.value.join(", ")}',
                    ),
                  ],
                ),
              ),
            )),
          ],
        ),
      ),
    );
  }

  Widget _buildCourseSearchField({
    required List<String> targetList,
    required List<String> otherList,
    required TextEditingController search,
    required ValueChanged<String> onPick,
  }) {
    return TypeAheadField<Course>(
      controller: search,
      builder: (context, controller, focusNode) {
        return TextField(
          controller: controller,
          focusNode: focusNode,
          style: AppDesign.fieldText(context, size: 14),
          decoration: AppDesign.inputDecoration(
            context,
            hint: 'Search courses by code or name…',
            prefixIcon: const Icon(Icons.search),
          ),
        );
      },
      suggestionsCallback: (pattern) {
        if (pattern.trim().isEmpty) return <Course>[];

        // Has a credit value on this run's basis. totalCredits is 0 for
        // credit-hours courses.
        // One with no class times can't be placed, so a run would find nothing.
        final schedulable = widget.availableCourses.where((course) =>
            !course.isUnscheduled &&
            course.offersBasis(_ctrl.creditBasis) &&
            (course.variantOn(_ctrl.creditBasis)?.amount ?? 0) != 0);
        // Ranked by CourseUtils, so the cap trims the least relevant tail
        // rather than whatever sorted first alphabetically.
        return CourseUtils.searchCourses(schedulable.toList(), pattern)
            .take(25)
            .toList();
      },
      itemBuilder: (context, course) {
        final inTarget = targetList.contains(course.courseCode);
        final inOther = otherList.contains(course.courseCode);
        return ListTile(
          leading: Icon(
            inTarget || inOther ? Icons.check_circle : Icons.add_circle_outline,
            color: inTarget || inOther ? AppDesign.success(context) : AppDesign.info(context),
          ),
          title: Text(course.courseCode),
          subtitle: Text(
            course.courseTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          // On the run's own basis.
          trailing: Text(_amountLabel(course)),
        );
      },
      onSelected: (course) {
        onPick(course.courseCode);
        search.clear();
      },
      emptyBuilder: (context) => const Padding(
        padding: EdgeInsets.all(16),
        child: Text('No courses found'),
      ),
    );
  }

  Widget _buildCourseBadges(
    List<String> courseList, {
    required bool isMandatory,
    required ValueChanged<String> onRemove,
  }) {
    if (courseList.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.3),
          borderRadius: AppDesign.buttonBorderRadius(context),
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
        child: Center(
          child: Text(
            isMandatory ? 'No courses yet' : 'No optional courses yet',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
              fontSize: 13,
            ),
          ),
        ),
      );
    }

    final badgeColor = isMandatory
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.tertiary;

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 220),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.3),
        borderRadius: AppDesign.buttonBorderRadius(context),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      padding: const EdgeInsets.all(12),
      child: SingleChildScrollView(
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: courseList.map((courseCode) {
            final course = widget.availableCourses.firstWhere(
              (c) => c.courseCode == courseCode,
              orElse: () => Course(courseCode: courseCode, courseTitle: 'Unknown', lectureCredits: 0, practicalCredits: 0, totalCredits: 0, sections: []),
            );
            return Chip(
              label: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(course.courseCode, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: badgeColor)),
                  Text(
                    course.courseTitle,
                    style: TextStyle(fontSize: ResponsiveService.clampedFontSize(context, 12), color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
              deleteIcon: const Icon(Icons.close, size: 14),
              onDeleted: () => onRemove(courseCode),
              backgroundColor: badgeColor.withValues(alpha: 0.1),
              deleteIconColor: Theme.of(context).colorScheme.error,
              side: BorderSide(color: badgeColor.withValues(alpha: 0.3), width: 1),
            );
          }).toList(),
        ),
      ),
    );
  }

  List<List<String>> _buildClashClusters(List<String> courseCodes) {
    final courses = <String, Course>{};
    for (final code in courseCodes) {
      courses[code] = widget.availableCourses.firstWhere(
        (c) => c.courseCode == code,
        orElse: () => Course(courseCode: code, courseTitle: 'Unknown', lectureCredits: 0, practicalCredits: 0, totalCredits: 0, sections: []),
      );
    }

    final parent = <String, String>{};
    for (final code in courseCodes) {
      parent[code] = code;
    }
    String find(String x) {
      while (parent[x] != x) {
        parent[x] = parent[parent[x]!]!;
        x = parent[x]!;
      }
      return x;
    }
    void union(String a, String b) {
      final ra = find(a), rb = find(b);
      if (ra != rb) parent[ra] = rb;
    }

    for (int i = 0; i < courseCodes.length; i++) {
      for (int j = i + 1; j < courseCodes.length; j++) {
        if (_coursesClash(courses[courseCodes[i]]!, courses[courseCodes[j]]!)) {
          union(courseCodes[i], courseCodes[j]);
        }
      }
    }

    final groups = <String, List<String>>{};
    for (final code in courseCodes) {
      final root = find(code);
      (groups[root] ??= []).add(code);
    }
    return groups.values.toList();
  }

  bool _coursesClash(Course a, Course b) {
    for (final secA in a.sections) {
      for (final secB in b.sections) {
        if (ClashDetector.sectionsConflict(secA, secB)) return true;
      }
    }
    if (a.midSemExam != null && b.midSemExam != null) {
      if (ClashDetector.examDatesConflict(a.midSemExam!, b.midSemExam!)) return true;
    }
    if (a.endSemExam != null && b.endSemExam != null) {
      if (ClashDetector.examDatesConflict(a.endSemExam!, b.endSemExam!)) return true;
    }
    return false;
  }

  Widget _buildOptionalCoursesRanking() {
    if (_ctrl.optionalCourses.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.3),
          borderRadius: AppDesign.buttonBorderRadius(context),
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
        child: Center(
          child: Text(
            'No optional courses yet',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
              fontSize: 13,
            ),
          ),
        ),
      );
    }

    final clusters = _buildClashClusters(_ctrl.optionalCourses);
    final accentColor = Theme.of(context).colorScheme.tertiary;
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int ci = 0; ci < clusters.length; ci++) ...[
          if (ci > 0) const SizedBox(height: 8),
          _buildClashCluster(clusters[ci], accentColor, scheme),
        ],
      ],
    );
  }

  Widget _buildClashCluster(List<String> clusterCodes, Color accentColor, ColorScheme scheme) {
    final isClashGroup = clusterCodes.length > 1;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.3),
        borderRadius: AppDesign.buttonBorderRadius(context),
        border: Border.all(
          color: isClashGroup
              ? scheme.error.withValues(alpha: 0.3)
              : scheme.outline,
        ),
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isClashGroup) ...[
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, size: 13, color: scheme.error.withValues(alpha: 0.7)),
                const SizedBox(width: 4),
                Text(
                  'Timing conflict. Drag to set priority',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.error.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: clusterCodes.length,
              onReorderItem: (oldIndex, newIndex) => _ctrl.moveOptionalCourse(
                clusterCodes[oldIndex],
                beforeCode: clusterCodes[newIndex],
              ),
              itemBuilder: (context, index) {
                return _buildOptionalCourseRow(
                  key: ValueKey(clusterCodes[index]),
                  courseCode: clusterCodes[index],
                  accentColor: accentColor,
                  draggable: true,
                  dragIndex: index,
                );
              },
            ),
          ] else
            _buildOptionalCourseRow(
              key: ValueKey(clusterCodes[0]),
              courseCode: clusterCodes[0],
              accentColor: accentColor,
              draggable: false,
            ),
        ],
      ),
    );
  }

  Widget _buildOptionalCourseRow({
    required Key key,
    required String courseCode,
    required Color accentColor,
    required bool draggable,
    int? dragIndex,
  }) {
    final course = widget.availableCourses.firstWhere(
      (c) => c.courseCode == courseCode,
      orElse: () => Course(courseCode: courseCode, courseTitle: 'Unknown', lectureCredits: 0, practicalCredits: 0, totalCredits: 0, sections: []),
    );
    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.1),
        borderRadius: AppDesign.innerBorderRadius(context),
        border: Border.all(color: accentColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          if (draggable)
            ReorderableDragStartListener(
              index: dragIndex!,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Icon(Icons.drag_handle, size: 16, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5)),
              ),
            )
          else
            const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(course.courseCode, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: accentColor)),
                  Text(
                    course.courseTitle,
                    style: TextStyle(fontSize: ResponsiveService.clampedFontSize(context, 12), color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            onPressed: () => _ctrl.removeOptionalCourse(courseCode),
            icon: Icon(Icons.close, size: 14, color: Theme.of(context).colorScheme.error),
            tooltip: 'Remove $courseCode',
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }

  Future<void> _generateTimetables() async {
    final isMobile = ResponsiveService.isMobile(context) || ResponsiveService.isTablet(context);
    if (isMobile && _tabController != null) {
      _tabController!.animateTo(1);
    }
    _compareSelection.value = const {};

    try {
      final result = await _ctrl.generate(widget.availableCourses);
      if (!mounted) return;
      if (result.ranked.isEmpty) {
        // A hard-constraint conflict explains itself in the results panel;
        // only the generic "no clash-free combo" case needs the dialog.
        if (result.unmetIntents.isEmpty) {
          _showNoTimetablesDialog(
            TimetableGenerator.blockingPair(
                widget.availableCourses, _ctrl.buildConstraints()),
          );
        }
      }
    } catch (e) {
      SecureLogger.error('UI', 'Error generating timetables', e);
      ToastService.showError(
        'Couldn\'t make timetables from those choices. Change one and try again.',
      );
    }
  }

  Future<void> _applyRelaxation(ConstraintRelaxation relaxation) async {
    _ctrl.applyRelaxation(relaxation);
    ToastService.showInfo('${relaxation.label}. Regenerating…');
    await _generateTimetables();
  }

  Future<void> _protectStrength(RankAxis axis, RankedTimetable ranked) async {
    final protected = _ctrl.protectStrength(axis, ranked.timetable);
    if (!protected) {
      ToastService.showWarning(
        '${axis.label} cannot be represented as a required constraint.',
      );
      return;
    }
    ToastService.showInfo('Protecting ${axis.shortLabel}. Regenerating…');
    await _generateTimetables();
  }

  Widget _buildGeneratedTimetables() {
    // No Expanded here: the caller has one, and a second one asserts.
    return Card(
        margin: const EdgeInsets.all(8),
        child: Column(
          children: [
            // Only these two depend on the compare selection, so only they
            // rebuild.
            ValueListenableBuilder<Set<int>>(
              valueListenable: _compareSelection,
              builder: (context, selection, _) {
                final canCompare = selection.length >= 2;
                return Column(
                  children: [
                    if (selection.isNotEmpty)
                      Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(canCompare ? 'Ready to compare' : 'Select one more to compare'),
                          ),
                          FilledButton.tonalIcon(
                              onPressed: canCompare ? _showComparison : null,
                              icon: const Icon(Icons.compare_arrows, size: 18),
                              label: Text('Compare (${selection.length})'),
                              style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            // The chips show what is in effect, so they watch the constraints
            // too.
            _watch(
              Listenable.merge([_ctrl.constraints, _ctrl.importance]),
              _buildRefineChips,
            ),
            _buildDiagnosis(),
            Expanded(
              child: ListView.builder(
                itemCount: _ctrl.rankedTimetables.length,
                itemBuilder: (context, index) {
                  final ranked = _ctrl.rankedTimetables[index];
                  return ValueListenableBuilder<Set<int>>(
                    valueListenable: _compareSelection,
                    builder: (context, selection, _) => GeneratedTimetableCard(
                      ranked: ranked,
                      selectedForCompare: selection.contains(index),
                      onToggleCompare: () => _toggleCompare(index),
                      onSelect: () => widget.onTimetableSelected(ranked.timetable),
                      protectableAxes: _ctrl.protectableStrengths(ranked),
                      onProtectAxis: (axis) => _protectStrength(axis, ranked),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
    );
  }

  /// Preferences that no clash-free option could fully meet.
  Widget _buildDiagnosis() {
    final notes = _ctrl.rankingResult?.unmetIntents ?? const <String>[];
    if (notes.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppDesign.warning(context).withValues(alpha: 0.1),
          borderRadius: AppDesign.cardBorderRadius(context),
          border: Border.all(color: AppDesign.warning(context).withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline, size: 16, color: AppDesign.warning(context)),
                const SizedBox(width: 6),
                Text("Couldn't fully honour", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppDesign.warning(context))),
              ],
            ),
            const SizedBox(height: 4),
            ...notes.map((n) => Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('• $n', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.85))),
            )),
          ],
        ),
      ),
    );
  }

  Widget _buildRefineChips() {
    if (_ctrl.rankedTimetables.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          Text(
            'Refine:',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final r in _refinements) _refineChip(r),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The one-tap nudges under the results. Each restores the previous value
  /// when undone, and `isOn` follows the live setting.
  List<_Refinement> get _refinements => [
        _Refinement<int>(
          label: 'Less packed',
          icon: Icons.compress,
          read: () => _ctrl.maxHoursPerDay,
          write: (v) => _ctrl.maxHoursPerDay = v,
          // A nudge, not a fixed target: each tap trims another hour.
          next: (current) => (current - 1).clamp(4, 12),
        ),
        _Refinement<AxisImportance?>(
          label: 'More free days',
          icon: Icons.weekend_outlined,
          read: () => _ctrl.axisImportance[RankAxis.freeDays],
          write: (v) => _ctrl.setAxisImportance(RankAxis.freeDays, v),
          next: (_) => AxisImportance.high,
        ),
        _Refinement<int?>(
          label: 'Later start',
          icon: Icons.wb_twilight_outlined,
          read: () => _ctrl.earliestStartSlot,
          write: (v) => _ctrl.earliestStartSlot = v,
          next: (_) => 2,
        ),
        _Refinement<bool>(
          label: 'Fewer gaps',
          icon: Icons.unfold_less,
          read: () => _ctrl.minimizeGaps,
          write: (v) => _ctrl.minimizeGaps = v,
          next: (_) => true,
        ),
      ];

  /// What each applied refinement set, and what it replaced. Keyed by label.
  final Map<String, ({Object? before, Object? applied})> _appliedRefinements = {};

  bool _isRefinementOn(_Refinement r) {
    final record = _appliedRefinements[r.label];
    return record != null && r.readDynamic() == record.applied;
  }

  Widget _refineChip(_Refinement r) {
    final on = _isRefinementOn(r);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        visualDensity: VisualDensity.compact,
        selected: on,
        showCheckmark: false,
        avatar: Icon(on ? Icons.check : r.icon,
            size: 15, color: on ? scheme.onSecondaryContainer : null),
        label: Text(on ? '${r.label}, on' : r.label,
            style: const TextStyle(fontSize: 12)),
        onSelected:
            _ctrl.isGenerating ? null : (_) => _toggleRefinement(r, on),
      ),
    );
  }

  /// No toast: the chip itself now carries the state persistently, so a
  /// transient "Refined: X" only repeated what the label already says.
  Future<void> _toggleRefinement(_Refinement r, bool isOn) async {
    if (isOn) {
      // Put back exactly what was there before this chip touched it.
      r.writeDynamic(_appliedRefinements.remove(r.label)!.before);
    } else {
      final before = r.readDynamic();
      final applied = r.nextDynamic(before);
      r.writeDynamic(applied);
      _appliedRefinements[r.label] = (before: before, applied: applied);
    }
    await _generateTimetables();
  }

  void _toggleCompare(int index) {
    final next = {..._compareSelection.value};
    if (!next.remove(index)) {
      if (next.length >= 3) {
        ToastService.showInfo('Compare up to 3 at a time');
        return;
      }
      next.add(index);
    }
    _compareSelection.value = next;
  }

  void _showComparison() {
    // Reuse the app's full comparison page by turning the picked generated
    // options into ephemeral timetables it can render.
    final selected = (_compareSelection.value.toList()..sort())
        .map((i) => _ctrl.rankedTimetables[i])
        .toList();
    final timetables = [
      for (var i = 0; i < selected.length; i++) _generatedToTimetable(selected[i].timetable, i),
    ];
    Navigator.push(
      context,
      FadeSlidePageRoute(page: TimetableComparisonScreen(presetTimetables: timetables)),
    );
  }

  tt_model.Timetable _generatedToTimetable(GeneratedTimetable g, int index) {
    final now = DateTime.now();
    return tt_model.Timetable(
      id: 'generated_$index',
      name: g.id,
      createdAt: now,
      updatedAt: now,
      campus: CampusService.currentCampus,
      availableCourses: widget.availableCourses,
      selectedSections: [
        for (final s in g.sections)
          tt_model.SelectedSection(courseCode: s.courseCode, sectionId: s.sectionId, section: s.section),
      ],
      clashWarnings: const [],
      creditBasis: g.creditBasis,
    );
  }

  void _showNoTimetablesDialog([(String, String)? blocking]) {
    AppDialog.adaptive(
      context: context,
      title: 'No timetable fits',
      subtitle: 'Every combination has a clash or breaks one of your rules',
      icon: Icons.event_busy_outlined,
      iconColor: AppDesign.warning(context),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Two courses at the same hours: loosening preferences can't fix
          // that.
          if (blocking != null)
            Text(
              '${blocking.$1} and ${blocking.$2} clash in every combination of '
              'their sections, so no timetable can hold both.',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            )
          else ...[
            const Text('You could:'),
            const SizedBox(height: 8),
            for (final tip in const [
              'Free up some of the times you asked to avoid',
              'Pick fewer courses',
              'Swap in a course with more sections',
            ])
              Text('•  $tip'),
          ],
        ],
      ),
      actions: [
        AppButton(
          label: 'OK',
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }
}
/// One reversible nudge over a single controller field. The `*Dynamic`
/// accessors allow a mixed list.
class _Refinement<T> {
  const _Refinement({
    required this.label,
    required this.icon,
    required this.read,
    required this.write,
    required this.next,
  });

  final String label;
  final IconData icon;
  final T Function() read;
  final void Function(T) write;

  /// The value to move to, given what is there now.
  final T Function(T current) next;

  Object? readDynamic() => read();
  void writeDynamic(Object? value) => write(value as T);
  Object? nextDynamic(Object? current) => next(current as T);
}
