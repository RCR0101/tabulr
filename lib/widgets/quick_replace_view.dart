import 'common/section_actions.dart';
import '../services/core/registration.dart';
import '../utils/course_utils.dart';
import 'package:flutter/material.dart';

import '../models/course.dart';
import '../models/timetable.dart';
import '../services/core/clash_detector.dart';
import '../services/core/course_comparison_service.dart';
import '../services/core/timetable_repair_service.dart';
import '../services/core/timetable_service.dart';
import '../services/data/discipline_electives_service.dart';
import '../services/data/humanities_electives_service.dart';
import '../services/data/profile_service.dart';
import '../services/ui/secure_logger.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';
import 'common/app_button.dart';
import 'common/app_search_field.dart';
import 'common/empty_state_widget.dart';
import 'common/tabulr_surface.dart';
import 'timetable_widget.dart';
import 'timetable/course_palette.dart';
import 'week_print.dart';
import 'common/tabulr_mark.dart';
import '../utils/course_search.dart';

enum _Mode { section, course }

enum _Pool { all, shortlist, humanities, discipline }

/// For when a section fills up or a course has to go: lists the ways out, least
/// disruptive first.
class QuickReplaceView extends StatefulWidget {
  final Registration? registration;
  final ({String code, String id})? initialRepair;

  const QuickReplaceView({
    super.key,
    this.initialRepair,
    this.registration,
    required this.availableCourses,
    required this.selectedSections,
    required this.onApply,
    this.creditBasis = CreditBasis.units,
    this.shortlist = const {},
    this.backups = const {},
    this.onBackupsChanged,
  });

  final List<Course> availableCourses;
  final List<SelectedSection> selectedSections;

  /// Puts the new week on the timetable. False when the editor refused it.
  final bool Function(List<SelectedSection> newSections) onApply;
  final CreditBasis creditBasis;
  final Set<String> shortlist;

  /// By course: what to take instead if it fills up, first choice first.
  final Map<String, List<String>> backups;

  /// Null where backups can't be saved.
  final void Function(String courseCode, List<String> backups)?
  onBackupsChanged;

  @override
  State<QuickReplaceView> createState() => _QuickReplaceViewState();
}

class _QuickReplaceViewState extends State<QuickReplaceView> {
  /// The week as it was on opening. The live list changes under us on apply.
  late final List<SelectedSection> _before = List.of(widget.selectedSections);
  late final Map<String, Course> _byCode = {
    for (final c in widget.availableCourses) c.courseCode: c,
  };

  late final Map<String, List<String>> _backups = {...widget.backups};

  Course? _course;
  _Mode _mode = _Mode.section;

  /// Sections the student says are full.
  final Set<String> _full = {};

  /// The course to take instead, in [_Mode.course].
  Course? _candidate;

  /// Null while they are being worked out.
  List<TimetableRepairPlan>? _plans = const [];
  TimetableRepairPlan? _plan;
  int _planSeq = 0;
  bool _limited = false;
  Set<String> _unlock = const {};

  bool _keepFreeDays = true;
  bool _keepInstructors = true;
  final Set<String> _locked = {};

  final _search = TextEditingController();
  _Pool _pool = _Pool.all;

  /// Every course that could stand in for [_course], closest timings first.
  List<Course> _similar = const [];
  Set<String>? _fitting;
  int _fitSeq = 0;

  /// Codes in each elective pool, or null until loaded.
  Set<String>? _humanities;
  Set<String>? _discipline;
  bool _poolsFailed = false;

  @override
  void initState() {
    super.initState();
    _loadPools();
    final repair = widget.initialRepair;
    if (repair != null && _before.any((s) =>
        s.courseCode == repair.code && s.sectionId == repair.id)) {
      _course = _byCode[repair.code];
      _full.add(repair.id);
      _replan();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadPools() async {
    try {
      final service = DisciplineElectivesService();
      final huels = await HumanitiesElectivesService().getAllHumanitiesElectives(
        widget.availableCourses,
      );
      final profile = await ProfileService().load();
      final mine = [
        for (final b in [profile.primaryBranch, profile.secondaryBranch])
          if (b != null && b.isNotEmpty) b,
      ];
      final dels = <String>{};
      for (final branch in mine) {
        for (final e in await service.getDisciplineElectives(branch)) {
          dels.add(e.courseCode);
        }
      }
      if (!mounted) return;
      setState(() {
        _humanities = {for (final c in huels) c.courseCode};
        _discipline = dels;
      });
    } catch (e) {
      SecureLogger.warning('QuickReplace', 'Failed to load elective pools', {
        'error': e.toString(),
      });
      if (mounted) setState(() => _poolsFailed = true);
    }
  }

  List<SelectedSection> _sectionsOf(Course course) => [
    for (final s in _before)
      if (s.courseCode == course.courseCode) s,
  ];

  /// Courses on the timetable that have sections. A project printed without any
  /// has nothing to replace and can't move.
  Set<String> get _withSections => {
    for (final s in _before)
      if (_byCode[s.courseCode]?.sections.isNotEmpty ?? false) s.courseCode,
  };

  void _pickCourse(Course? course) {
    setState(() {
      _course = course;
      _full.clear();
      _candidate = null;
      _locked.clear();
      _search.clear();
      _similar = const [];
      _fitting = null;
      _fitSeq++;
      if (course != null) {
        if (_backupsOf(course).isNotEmpty) _mode = _Mode.course;
        final mine = _sectionsOf(course);
        // One section means there is nothing to ask.
        if (mine.length == 1) _full.add(mine.single.sectionId);
      }
    });
    _replan();
    if (course != null && _mode == _Mode.course) _findReplacements();
  }

  void _setMode(_Mode mode) {
    setState(() {
      _mode = mode;
      _candidate = null;
    });
    _replan();
    if (mode == _Mode.course && _similar.isEmpty) _findReplacements();
  }

  Future<void> _findReplacements() async {
    final course = _course;
    if (course == null) return;
    final seq = ++_fitSeq;
    final onGrid = {for (final s in _before) s.courseCode};
    final pool = [
      for (final c in widget.availableCourses)
        if (c.sections.isNotEmpty &&
            c.offersBasis(widget.creditBasis) &&
            !onGrid.contains(c.courseCode))
          c,
    ];
    setState(() {
      _similar = [
        for (final c in CourseComparisonService.findSimilarCourses(
          course,
          pool,
          limit: pool.length,
        ))
          c.course,
      ];
    });
    final fitting = await ClashDetector.coursesThatFit(
      pool,
      [
        for (final s in _before)
          if (s.courseCode != course.courseCode) s,
      ],
      widget.availableCourses,
      cancelled: () => !mounted || seq != _fitSeq,
    );
    if (fitting != null) setState(() => _fitting = fitting);
  }

  /// Works out the ways to make the change now described, best first.
  Future<void> _replan() async {
    final seq = ++_planSeq;
    final course = _course;
    final candidate = _candidate;
    final ready =
        course != null &&
        (_mode == _Mode.section ? _full.isNotEmpty : candidate != null);
    setState(() {
      _beforeVisible = false;
      _limited = false;
      _unlock = const {};
      _plan = null;
      _plans = ready ? null : const [];
    });
    if (!ready) return;
    // Let the tap paint first: the search runs on this thread.
    await Future<void>.delayed(const Duration(milliseconds: 16));
    if (!mounted || seq != _planSeq) return;
    final preferences = TimetableRepairPreferences(
      preserveFreeDays: _keepFreeDays,
      preserveInstructors: _keepInstructors,
      lockedCourseCodes: _locked,
      closed: widget.registration?.closed ?? const {},
      registered: widget.registration?.locked ?? const {},
    );
    final plans =
        _mode == _Mode.section
            ? TimetableRepairService.planSectionRepair(
              currentSections: _before,
              availableCourses: widget.availableCourses,
              courseCode: course.courseCode,
              unavailableSectionIds: _full,
              onLimit: () => _limited = true,
              onUnlockSuggestion: (codes) => _unlock = codes,
              preferences: preferences,
            )
            : TimetableRepairService.planCourseReplacement(
              currentSections: _before,
              availableCourses: widget.availableCourses,
              sourceCourseCode: course.courseCode,
              replacementCourse: candidate!,
              creditBasis: widget.creditBasis,
              preferences: preferences,
            );
    setState(() {
      _plans = plans;
      _plan = plans.firstOrNull;
    });
  }

  void _apply() {
    if (_before.length != widget.selectedSections.length ||
        !_before.asMap().entries.every((e) => identical(e.value, widget.selectedSections[e.key]))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your week changed. Reopen Replace to review it.')),
      );
      return;
    }
    final course = _course!;
    final taken = _mode == _Mode.course ? _candidate : null;
    if (!widget.onApply(_plan!.newSections)) return;
    // The rest still stand in, now for the backup itself.
    final rest = [
      for (final code in _backupsOf(course))
        if (code != taken?.courseCode) code,
    ];
    if (taken != null && rest.isNotEmpty) {
      widget.onBackupsChanged?.call(taken.courseCode, rest);
    }
    Navigator.of(context).pop();
  }

  List<String> _backupsOf(Course course) =>
      _backups[course.courseCode] ?? const [];

  void _toggleBackup(Course backup) {
    final course = _course!;
    final list = [..._backupsOf(course)];
    if (!list.remove(backup.courseCode)) list.add(backup.courseCode);
    setState(() => _backups[course.courseCode] = list);
    widget.onBackupsChanged!(course.courseCode, list);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth >= 900) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: (box.maxWidth * 0.36).clamp(380.0, 520.0),
                    child: Column(
                      children: [
                        Expanded(child: _buildChoices()),
                        if (_plan != null) _buildApplyBar(),
                      ],
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: _buildWeek()),
                ],
              );
            }
            final count = (_plan?.newSections ?? _before).map((s) => s.courseCode).toSet().length;
            return Column(
              children: [
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: () {
                      FocusScope.of(context).unfocus();
                      setState(() { _preview = !_preview; _beforeVisible = false; });
                    },
                    icon: Icon(_preview ? Icons.arrow_back : Icons.calendar_view_week_rounded, size: 18),
                    label: Text(_preview ? 'Back to options' : 'Week preview · $count'),
                  ),
                ),
                Expanded(child: IndexedStack(
                  index: _preview ? 1 : 0,
                  sizing: StackFit.expand,
                  children: [_buildChoices(), if (_preview) _buildWeek()],
                )),
                if (_plan != null) _buildApplyBar(),
              ],
            );
          },
        ),
      );
  }

  Widget _buildApplyBar() {
    final n = _plan!.changes.length;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '$n section ${n == 1 ? 'change' : 'changes'}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            AppButton(
              label: _beforeVisible ? 'Review changes' : 'Use this week',
              icon: _beforeVisible ? Icons.compare_arrows : Icons.check_rounded,
              onTap: _beforeVisible ? () => setState(() => _beforeVisible = false) : _apply,
            ),
          ],
        ),
      ),
    );
  }

  bool _beforeVisible = false;
  bool _preview = false;
  Widget _buildWeek() {
    final sections = _beforeVisible ? _before : _plan?.newSections ?? _before;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: _plan == null
              ? const Text('Your week now')
              : SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Before')),
                    ButtonSegment(value: false, label: Text('After')),
                  ],
                  selected: {_beforeVisible},
                  onSelectionChanged: (s) => setState(() => _beforeVisible = s.single),
                ),
        ),
        Expanded(
          child: TimetableWidget(
            timetableSlots: TimetableService().generateTimetableSlots(
              sections,
              widget.availableCourses,
            ),
            comparisonPalette: CoursePalette.comparison(context, [..._before, ...?_plan?.newSections]),
            // Before and After have their hours in the same places.
            roomFor: TimetableService().generateTimetableSlots(
              [..._before, ...?_plan?.newSections],
              widget.availableCourses,
            ),
            selectedSections: sections,
            availableCourses: widget.availableCourses,
            readOnly: true,
          ),
        ),
      ],
    );
  }

  // -- Left side --

  Widget _buildChoices() {
    final course = _course;
    if (course == null) return _buildCoursePicker();

    final courses = _mode == _Mode.course ? _visibleReplacements : const <Course>[];
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          sliver: SliverToBoxAdapter(child: _buildQuestion(course)),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          sliver:
              _mode == _Mode.section
                  ? SliverToBoxAdapter(child: _buildPlans())
                  : courses.isEmpty
                  ? SliverToBoxAdapter(
                    child: EmptyStateWidget(
                      icon: Icons.search_off,
                      title: 'No courses found',
                      subtitle:
                          _pool == _Pool.all
                              ? 'Try a different code or name.'
                              : 'Try All courses, or a different search.',
                    ),
                  )
                  : SliverList.builder(
                    itemCount: courses.length,
                    itemBuilder: (context, i) => _buildReplacement(courses[i]),
                  ),
        ),
      ],
    );
  }

  Widget _buildCoursePicker() {
    final theme = Theme.of(context);
    final codes = _withSections;
    if (codes.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.swap_horiz,
        title: 'Nothing to replace',
        subtitle: 'None of your courses has sections to choose from.',
      );
    }
    final palette = CoursePalette.comparison(context, _before);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
          child: Text(
            'Which course needs changing?',
            style: theme.textTheme.titleMedium,
          ),
        ),
        if (widget.onBackupsChanged != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: Text(
              'Before registration, open an elective here to save backups for '
              'it. If it fills up, they will be waiting at the top.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppDesign.muted(context),
              ),
            ),
          ),
        for (final code in codes)
          if (_byCode[code] case final course?)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TabulrSurface(
                child: ListTile(
                  minLeadingWidth: 3,
                  leading: Container(width: 3, height: 40, color: palette.colorFor(code)),
                  title: Text(course.courseTitle),
                  subtitle: Text(
                    [
                      code,
                      _sectionsOf(course).map((s) => s.sectionId).join(', '),
                      if (_backupsOf(course).length case final n when n > 0)
                        '$n ${n == 1 ? 'backup' : 'backups'}',
                    ].join(' · '),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _pickCourse(course),
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildQuestion(Course course) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TabulrSurface(
          child: ListTile(
            title: Text(course.courseTitle),
            subtitle: Text(course.courseCode),
            trailing: TextButton(
              onPressed: () => _pickCourse(null),
              child: const Text('Change'),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text('Change section or course?', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        SegmentedButton<_Mode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: _Mode.section, label: Text('Section')),
            ButtonSegment(value: _Mode.course, label: Text('Course')),
          ],
          selected: {_mode},
          onSelectionChanged: (s) => _setMode(s.first),
        ),
        const SizedBox(height: 12),
        if (_mode == _Mode.section) ...[
          if (_sectionsOf(course).length > 1) ...[
            Text('Which one is full?', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in _sectionsOf(course))
                  FilterChip(
                    label: Text('${_kind(s.section.type)} ${s.sectionId}'),
                    selected: _full.contains(s.sectionId),
                    onSelected: (on) => _markFull(s.sectionId, on),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          _buildAlsoFull(course),
        ] else ...[
          AppSearchField(
            controller: _search,
            hint: 'Course code or name',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (pool, label) in const [
                (_Pool.all, 'All courses'),
                (_Pool.shortlist, 'My shortlist'),
                (_Pool.humanities, 'Humanities electives'),
                (_Pool.discipline, 'My branch electives'),
              ])
                if (pool != _Pool.shortlist || widget.shortlist.isNotEmpty)
                ChoiceChip(
                  label: Text(label),
                  selected: _pool == pool,
                  onSelected: (_) => setState(() => _pool = pool),
                ),
            ],
          ),
          if (_poolNote case final note?) ...[
            const SizedBox(height: 8),
            Text(
              note,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppDesign.muted(context),
              ),
            ),
          ],
          const SizedBox(height: 4),
        ],
        _buildKeep(course),
      ],
    );
  }

  String? get _poolNote {
    if (_pool == _Pool.all || _pool == _Pool.shortlist) return null;
    if (_poolsFailed) {
      return 'Elective lists could not be loaded. Showing no courses.';
    }
    if (_humanities == null) return 'Loading elective lists…';
    if (_pool == _Pool.discipline && _discipline!.isEmpty) {
      return 'Add your branch in your profile to see its electives.';
    }
    return null;
  }

  void _markFull(String sectionId, bool full) {
    setState(() => full ? _full.add(sectionId) : _full.remove(sectionId));
    _replan();
  }

  /// Alternatives ruled out from the results, with the way back.
  Widget _buildAlsoFull(Course course) {
    final mine = {for (final s in _sectionsOf(course)) s.sectionId};
    final others = _full.difference(mine);
    if (others.isEmpty) return const SizedBox.shrink();
    return Row(
      children: [
        Expanded(child: Text('Also full: ${others.join(', ')}')),
        TextButton(
          onPressed: () {
            setState(() => _full.removeAll(others));
            _replan();
          },
          child: const Text('Reset'),
        ),
      ],
    );
  }

  Widget _buildKeep(Course course) {
    final others = _withSections..remove(course.courseCode);
    void change(VoidCallback update) {
      setState(update);
      _replan();
    }

    return ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 4),
      childrenPadding: const EdgeInsets.only(bottom: 8),
      shape: const Border(),
      backgroundColor: Colors.transparent,
      collapsedBackgroundColor: Colors.transparent,
      title: const Text('What should stay the same?'),
      subtitle:
          _locked.isEmpty ? null : Text('Not moving ${_locked.join(', ')}'),
      children: [
        SwitchListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: const Text('Try to keep my free days'),
          value: _keepFreeDays,
          onChanged: (v) => change(() => _keepFreeDays = v),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: const Text('Try to keep my instructors'),
          value: _keepInstructors,
          onChanged: (v) => change(() => _keepInstructors = v),
        ),
        if (others.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Never move'),
                  for (final code in others)
                    FilterChip(
                      label: Text(code),
                      selected: _locked.contains(code),
                      onSelected:
                          (on) => change(
                            () => on ? _locked.add(code) : _locked.remove(code),
                          ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // -- Ways to do it --

  Widget _buildPlans() {
    final plans = _plans;
    if (plans == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: TileLoader()),
      );
    }
    if (plans.isEmpty) {
      if (_mode == _Mode.section && _full.isEmpty) {
        return const SizedBox.shrink();
      }
      return Column(children: [
        EmptyStateWidget(
          icon: Icons.event_busy_outlined,
          title: _limited ? 'Search limit reached' : 'No fit found',
          subtitle: _unlock.isEmpty ? _whyNothingFits : 'A repair is possible if ${_unlock.join(', ')} can move.',
        ),
        if (_unlock.isNotEmpty)
          TextButton(
            onPressed: () {
              _locked.removeAll(_unlock);
              _replan();
            },
            child: Text('Unlock ${_unlock.join(', ')} and review'),
          ),
      ]);
    }
    return Column(children: [
      if (_limited) const Text('Search limit reached. More options may exist.'),
      for (final p in plans) _buildPlan(p),
    ]);
  }

  String get _whyNothingFits {
    final course = _course!;
    if (_mode == _Mode.section) {
      for (final s in _sectionsOf(course)) {
        if (_full.contains(s.sectionId) &&
            !course.sections.any(
              (o) =>
                  o.type == s.section.type && !_full.contains(o.sectionId),
            )) {
          return 'No other ${_kind(s.section.type).toLowerCase()} section is left. Try swapping the course.';
        }
      }
    }
    if (ClashDetector.detectClashes(
      [
        for (final s in _before)
          if (s.courseCode != course.courseCode) s,
      ],
      widget.availableCourses,
    ).any((c) => c.severity == ClashSeverity.error)) {
      return 'Your other courses already clash with each other. Fix that first.';
    }
    if (_locked.isNotEmpty) return 'Try letting one of your other courses move.';
    return 'No fit found within two extra moves. Try swapping the course.';
  }

  Widget _buildPlan(TimetableRepairPlan plan) {
    final theme = Theme.of(context);
    final selected = identical(plan, _plan);
    // The dropped course is already named above the list.
    final asked = plan.changes.where((c) => c.requested && c.toSectionId != null);
    final moved = plan.collateralChanges;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        selected: selected,
        child: TabulrSurface(
          level:
              selected ? TabulrSurfaceLevel.raised : TabulrSurfaceLevel.panel,
          onTap: () => setState(() { _plan = plan; _beforeVisible = false; }),
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                size: 20,
                color:
                    selected
                        ? theme.colorScheme.primary
                        : AppDesign.muted(context),
              ),
              const SizedBox(width: 10),
              // The words beside it say the same, so it is silent.
              WeekPrint(
                sections: plan.newSections,
                compareWith: _before,
                comparisonPalette: CoursePalette.comparison(context, [..._before, ...plan.newSections]),
                tile: const Size(9, 6),
                semanticLabel: '',
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final c in asked) _buildNewSection(plan, c),
                    const SizedBox(height: 4),
                    if (moved.isEmpty)
                      _note(
                        Icons.check_circle_outline,
                        'Nothing else moves',
                        AppDesign.success(context),
                      )
                    else
                      for (final c in moved)
                        _note(
                          Icons.swap_horiz_rounded,
                          'Also moves ${c.courseCode} ${c.fromSectionId} to '
                          '${c.toSectionId}${_when(plan, c)}',
                          AppDesign.warning(context),
                        ),
                    for (final day in plan.lostFreeDays)
                      _note(
                        Icons.event_busy_outlined,
                        '${getDayName(day)} is no longer free',
                        AppDesign.warning(context),
                      ),
                    for (final c in plan.changes.where((c) => c.instructorChanged))
                      _note(
                        Icons.person_outline,
                        '${c.courseCode} · ${c.fromInstructor} → ${c.toInstructor}',
                        AppDesign.muted(context),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Section _sectionIn(TimetableRepairPlan plan, TimetableRepairChange change) =>
      plan.newSections
          .firstWhere(
            (s) =>
                s.courseCode == change.courseCode &&
                s.sectionId == change.toSectionId,
          )
          .section;

  String _when(TimetableRepairPlan plan, TimetableRepairChange change) {
    final times = TimeSlotInfo.compactSchedule(
      _sectionIn(plan, change).schedule,
      longDays: true,
    );
    return times.isEmpty ? '' : ' ($times)';
  }

  Widget _buildNewSection(
    TimetableRepairPlan plan,
    TimetableRepairChange change,
  ) {
    final theme = Theme.of(context);
    final section = _sectionIn(plan, change);
    final times = TimeSlotInfo.compactSchedule(
      section.schedule,
      longDays: true,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_kind(section.type)} ${section.sectionId}',
                  style: theme.textTheme.titleSmall,
                ),
                Text(times.isEmpty ? 'No fixed time' : times),
                SectionFacts(section,
                  style: theme.textTheme.bodySmall?.copyWith(color: AppDesign.muted(context))),
              ],
            ),
          ),
          Column(children: [
            SectionPinButton(change.courseCode, section.sectionId),
            if (_mode == _Mode.section)
              TextButton(
                onPressed: () => _markFull(section.sectionId, true),
                child: const Text('Mark full'),
              ),
          ]),
        ],
      ),
    );
  }

  Widget _note(IconData icon, String text, Color color) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: TextStyle(fontSize: 13, color: color)),
        ),
      ],
    ),
  );

  static String _kind(SectionType type) => switch (type) {
    SectionType.L => 'Lecture',
    SectionType.T => 'Tutorial',
    SectionType.P => 'Practical',
  };

  // -- Swapping the course --

  /// Backups lead, in the order they were saved. Then courses that fit as they
  /// are; each half stays closest first.
  List<Course> get _visibleReplacements {
    final q = _search.text.trim().toLowerCase();
    final pool = switch (_pool) {
      _Pool.all => null,
      _Pool.shortlist => widget.shortlist,
      _Pool.humanities => _humanities ?? const <String>{},
      _Pool.discipline => _discipline ?? const <String>{},
    };
    final shown = [
      for (final c in _similar)
        if ((pool == null || pool.contains(c.courseCode)) &&
            (q.isEmpty ||
                courseMatches(c.courseCode, c.courseTitle, q)))
          c,
    ];
    final saved = _backupsOf(_course!);
    final backups = [
      for (final code in saved) ...shown.where((c) => c.courseCode == code),
    ];
    shown.removeWhere((c) => saved.contains(c.courseCode));
    final fitting = _fitting;
    if (fitting == null) return [...backups, ...shown];
    return [
      ...backups,
      ...shown.where((c) => fitting.contains(c.courseCode)),
      ...shown.where((c) => !fitting.contains(c.courseCode)),
    ];
  }

  Widget _buildReplacement(Course course) {
    final theme = Theme.of(context);
    final open = _candidate?.courseCode == course.courseCode;
    final amount = course.variantOn(widget.creditBasis)?.amount;
    final fits = _fitting?.contains(course.courseCode);
    final backup = _backupsOf(_course!).indexOf(course.courseCode) + 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TabulrSurface(
            level: open ? TabulrSurfaceLevel.raised : TabulrSurfaceLevel.panel,
            child: ListTile(
              title: Text(course.courseTitle),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      course.courseCode,
                      if (amount != null)
                        '${wholeOrDecimal(amount)} '
                            '${widget.creditBasis.label}',
                    ].join(' · '),
                    style: theme.textTheme.bodySmall,
                  ),
                  if (backup > 0)
                    _note(
                      Icons.bookmark_rounded,
                      'Backup $backup',
                      theme.colorScheme.primary,
                    ),
                  if (fits != null)
                    fits
                        ? _note(
                          Icons.check_circle_outline,
                          'Fits your week',
                          AppDesign.success(context),
                        )
                        : _note(
                          Icons.swap_horiz_rounded,
                          'Clashes unless something else moves',
                          AppDesign.warning(context),
                        ),
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.onBackupsChanged != null)
                    IconButton(
                      onPressed: () => _toggleBackup(course),
                      tooltip:
                          backup > 0 ? 'Remove backup' : 'Save as a backup',
                      icon: Icon(
                        backup > 0
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_add_outlined,
                      ),
                    ),
                  Icon(
                    open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                  ),
                ],
              ),
              onTap: () {
                setState(() => _candidate = open ? null : course);
                _replan();
              },
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 0, 0),
              child: _buildPlans(),
            ),
        ],
      ),
    );
  }
}
