import 'common/app_button_styles.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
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
import '../models/timetable.dart' show SelectedSection, Timetable;
import '../services/core/timetable_service.dart';
import '../screens/timetable_comparison_screen.dart';
import '../utils/page_transitions.dart';
import '../utils/design_constants.dart';
import 'common/app_tab_bar.dart';
import 'common/app_dialog.dart';
import 'common/app_button.dart';
import 'generated_timetable_card.dart';
import 'generator/constraints_panel.dart';
import 'generator/presets.dart';
import 'generator/quick_questions.dart';
import 'generator/generator_results_views.dart';
import 'generator/ranking_importance_panel.dart';

import 'common/sideways_row.dart';
import 'common/tabulr_surface.dart';
import 'generator/constraint_controls.dart';
import 'timetable/course_palette.dart';
import 'timetable_widget.dart';
import 'week_print.dart';
import '../models/week_fact.dart';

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

  /// The option drawn in full, and the one it is compared with. Places in
  /// [_options]; null compares with the first.
  final _shown = ValueNotifier(0);
  final _against = ValueNotifier<int?>(null);
  final _tileKeys = <int, GlobalKey>{};
  /// What each applied refinement set, and what it replaced. Keyed by label.
  final Map<String, ({Object? before, Object? applied})> _appliedRefinements = {};
  late final _tabs = TabController(length: 2, vsync: this);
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
  final _search = TextEditingController();

  AcademicRecord _record = AcademicRecord.empty;
  final Map<String, CoursePrerequisites> _prereqByCode = {};

  @override
  void initState() {
    super.initState();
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
    _tabs.dispose();
    _search.dispose();
    _shown.dispose();
    _against.dispose();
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
    if (_asking) {
      return QuickQuestions(
        controller: _ctrl,
        fromTimetable: _fromTimetable,
        addCompulsory: _autoAddCDCs,
        onFinish: () => _asked(generate: true),
        onShowAll: () => _asked(generate: false),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _watch(
          _ctrl.results,
          () {
            final n = sameWeeks(_options).length;
            return AppTabBar(
              controller: _tabs,
              padding: const EdgeInsets.only(bottom: 10),
              tabs: [
                const Tab(text: 'Set up'),
                Tab(text: n == 0 ? 'Options' : 'Options · $n'),
              ],
            );
          },
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [_form(), _watch(_ctrl.results, _buildOptionsTab)],
          ),
        ),
      ],
    );
  }

  Widget _form() => LayoutBuilder(
    builder: (context, box) {
      final courses = _watch(_ctrl.courses, _buildConfigurationPanel);
      // Courses too: the instructor lists come from them.
      final wishes = _watch(
        Listenable.merge([_ctrl.courses, _ctrl.constraints]),
        _buildConstraintsPanel,
      );
      final wide = box.maxWidth >= MediaQuery.textScalerOf(context).scale(860);
      final generate = _watch(
        Listenable.merge([_ctrl.courses, _ctrl.results]),
        () => GenerateButton(
          enabled: _ctrl.mandatoryCourses.isNotEmpty,
          isGenerating: _ctrl.isGenerating,
          onGenerate: _generateTimetables,
        ),
      );
      final summary = _watch(
        Listenable.merge([_ctrl.courses, _ctrl.constraints, _ctrl.importance]),
        _summary,
      );
      return Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              key: const PageStorageKey('generator-form'),
              padding: const EdgeInsets.only(bottom: 16),
              child:
                  wide
                      ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 16,
                        children: [Expanded(child: courses), Expanded(child: wishes)],
                      )
                      : Column(spacing: 16, children: [courses, wishes]),
            ),
          ),
          const SizedBox(height: 8),
          if (wide)
            Row(
              spacing: 16,
              children: [
                Expanded(child: summary),
                SizedBox(width: 320, child: generate),
              ],
            )
          else ...[
            summary,
            const SizedBox(height: 6),
            generate,
          ],
        ],
      );
    },
  );

  /// What a run would use, beside the button that starts it.
  Widget _summary() {
    final c = _ctrl.buildConstraints();
    final wishes = _wishes(c);
    return Text(
      c.mandatoryCourses.isEmpty
          ? 'Add a course you must take to start'
          : [
            '${c.mandatoryCourses.length} must take',
            if (c.optionalCourses.isNotEmpty) '${c.optionalCourses.length} optional',
            ...wishes,
          ].join(' · '),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }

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
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [_buildCourseSelection(), _buildPrereqWarning()],
      ),
    ),
  );

  Widget _buildConstraintsPanel() => _generatorPanel(
    icon: Icons.tune,
    title: 'What you want from the week',
    trailing: GeneratorPresets(_ctrl),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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

  /// Distinct keys keep the switch between empty and populated animated.
  Widget _buildOptionsTab() => AnimatedSwitcher(
    duration: const Duration(milliseconds: 260),
    switchInCurve: Curves.easeOutCubic,
    switchOutCurve: Curves.easeIn,
    child:
        _ctrl.rankedTimetables.isEmpty
            ? KeyedSubtree(
              key: const ValueKey('results-empty'),
              child: _watch(_ctrl.courses, _emptyResults),
            )
            : KeyedSubtree(
              key: const ValueKey('results-list'),
              child: _buildGeneratedTimetables(),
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

  /// Every preference that has been set, in a word or two each.
  static List<String> _wishes(TimetableConstraints c) {
    final defaults = TimetableConstraints();
    return [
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
    ];
  }

  Widget _readiness() {
    final c = _ctrl.buildConstraints();
    final preferences = [
      ..._wishes(c),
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
    final unit = _ctrl.creditBasis == CreditBasis.hours ? 'credit hours' : 'units';
    String amount(List<String> codes) => '${_sumOn(codes).toStringAsFixed(1)} $unit';
    final required = _ctrl.mandatoryCourses, optional = _ctrl.optionalCourses;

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
        Wrap(spacing: 8, runSpacing: 8, children: [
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
          if (_shortlisted.isNotEmpty)
            ActionChip(
              avatar: const Icon(Icons.star_outline_rounded, size: 18),
              label: const Text('Add shortlist as optional'),
              onPressed: () => _shortlisted.forEach(_ctrl.addOptionalCourse),
            ),
        ]),
        const SizedBox(height: 12),
        _buildCourseSearchField(),
        const SizedBox(height: 8),
        Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Add as', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          for (final must in [true, false])
            ChoiceChip(
              label: Text(must ? 'Must take' : 'Optional'),
              selected: must == _addToRequired,
              onSelected: (_) => setState(() => _addToRequired = must),
            ),
        ]),
        const SizedBox(height: 18),
        _courseListHeader(
          mandatory: true,
          title: 'Must take (${required.length})',
          amount: amount(required),
        ),
        if (required.isEmpty)
          _noCourses('No courses yet')
        else
          for (final code in required) _courseRow(code, mandatory: true),
        const SizedBox(height: 18),
        _courseListHeader(
          mandatory: false,
          title: 'Optional (${optional.length})',
          amount: amount(optional),
        ),
        if (optional.isEmpty)
          _noCourses('No optional courses yet')
        else
          for (final cluster in _buildClashClusters(optional)) _clashCluster(cluster),
        _buildOptionalTargetSelector(),
      ],
    );
  }

  Widget _noCourses(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
  );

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
        const SizedBox(height: 4),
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

    return ConstraintRow(
      label: target == null ? 'Include: as many as fit' : 'Include: any $target of $m',
      isSmall: true,
      child: NumberStepper(
        label: target?.toString() ?? 'All',
        onLess: target == 1 ? null : () {
          // as-many (null) → one below M, then down to 1, no lower.
          _ctrl.optionalTarget = ((_ctrl.optionalTarget ?? m) - 1).clamp(1, m);
        },
        onMore: target == null ? null : () {
          // Stepping up past M-1 means "all", represented as null.
          final next = target + 1;
          _ctrl.optionalTarget = next >= m ? null : next;
        },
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

  Widget _buildCourseSearchField() {
    return TypeAheadField<Course>(
      controller: _search,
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
        final added = _ctrl.mandatoryCourses.contains(course.courseCode) ||
            _ctrl.optionalCourses.contains(course.courseCode);
        return ListTile(
          leading: Icon(
            added ? Icons.check_circle : Icons.add_circle_outline,
            color: added ? AppDesign.success(context) : AppDesign.info(context),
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
        // TypeAhead keeps the first of these for good, so it asks where to add.
        if (_addToRequired) {
          _ctrl.addMandatoryCourse(course.courseCode);
        } else {
          _ctrl.addOptionalCourse(course.courseCode);
        }
        _search.clear();
      },
      emptyBuilder: (context) => const Padding(
        padding: EdgeInsets.all(16),
        child: Text('No courses found'),
      ),
    );
  }

  static String _sectionsOf(Course course) {
    final kinds = <String, int>{};
    for (final s in course.sections) {
      final kind = switch (s.type) {
        SectionType.P => 'lab',
        SectionType.T => 'tutorial',
        _ => 'lecture',
      };
      kinds[kind] = (kinds[kind] ?? 0) + 1;
    }
    return [
      for (final MapEntry(:key, :value) in kinds.entries) '$value $key${value == 1 ? '' : 's'}',
    ].join(', ');
  }

  /// One chosen course. [dragIndex] is its place among the ones it clashes with.
  Widget _courseRow(String code, {required bool mandatory, int? dragIndex}) {
    final scheme = Theme.of(context).colorScheme;
    final course = widget.availableCourses.where((c) => c.courseCode == code).firstOrNull;
    final quiet = Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return Container(
      key: ValueKey(code),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: .5))),
      ),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          if (dragIndex != null)
            ReorderableDragStartListener(
              index: dragIndex,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 8, 8, 8),
                child: Icon(Icons.drag_handle, size: 18, color: scheme.onSurfaceVariant),
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(code, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: scheme.primary)),
                Text(course?.courseTitle ?? 'Not running now',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodyMedium),
                if (course != null)
                  Text([_amountLabel(course), _sectionsOf(course)].where((s) => s.isNotEmpty).join(' · '), style: quiet),
              ],
            ),
          ),
          TextButton(
            style: AppButtonStyles.compact,
            onPressed: () {
              if (mandatory) {
                _ctrl
                  ..removeMandatoryCourse(code)
                  ..addOptionalCourse(code);
              } else {
                _ctrl.addMandatoryCourse(code);
              }
            },
            child: Text(mandatory ? 'Make optional' : 'Make must take'),
          ),
          IconButton(
            tooltip: 'Remove $code',
            visualDensity: VisualDensity.compact,
            onPressed: () => mandatory ? _ctrl.removeMandatoryCourse(code) : _ctrl.removeOptionalCourse(code),
            icon: const Icon(Icons.close, size: 18),
          ),
        ],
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

  /// Optional courses that can't all be taken. The first has priority.
  Widget _clashCluster(List<String> codes) {
    if (codes.length == 1) return _courseRow(codes.single, mandatory: false);
    final warning = AppDesign.warning(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            spacing: 6,
            children: [
              Icon(Icons.warning_amber_rounded, size: 15, color: warning),
              Expanded(
                child: Text(
                  'These can clash. Drag the one you want most to the top',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: warning),
                ),
              ),
            ],
          ),
        ),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: codes.length,
          onReorderItem: (oldIndex, newIndex) => _ctrl.moveOptionalCourse(
            codes[oldIndex],
            beforeCode: codes[newIndex],
          ),
          itemBuilder: (context, i) => _courseRow(codes[i], mandatory: false, dragIndex: i),
        ),
      ],
    );
  }

  Future<void> _generateTimetables() async {
    _tabs.animateTo(1);
    _compareSelection.value = const {};
    _shown.value = 0;
    _against.value = null;
    _tileKeys.clear();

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
