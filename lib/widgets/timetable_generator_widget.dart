import 'common/app_button_styles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import '../services/ui/secure_logger.dart';
import '../models/course.dart';
import '../utils/course_utils.dart';
import '../models/timetable_constraints.dart';
import '../services/core/timetable_generator.dart';
import '../services/core/timetable_generator_controller.dart';
import '../services/core/option_notes.dart';
import '../services/core/timetable_ranker.dart';
import '../services/core/clash_detector.dart';
import '../services/ui/toast_service.dart';
import '../services/ui/responsive_service.dart';
import '../constants/app_constants.dart';
import '../services/data/campus_service.dart';
import '../services/data/user_settings_service.dart';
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
import 'generator/quick_questions.dart';
import 'generator/generator_results_views.dart';
import 'generator/ranking_importance_panel.dart';

import 'common/sideways_row.dart';
import 'common/tabulr_surface.dart';

part 'generator_results.dart';

class TimetableGeneratorWidget extends StatefulWidget {
  final List<Course> availableCourses;
  final Function(GeneratedTimetable) onTimetableSelected;

  /// Electives the student saved, offered as optional courses in one tap.
  final Set<String> shortlist;

  final Set<String> mandatory;
  final Set<String> currentCourses;
  final CreditBasis creditBasis;

  const TimetableGeneratorWidget({
    super.key,
    required this.availableCourses,
    required this.onTimetableSelected,
    this.mandatory = const {},
    this.shortlist = const {},
    this.currentCourses = const {},
    this.creditBasis = CreditBasis.units,
    this.askFirst = false,
  });

  /// Opens on [QuickQuestions] until the student has answered or skipped them.
  final bool askFirst;

  @override
  State<TimetableGeneratorWidget> createState() => _TimetableGeneratorWidgetState();
}

class _TimetableGeneratorWidgetState extends State<TimetableGeneratorWidget>
    with SingleTickerProviderStateMixin {
  final TimetableGeneratorController _ctrl = TimetableGeneratorController();
  final ValueNotifier<bool> _isAutoLoadingCDCs = ValueNotifier(false);

  final ValueNotifier<Set<int>> _compareSelection = ValueNotifier(const {});
  /// What each applied refinement set, and what it replaced. Keyed by label.
  final Map<String, ({Object? before, Object? applied})> _appliedRefinements = {};
  TabController? _tabController;
  late bool _asking =
      widget.askFirst &&
      UserSettingsService().isReady &&
      !UserSettingsService().isTutorialCompleted(TutorialSections.generator);

  void _asked({required bool generate}) {
    setState(() => _asking = false);
    if (!UserSettingsService().isTutorialCompleted(TutorialSections.generator)) {
      UserSettingsService().markTutorialCompleted(TutorialSections.generator);
    }
    if (!generate) return;
    // Once the results have a place to appear.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _generateTimetables();
    });
  }
  bool _addToRequired = true;
  final _mandatorySearch = TextEditingController();
  final _optionalSearch = TextEditingController();

  AcademicRecord _record = AcademicRecord.empty;
  final Map<String, CoursePrerequisites> _prereqByCode = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    if (widget.creditBasis != _ctrl.creditBasis) {
      _ctrl.setCreditBasis(widget.creditBasis);
    }
    _ctrl.addMandatoryCourses(widget.mandatory);
    _ctrl.loadWeekPreferences(()=>mounted);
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

    if (_asking) {
      return QuickQuestions(
        controller: _ctrl,
        fromTimetable: _fromTimetable,
        addCompulsory: _autoAddCDCs,
        onFinish: () => _asked(generate: true),
        onShowAll: () => _asked(generate: false),
      );
    }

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
              key: const PageStorageKey('generator-form'),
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

  Widget _generatorPanel({
    required IconData icon,
    required String title,
    required Widget child,
    Widget? trailing,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return TabulrSurface(
      borderColor: scheme.outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ColoredBox(
            color: scheme.surface,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(icon, color: scheme.primary, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  if (trailing != null) trailing,
                ],
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }

  Widget _buildConfigurationPanel() => _generatorPanel(
    icon: Icons.menu_book_outlined,
    title: 'Your courses',
    trailing: widget.askFirst
        ? TextButton(
            onPressed: () => setState(() => _asking = true),
            child: const Text('Ask me instead'),
          )
        : null,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [_buildCourseSelection(), _buildPrereqWarning()],
      ),
    ),
  );

  Widget _buildConstraintsPanel() => _generatorPanel(
    icon: Icons.tune,
    title: 'What you want from the week',
    child: Padding(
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
  );

  Widget _buildResultsPanel() => _generatorPanel(
    icon: Icons.view_list,
    title: 'Results',
    trailing: _ctrl.rankedTimetables.isEmpty
        ? null
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: AppDesign.cardBorderRadius(context),
            ),
            child: Text(
              () {
                final n = sameWeeks(_options).length;
                return '$n ${n == 1 ? 'option' : 'options'}';
              }(),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
    // Distinct keys keep the switch between empty and populated results animated.
    child: Expanded(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        child: _ctrl.rankedTimetables.isEmpty
            ? KeyedSubtree(
                key: const ValueKey('results-empty'),
                child: _watch(_ctrl.courses, _emptyResults),
              )
            : KeyedSubtree(
                key: const ValueKey('results-list'),
                child: _buildGeneratedTimetables(),
              ),
      ),
    ),
  );

  Widget _emptyResults() {
    final c = _ctrl.buildConstraints();
    if (_ctrl.isGenerating || _ctrl.rankingResult != null ||
        (c.mandatoryCourses.isEmpty && c.optionalCourses.isEmpty)) {
      return EmptyResults(
                  isGenerating: _ctrl.isGenerating,
                  result: _ctrl.rankingResult,
                  relaxations: _ctrl.hardConstraintRelaxations,
                  onRelax: _applyRelaxation,
      );
    }
    return _watch(Listenable.merge([_ctrl.constraints, _ctrl.importance]), _readiness);
  }

  Widget _readiness() {
    final c = _ctrl.buildConstraints();
    final defaults = TimetableConstraints();
    final preferences = [
      if (c.maxHoursPerDay != defaults.maxHoursPerDay) 'Daily limit',
      if (c.avoidTimes.isNotEmpty || c.avoidLabs.isNotEmpty) 'Avoided slots',
      if (c.preferredInstructors.isNotEmpty || c.avoidedInstructors.isNotEmpty ||
          c.instructorRankings.isNotEmpty) 'Instructors',
      if (c.avoidBackToBackClasses) 'Breaks',
      if (c.freeDayPreference.isNotEmpty) 'Free days',
      if (c.minimizeGaps) 'Fewer gaps',
      if (c.timeOfDayPreference != defaults.timeOfDayPreference ||
          c.earliestStartSlot != null || c.latestEndSlot != null) 'Class times',
      if (c.protectLunchBreak) 'Lunch',
      if (c.preferredMidsemSlot != null || c.preferredCompreSlot != null) 'Exam times',
      if (_ctrl.axisImportance.isNotEmpty) 'Custom ranking',
    ];
    final theme = Theme.of(context);
    final unit = _ctrl.creditBasis.label;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.calendar_view_week_outlined, size: 38, color: theme.colorScheme.primary),
          const SizedBox(height: 16),
          Text(c.mandatoryCourses.isEmpty ? 'Choose a required course' : 'Ready to generate',
            textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          Text('${c.mandatoryCourses.length} required · ${_sumOn(c.mandatoryCourses).toStringAsFixed(1)} $unit'),
          Text('${c.optionalCourses.length} optional · ${_sumOn(c.optionalCourses).toStringAsFixed(1)} $unit'),
          const SizedBox(height: 12),
          Text(preferences.isEmpty ? 'No extra preferences' : preferences.join(' · '),
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            textAlign: TextAlign.center),
        ]),
      ),
    );
  }

  /// Adds the student's CDCs to the mandatory list, moving any that were
  /// optional.
  Future<void> _autoAddCDCs() async {
    final result = await AutoLoadCDCDialog.forTimetable(context, widget.availableCourses);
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
            '${leftOut.isEmpty ? '' : '. Left out $leftOut: no class times listed'}');
      } else if (codes.isNotEmpty) {
        ToastService.showInfo('All CDCs for that branch and year are already added');
      } else if (leftOut.isNotEmpty) {
        ToastService.showInfo('No class times are listed for $leftOut');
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
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Count in', style: TextStyle(fontWeight: FontWeight.bold)),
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
                  message: 'Switching from ${_ctrl.creditBasis.label} clears your '
                      'required and optional courses in the generator.',
                  confirmLabel: 'Switch',
                );
                if (!ok || !mounted) return;
              }
              setState(() => _ctrl.setCreditBasis(basis));
            },
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
          ),
        ],
      ),
    );
  }

  double _sumOn(List<String> codes) => codes.fold(0.0, (sum, code) {
      final c = widget.availableCourses.firstWhere((c) => c.courseCode == code,
        orElse: () => Course(courseCode: code, courseTitle: '', lectureCredits: 0, practicalCredits: 0, totalCredits: 0, sections: []));
      return sum + (c.variantOn(_ctrl.creditBasis)?.amount ?? 0);
    });
  Widget _buildCourseSelection() {
    final singleSearch = ResponsiveService.isMobile(context) || ResponsiveService.isTablet(context);
    final mandatoryCredits = _sumOn(_ctrl.mandatoryCourses);
    final optionalCredits = _sumOn(_ctrl.optionalCourses);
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
        if (singleSearch) ...[
          Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('Add to'),
            for (final required in [true, false])
              ChoiceChip(
                label: Text(required ? 'Must take' : 'Optional'),
                selected: required == _addToRequired,
                onSelected: (_) => setState(() => _addToRequired = required),
              ),
          ]),
          const SizedBox(height: 8),
          _buildCourseSearchField(
            targetList: _addToRequired ? _ctrl.mandatoryCourses : _ctrl.optionalCourses,
            otherList: _addToRequired ? _ctrl.optionalCourses : _ctrl.mandatoryCourses,
            search: _mandatorySearch,
            // TypeAhead keeps the selection listener until the field is
            // disposed. Resolve the current destination when a result is tapped.
            onPick: (code) {
              if (_addToRequired) {
                _ctrl.addMandatoryCourse(code);
              } else {
                _ctrl.addOptionalCourse(code);
              }
            },
          ),
          const SizedBox(height: 16),
        ],
        _courseListHeader(
          mandatory: true,
          title: singleSearch ? 'Must take (${_ctrl.mandatoryCourses.length})' : 'Must take',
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
        if (!singleSearch) _buildCourseSearchField(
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
          title: singleSearch ? 'Optional (${_ctrl.optionalCourses.length})' : 'Optional',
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
        if (!singleSearch) _buildCourseSearchField(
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
            Expanded(child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              Text(amount, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
            ])),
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
          : () {
              final basis = _ctrl.creditBasis;
              _ctrl.clearCourses(mandatory: mandatory);
              ToastService.showInfo(
                mandatory ? 'Required courses cleared' : 'Optional courses cleared',
                actionLabel: 'Undo',
                onAction: () {
                  if (!mounted || _ctrl.creditBasis != basis) return;
                  for (final code in list) {
                    if (mandatory && !_ctrl.optionalCourses.contains(code)) {
                      _ctrl.addMandatoryCourse(code);
                    } else if (!mandatory) {
                      _ctrl.addOptionalCourse(code);
                    }
                  }
                },
              );
            },
      icon: const Icon(Icons.clear_all, size: 18),
      label: const Text('Clear'),
      style: AppButtonStyles.compact,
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
            icon: Icon(Icons.close, size: 16, color: Theme.of(context).colorScheme.error),
            tooltip: 'Remove $courseCode',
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
}
