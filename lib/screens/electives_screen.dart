import '../services/data/student_features.dart';
import '../widgets/common/app_button_styles.dart';
import 'dart:async';
import '../utils/course_search.dart';
import '../utils/course_code.dart';

import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../models/course.dart';
import '../models/elective_pool.dart';
import '../models/timetable_selection_link.dart';
import '../models/timetable.dart';
import '../services/core/degree_audit_loader.dart';
import '../services/core/elective_fit.dart';
import '../services/core/sample_timetable_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/cgpa_service.dart';
import '../services/data/branch_structure_service.dart';
import '../services/data/course_data_service.dart';
import '../services/data/course_descriptions.dart';
import '../services/data/discipline_electives_service.dart';
import '../services/data/humanities_electives_service.dart';
import '../services/data/open_electives_service.dart';
import '../services/data/profile_service.dart';
import '../services/data/config_service.dart';
import '../widgets/auto_load_cdc_dialog.dart';
import '../services/data/student_batch.dart';
import '../services/data/user_settings_service.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/secure_logger.dart';
import '../services/ui/toast_service.dart';
import '../utils/branch_constants.dart';
import '../utils/course_utils.dart';
import '../utils/design_constants.dart';
import '../widgets/common/app_tab_bar.dart';
import '../utils/error_messages.dart';
import '../utils/page_transitions.dart';
import '../widgets/app_tools.dart';
import '../widgets/command_palette.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/app_dropdown.dart';
import '../widgets/common/app_menu_choice.dart';
import '../widgets/common/app_search_field.dart';
import '../widgets/common/section_header.dart';
import '../widgets/common/short_page.dart';
import '../widgets/common/deferred_screen.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/elective_course_list.dart';
import '../widgets/elective_progress_summary.dart';
import '../widgets/error_dialog.dart';
import '../utils/page_info_helper.dart';
import 'course_catalog_screen.dart' deferred as course_catalog_screen;
import 'elective_finder_screen.dart';
import 'elective_shortlist_screen.dart';
import '../widgets/degree_card.dart';

/// Per-pool results. Each tab loads on first view and then only when the shared
/// branch/semester selection changes, so switching tabs is instant.
class _PoolState {
  List<Course> courses = const [];
  bool loading = false;
  bool loaded = false;
  String error = '';
  String query = '';

  /// Electives that exist for the branch but are not offered this semester.
  /// Discipline only; shown as a footnote rather than hidden silently.
  int unavailable = 0;

  /// Which branch and semester the results are for. A slow answer for the last
  /// choice must not appear under the new one.
  int turn = 0;

  void reset() {
    turn++;
    loading = false;
    courses = const [];
    loaded = false;
    error = '';
    unavailable = 0;
  }
}

/// One browser for all three elective pools, sharing the branch and semester.
class ElectivesScreen extends StatefulWidget {
  /// Set when opened from the editor, so Add and Remove write to its timetable.
  /// Null elsewhere: read-only.
  final TimetableSelectionLink? selectionLink;

  /// Which tab to open on. Kept so entry points can still be pool-specific.
  final ElectivePool initialPool;

  const ElectivesScreen({
    super.key,
    this.selectionLink,
    this.initialPool = ElectivePool.discipline,
  });

  @override
  State<ElectivesScreen> createState() => _ElectivesScreenState();
}

class _ElectivesScreenState extends State<ElectivesScreen>
    with SingleTickerProviderStateMixin, WatchStudentFeatures {
  // `late final` because these services touch Firebase on construction; first
  // use is inside _loadInitialData's guard.
  late final _disciplineService = DisciplineElectivesService();
  late final _humanitiesService = HumanitiesElectivesService();
  late final _openService = OpenElectivesService();
  late final _courseData = CourseDataService();
  late final _branchStructure = BranchStructureService();

  /// Null in tests, where Firebase isn't up.
  UserSettingsService? _settings;

  late final TabController _tabs;
  final _search = TextEditingController();
  CourseDescriptions _about = CourseDescriptions.empty;

  /// Courses the search found by what they cover, and where it says so.
  final Map<String, String> _covers = {};

  List<BranchInfo> _branches = const [];
  List<Course> _catalog = const [];

  BranchInfo? _primary;
  BranchInfo? _secondary;
  String? _semester;

  bool _loading = true;
  bool _selectionExpanded = false;
  String _loadError = '';
  StreamSubscription<Campus>? _campusSub;

  // Bumped per load; a stale campus-change reload that finishes late compares
  // unequal and drops its result instead of overwriting fresher data.
  int _loadSeq = 0;

  final _pools = {for (final p in ElectivePool.values) p: _PoolState()};

  /// Hide electives that clash with the student's core courses.
  bool _hideCoreClashes = true;

  /// The CDCs for the chosen branch(es) and semester. Each entry is one
  /// requirement: the running courses that meet it.
  List<List<Course>> _coreCourses = const [];

  /// Dropped whenever the timetable or the core courses change.
  ElectiveFit? _fitCache;

  /// Why each course can't be taken, worked out as rows need it.
  final Map<String, String?> _blocked = {};

  /// Only shortlisted courses in the list.
  bool _onlyShortlist = false;

  /// The student's own progress, or null until it loads or when they have no
  /// record or branch to measure.
  LoadedDegreeAudit? _progress;

  int? _recordRevision;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Runs when the tab is shown again: the grades may have changed meanwhile.
    if (TickerMode.valuesOf(context).enabled &&
        _recordRevision != CGPAService.revision) {
      _loadProgress();
    }
  }

  Future<void> _loadProgress() async {
    _recordRevision = CGPAService.revision;
    try {
      final loaded = await loadDegreeAudit();
      if (mounted) {
        setState(() {
          _progress = loaded;
          _fitCache = null; // passed courses no longer need room
        });
      }
    } catch (_) {
      // Browsing works without it.
    }
  }

  void _onSelectionRevision() {
    if (mounted) setState(() => _fitCache = null);
  }

  void _onSettings() {
    if (mounted) setState(() {});
  }

  Set<String> get _shortlist => _settings?.electiveShortlist ?? const {};

  bool _passed(String code) => _progress?.record.hasPassed(code) ?? false;

  ElectiveFit get _fit {
    if (_fitCache case final fit?) return fit;
    _blocked.clear();
    return _fitCache = ElectiveFit(
      core: [
        for (final options in _coreCourses)
          if (!options.any((c) => _passed(c.courseCode))) options,
      ],
      selected: widget.selectionLink?.selectedSections ?? const [],
      catalog: _catalog,
    );
  }

  String? _blockedBy(Course course) {
    final fit = _fit;
    return _blocked.putIfAbsent(course.courseCode, () => fit.blockedBy(course));
  }

  ElectivePool get _pool => ElectivePool.values[_tabs.index];
  _PoolState get _current => _pools[_pool]!;

  @override
  void initState() {
    super.initState();
    widget.selectionLink?.revision.addListener(_onSelectionRevision);
    try {
      _settings = UserSettingsService()..addListener(_onSettings);
    } catch (_) {
      // Browsing works without a shortlist.
    }
    _tabs = TabController(
      length: ElectivePool.values.length,
      vsync: this,
      initialIndex: widget.initialPool.index,
    )..addListener(_onTabChanged);
    _loadInitialData();
    CourseDescriptions.load().then((d) {
      if (mounted) setState(() => _about = d);
    });
    _campusSub = CampusService.campusChangeStream.listen(
      (_) => _loadInitialData(),
    );
    CommandPaletteActions.registerTool(AppTool.electives, () => [
      for (final pool in ElectivePool.values)
        CommandPaletteEntry(
          label: 'Show ${pool.label} Electives (${pool.short})',
          subtitle: _pool == pool ? 'Current tab' : 'Switch elective pool',
          icon: pool.icon,
          category: CommandCategory.context,
          keywords: [pool.short, pool.label, 'electives'],
          onSelect: () => _tabs.animateTo(pool.index),
        ),
      CommandPaletteEntry(
        label: _hideCoreClashes ? 'Show electives that clash' : 'Hide electives that clash',
        subtitle: 'With your core courses and timetable',
        icon: _hideCoreClashes ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        category: CommandCategory.context,
        keywords: const ['clash', 'core', 'filter'],
        onSelect: () {
          if (mounted) setState(() => _hideCoreClashes = !_hideCoreClashes);
        },
      ),
      CommandPaletteEntry(
        label: 'Reload electives',
        subtitle: 'Refresh pools and offered sections',
        icon: Icons.refresh_rounded,
        category: CommandCategory.context,
        onSelect: _loadInitialData,
      ),
    ]);
  }

  @override
  void didUpdateWidget(ElectivesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(
      oldWidget.selectionLink?.revision,
      widget.selectionLink?.revision,
    )) {
      oldWidget.selectionLink?.revision.removeListener(_onSelectionRevision);
      widget.selectionLink?.revision.addListener(_onSelectionRevision);
      _fitCache = null;
    }
    if (!identical(oldWidget.selectionLink?.availableCourses,
        widget.selectionLink?.availableCourses)) {
      _loadInitialData();
    }
  }

  @override
  void dispose() {
    CommandPaletteActions.unregisterTool(AppTool.electives);
    _settings?.removeListener(_onSettings);
    widget.selectionLink?.revision.removeListener(_onSelectionRevision);
    _tabs.removeListener(_onTabChanged);
    _tabs.dispose();
    _search.dispose();
    _campusSub?.cancel();
    super.dispose();
  }

  void _onTabChanged() {
    if (_tabs.indexIsChanging) return;
    // The search box is per-pool; restore this tab's own query.
    _search.text = _current.query;
    setState(() {});
    _loadPoolIfNeeded();
  }

  Future<void> _loadInitialData() async {
    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _loadError = '';
    });
    try {
      final branches = await _disciplineService.getAvailableBranches().timeout(
        AppDurations.shortNetworkTimeout,
      );
      // Linked to a timetable: browse that timetable's embedded catalog, so
      // everything offered here is something it can actually accept.
      final catalog = await _courseData.fetchCourses(
        linked: widget.selectionLink?.availableCourses,
      );
      await ProfileService().loadOrThrow();

      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _branches = branches;
        _catalog = catalog;
        _loading = false;
        _prefillFromProfile();
        for (final p in _pools.values) {
          p.reset();
        }
      });
      _loadPoolIfNeeded();
    } catch (e) {
      SecureLogger.error('ELECTIVES', 'Failed to load electives', e);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loadError = getUserFriendlyError('Failed to load electives: $e');
        _loading = false;
      });
    }
  }

  /// Pre-selects the student's saved branches and semester so the screen opens
  /// ready to browse, without overwriting a choice already made.
  void _prefillFromProfile() {
    final profile = ProfileService().cached;
    BranchInfo? byCode(String? code) {
      if (code == null) return null;
      for (final b in _branches) {
        if (b.code == code) return b;
      }
      return null;
    }

    // Or what they said when adding compulsory courses: not asked twice.
    final told = AutoLoadCDCSelector.lastAnswer;
    _primary ??= byCode(profile.primaryBranch) ?? byCode(told?.primaryBranch);
    final secondary = byCode(profile.secondaryBranch ?? told?.secondaryBranch);
    if (_secondary == null && secondary != _primary) _secondary = secondary;
    _semester ??= [
      profile.currentSemester,
      likelySemester(currentStudentBatch(), ConfigService().currentTerm),
    ].firstWhere(
      SemesterConstants.electives.contains,
      orElse: () => SemesterConstants.electives.first,
    );
  }

  /// Selection changed: every pool's results are now stale.
  void _onSelectionChanged() {
    for (final p in _pools.values) {
      p.reset();
    }
    setState(() {});
    _loadPoolIfNeeded();
  }

  bool get _askForDegree =>
      _primary == null && !_selectionExpanded && SetDegreePrompt.canSave;

  bool get _canBrowse => _primary != null && _semester != null;

  /// Resolves the CDC set for the current selection. Cheap after the first
  /// call — BranchStructureService caches — and shared by every pool.
  Future<void> _loadCoreCourses() async {
    _fitCache = null;
    if (_primary == null || _semester == null) {
      _coreCourses = const [];
      return;
    }
    final selection = (_loadSeq, _primary, _secondary, _semester);
    bool current() => mounted && selection == (_loadSeq, _primary, _secondary, _semester);
    try {
      final slots = await _branchStructure
          .getCoreCourseSlots(
            _semester!,
            _primary!.code,
            _semester,
            _secondary?.code,
            batch: clampedStudentBatch(),
          )
          .timeout(AppDurations.shortNetworkTimeout);
      if (!current()) return;
      final byCode = {
        for (final c in _catalog) normalizeCourseCode(c.courseCode): c,
      };
      _coreCourses = [
        for (final slot in slots)
          if ([
                for (final code in slot.options)
                  if (byCode[normalizeCourseCode(code)] case final c?) c,
              ]
              case final running when running.isNotEmpty)
            running,
      ];
    } catch (_) {
      if (!current()) return;
      // Advisory: without the CDC list the clash filter simply has less to
      // check, which must not break browsing.
      _coreCourses = const [];
    }
    _fitCache = null;
  }

  Future<void> _loadPoolIfNeeded() async {
    final pool = _pool;
    final state = _pools[pool]!;
    if (state.loaded || state.loading || !_canBrowse) return;

    final turn = state.turn;
    setState(() {
      state.loading = true;
      state.error = '';
    });

    try {
      await _loadCoreCourses();
      if (!mounted || state.turn != turn) return;
      final (courses, unavailable) = await _fetch(pool);
      if (!mounted || state.turn != turn) return;
      setState(() {
        state.courses = courses;
        state.unavailable = unavailable;
        state.loading = false;
        state.loaded = true;
        if (courses.isEmpty) {
          state.error = 'No ${pool.short} courses found for this selection.';
        }
      });
    } catch (e) {
      if (!mounted || state.turn != turn) return;
      setState(() {
        state.loading = false;
        state.loaded = true;
        state.error =
            'Unable to load ${pool.short} courses right now. Please try again.';
      });
    }
  }

  /// [pool]'s courses the student hasn't passed, fetched if its tab hasn't
  /// been opened.
  Future<List<Course>> _coursesOf(ElectivePool pool) async {
    final state = _pools[pool]!;
    if (!state.loaded || state.error.isNotEmpty) {
      final (courses, unavailable) = await _fetch(pool);
      state
        ..courses = courses
        ..unavailable = unavailable
        ..error = ''
        ..loaded = true;
    }
    return [
      for (final c in state.courses)
        if (!_passed(c.courseCode)) c,
    ];
  }

  CreditBasis get _basis =>
      widget.selectionLink?.creditBasis ??
      SampleTimetableService.basisFor([
        for (final options in _coreCourses) options.first.courseCode,
      ], _catalog);

  Future<void> _openFinder({bool fromShortlist = false}) async {
    final replace = widget.selectionLink?.onReplace;
    final basis = _basis;
    await Navigator.of(context).push(
      FadeSlidePageRoute<void>(
        page: ElectiveFinderScreen(
          fit: _fit,
          catalog: _catalog,
          loadPool: _coursesOf,
          basis: basis,
          shortlist: _shortlist,
          fromShortlist: fromShortlist,
          useLabel: replace == null ? 'Save as new' : 'Use this week',
          onUse:
              replace == null
                  ? (sections, name) => _saveAsNew(sections, name, basis)
                  : (sections, _) async => replace(sections),
        ),
      ),
    );
  }

  /// Stays on the finder, so they can save more than one.
  Future<bool> _saveAsNew(
    List<SelectedSection> sections,
    String name,
    CreditBasis basis,
  ) async {
    try {
      final tt = await SampleTimetableService.saveAsNew(
        sections,
        name,
        basis: basis,
      );
      ToastService.showSuccess('Saved as new timetable "${tt.name}"');
    } catch (e) {
      SecureLogger.error('ELECTIVES', 'Could not save the found week', e);
      if (mounted) {
        ErrorDialog.show(
          context,
          'The timetable could not be saved. Please try again.',
        );
      }
    }
    return false;
  }

  Future<void> _openShortlist() async {
    final degree = await _branchStructure
        .electivePoolsFor([_primary?.code, _secondary?.code])
        .catchError((_) => ElectivePools.empty);
    final pools = ElectivePools(
      cdcs: degree.cdcs.map(normalizeCourseCode).toSet(),
      dels: degree.dels.map(normalizeCourseCode).toSet(),
      huels: degree.huels.map(normalizeCourseCode).toSet(),
    );
    if (!mounted) return;
    final codes = _shortlist;
    final running = [
      for (final c in CourseUtils.filterOutSectionless(_catalog))
        if (codes.contains(c.courseCode)) c,
    ];
    final here = {for (final c in running) c.courseCode};
    Navigator.of(context).push(
      FadeSlidePageRoute<void>(
        page: ElectiveShortlistScreen(
          courses: running,
          notRunning: [
            for (final code in codes)
              if (!here.contains(code)) code,
          ],
          poolOf:
              (c) =>
                  pools.isEmpty
                      ? null
                      : ElectivePool.values
                          .where((p) => pools.contains(p, normalizeCourseCode(c.courseCode)))
                          .firstOrNull,
          blockedBy: _blockedBy,
          besideWeek: widget.selectionLink != null,
          onRemove: (code) => _settings?.toggleShortlisted(code),
          onFind: () => _openFinder(fromShortlist: true),
          basis: _basis,
        ),
      ),
    );
  }

  void _openFullCatalog() {
    Navigator.of(context).push(
      FadeSlidePageRoute<void>(
        page: DeferredScreen(
          load: course_catalog_screen.loadLibrary,
          builder:
              () => course_catalog_screen.CourseCatalogScreen(
                initialPool: _pool,
                initialBranch: _primary?.code,
              ),
        ),
      ),
    );
  }

  /// Returns the pool's courses plus, for Discipline, how many electives exist
  /// for the branch but are not offered this semester.
  Future<(List<Course>, int)> _fetch(ElectivePool pool) async {
    // One already on the timetable stays, or it couldn't be removed from here.
    final onGrid = {
      for (final s in widget.selectionLink?.selectedSections ?? const [])
        s.courseCode,
    };
    final running = {
      for (final c in CourseUtils.filterOutSectionless(_catalog)) c.courseCode,
    };
    final offered =
        _catalog
            .where(
              (c) =>
                  running.contains(c.courseCode) ||
                  onGrid.contains(c.courseCode),
            )
            .toList();
    switch (pool) {
      case ElectivePool.discipline:
        return _disciplineService
            .offeredDisciplineElectives(_primary!.code, _secondary?.code, offered)
            .timeout(AppDurations.networkTimeout);

      case ElectivePool.humanities:
        final courses = await _humanitiesService
            .getHumanitiesElectives(
              _primary!.code,
              _secondary?.code,
              offered,
            )
            .timeout(AppDurations.networkTimeout);
        return (courses, 0);

      case ElectivePool.open:
        final courses = await _openService
            .getOpenElectives(offered, [
              _primary!.code,
              if (_secondary != null) _secondary!.code,
            ])
            .timeout(AppDurations.networkTimeout);
        return (courses, 0);
    }
  }

  List<Course> get _filtered {
    final state = _current;
    final shortlist = _shortlist;
    final base = [
      for (final c in state.courses)
        if ((!_hideCoreClashes || _blockedBy(c) == null) &&
            (!_onlyShortlist || shortlist.contains(c.courseCode)))
          c,
    ];
    _covers.clear();
    if (state.query.isEmpty) return base;
    final q = state.query.toLowerCase();
    final named = <Course>[];
    final covering = <Course>[];
    for (final c in base) {
      if (courseMatches(c.courseCode, c.courseTitle, q)) {
        named.add(c);
      } else if (_about.mention(c.courseCode, q) case final found?) {
        _covers[c.courseCode] = found;
        covering.add(c);
      }
    }
    return [...named, ...covering];
  }

  // ── Selection header ──────────────────────────────────────────────────────

  Widget _buildHeader(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isNarrow = ResponsiveService.isMobile(context);
    if (_askForDegree) return const SizedBox.shrink();
    if (_primary != null && !_selectionExpanded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          children: [
            DegreeCard(
              branches: [_primary!.code, if (_secondary != null) _secondary!.code],
              detail: 'Semester $_semester',
              onChange: () => setState(() => _selectionExpanded = true),
            ),
            if (widget.selectionLink != null) ...[
              const SizedBox(height: 12),
              ElectiveTimetableBanner(selectionLink: widget.selectionLink),
            ],
          ],
        ),
      );
    }

    final fields = <Widget>[
      _field(
        label: 'Branch',
        required: true,
        child: AppDropdown<BranchInfo>(
          isExpanded: true,
          height: _fieldHeight,
          value: _primary,
          hint: Text(_branches.isEmpty ? 'Loading…' : 'Select your branch'),
          items: [
            for (final b in _branches)
              DropdownMenuItem(
                value: b,
                child: Text(
                  branchLabel(b.code),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            _primary = v;
            _selectionExpanded = false;
            if (_secondary == v) _secondary = null;
            _onSelectionChanged();
          },
        ),
      ),
      _field(
        label: 'Second branch',
        trailing:
            _secondary == null
                ? null
                : TextButton(
                  style: AppButtonStyles.inline,
                  onPressed: () {
                    _secondary = null;
                    _selectionExpanded = false;
                    _onSelectionChanged();
                  },
                  child: const Text('Clear'),
                ),
        child: AppDropdown<BranchInfo>(
          isExpanded: true,
          height: _fieldHeight,
          value: _secondary,
          hint: const Text('Optional, for a dual degree'),
          items: [
            for (final b in _branches.where((b) => b != _primary))
              DropdownMenuItem(
                value: b,
                child: Text(
                  branchLabel(b.code),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            _secondary = v;
            _selectionExpanded = false;
            _onSelectionChanged();
          },
        ),
      ),
      _field(
        label: 'Semester',
        // Stays in place but goes inert on Open Electives, so the header does
        // not reflow when switching tabs.
        hint:
            _pool.membershipVariesBySemester
                ? null
                : 'Used to check clashes with your core courses',
        child: AppDropdown<String>(
          isExpanded: true,
          height: _fieldHeight,
          value: _semester,
          items: [
            for (final s in SemesterConstants.electives)
              DropdownMenuItem(value: s, child: Text(s)),
          ],
          // Always live: even where it does not change the pool, it decides
          // which core courses the clash filter compares against.
          onChanged: (v) {
            _semester = v;
            _selectionExpanded = false;
            _onSelectionChanged();
          },
        ),
      ),
    ];

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, 14, 16, isNarrow ? 14 : 16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow.withValues(alpha: 0.6),
        border: Border(
          bottom: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Stacked on a phone, side by side once there is room.
          if (isNarrow)
            for (var i = 0; i < fields.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              fields[i],
            ]
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 4, child: fields[0]),
                const SizedBox(width: 14),
                Expanded(flex: 4, child: fields[1]),
                const SizedBox(width: 14),
                Expanded(flex: 3, child: fields[2]),
              ],
            ),
          if (widget.selectionLink != null) ...[
            const SizedBox(height: 12),
            ElectiveTimetableBanner(selectionLink: widget.selectionLink),
          ],
        ],
      ),
    );
  }

  /// Taller than the app's compact default: these three are the screen's
  /// primary controls, and nothing below them works until they are set.
  static const double _fieldHeight = 46;

  Widget _field({
    required String label,
    required Widget child,
    bool required = false,
    String? hint,
    Widget? trailing,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
                color: scheme.onSurface.withValues(alpha: 0.85),
              ),
            ),
            if (required)
              Text(
                ' *',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                ),
              ),
            const Spacer(),
            if (trailing != null) trailing,
          ],
        ),
        const SizedBox(height: 6),
        child,
        if (hint != null) ...[
          const SizedBox(height: 4),
          Text(
            hint,
            style: TextStyle(
              fontSize: 11,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  /// How much of this pool the degree still needs. Silent while the page is
  /// showing a branch other than the student's own.
  Widget _progressNote(BuildContext context) {
    final p = StudentFeature.audit.enabled ? _progress : null;
    final req = p?.electiveReq;
    if (p == null ||
        req == null ||
        !p.record.isNotEmpty ||
        p.primaryBranch != _primary?.code ||
        p.secondaryBranch != _secondary?.code) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ElectiveProgressSummary(
        pool: _pool,
        audit: p.audit,
        requirements: req,
        compact: true,
      ),
    );
  }

  // ── Results ───────────────────────────────────────────────────────────────

  Widget _buildBody(BuildContext context) {
    final state = _current;

    if (_loadError.isNotEmpty) {
      return EmptyStateWidget(
        icon: Icons.cloud_off_outlined,
        title: "Couldn't load the electives",
        subtitle: _loadError,
        actionLabel: 'Try again',
        actionIcon: Icons.refresh_rounded,
        onAction: _loadInitialData,
      );
    }
    if (_askForDegree) {
      return SetDegreePrompt(
        onReturn: () {
          if (!mounted) return;
          setState(_prefillFromProfile);
          _onSelectionChanged();
        },
        onBrowse: () => setState(() => _selectionExpanded = true),
      );
    }
    if (_primary == null) {
      return _placeholder(
        Icons.alt_route_outlined,
        'Pick a branch to begin',
        'Your electives depend on it. You only need to choose it once.',
      );
    }
    if (state.loading) return const CourseListSkeleton();

    if (state.courses.isEmpty && state.unavailable > 0) {
      return EmptyStateWidget(
        icon: _pool.icon,
        title: 'No discipline electives offered this semester',
        subtitle: 'See all ${state.unavailable} in the course catalog.',
        actionLabel: 'See all in Catalog',
        onAction: _openFullCatalog,
      );
    }
    if (state.courses.isEmpty) {
      return _placeholder(
        _pool.icon,
        'No ${_pool.short} courses',
        state.error.isEmpty ? _pool.blurb : state.error,
      );
    }

    final results = _filtered;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // What this pool is, including the DEL/HUEL-counts-as-OPEL rule.
              _poolNote(context),
              _progressNote(context),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AppButton(
                    label: 'Find electives that fit',
                    icon: Icons.auto_awesome_mosaic_outlined,
                    compact: true,
                    onTap: _openFinder,
                  ),
                  if (_shortlist.isNotEmpty)
                    AppButton(
                      // Short enough to stay beside the other on a phone: on a
                      // line of its own it pushed the list down mid-tap.
                      label: ResponsiveService.isMobile(context)
                          ? 'Compare (${_shortlist.length})'
                          : 'Compare shortlist (${_shortlist.length})',
                      icon: ResponsiveService.isMobile(context)
                          ? null
                          : Icons.star_outline_rounded,
                      variant: AppButtonVariant.secondary,
                      compact: true,
                      onTap: _openShortlist,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              _clashToggle(context),
              Row(
                children: [
                  Expanded(
                    child: AppSearchField(
                      controller: _search,
                      hint: 'Search ${_pool.label.toLowerCase()} by name or topic…',
                      onChanged: (v) => setState(() => state.query = v.trim()),
                    ),
                  ),
                  if (_shortlist.isNotEmpty || _onlyShortlist)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Tooltip(
                        message: 'Only my shortlist',
                        child: FilterChip(
                          avatar: Icon(
                            Icons.star_rounded,
                            size: 16,
                            color: _onlyShortlist ? Theme.of(context).colorScheme.onPrimary : null,
                          ),
                          label: Text('${_shortlist.length}'),
                          showCheckmark: false,
                          selected: _onlyShortlist,
                          onSelected: (on) => setState(() => _onlyShortlist = on),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              ElectiveResultHeader(
                query: state.query,
                count: results.length,
                pool: _pool,
                onlyShortlist: _onlyShortlist,
                unavailable: state.unavailable,
                openCatalog: _openFullCatalog,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child:
              results.isEmpty
                  ? state.query.isEmpty
                      ? _placeholder(
                        _onlyShortlist
                            ? Icons.star_outline_rounded
                            : Icons.event_busy_outlined,
                        _onlyShortlist
                            ? 'No shortlisted ${_pool.short} to show'
                            : 'No ${_pool.short} fits your week',
                        _onlyShortlist
                            ? 'They may be in another tab, or hidden because '
                                'they clash.'
                            : 'Turn off the clash filter above to see each '
                                'one and what it clashes with.',
                      )
                      : _placeholder(
                        Icons.search_off,
                        'Nothing matches "${state.query}"',
                        'Try a course code, or clear the search.',
                      )
                  : ElectiveCourseList(
                    courses: results,
                    catalog: _catalog,
                    covers: _covers,
                    blocked:
                        _hideCoreClashes
                            ? const {}
                            : {
                              for (final c in results)
                                if (_blockedBy(c) case final reason?)
                                  c.courseCode: reason,
                            },
                    shortlist: _shortlist,
                    onShortlist: _settings?.toggleShortlisted,
                    selectionLink: widget.selectionLink,
                  ),
        ),
      ],
    );
  }

  /// Standing explanation of the open pool. Shown for every pool, but it is
  /// Open Electives that genuinely needs it.
  Widget _poolNote(BuildContext context) {
    if (_pool != ElectivePool.open) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.25),
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 15, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _pool.blurb,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.45,
                color: scheme.onSurface.withValues(alpha: 0.75),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// What is being compared: the core courses, the open timetable, both or
  /// neither.
  String get _hidingLabel {
    final hidden =
        _current.courses.where((c) => _blockedBy(c) != null).length;
    if (hidden > 0) return '$_hidingWhat ($hidden hidden)';
    return _hidingWhat;
  }

  String get _hidingWhat {
    final hasTimetable =
        (widget.selectionLink?.selectedSections ?? const []).isNotEmpty;
    final hasCores = _coreCourses.isNotEmpty;
    if (hasCores && hasTimetable) {
      return 'Hiding clashes with your core courses and your timetable';
    }
    if (hasCores) return 'Hiding clashes with your core courses';
    if (hasTimetable) return 'Hiding clashes with your timetable';
    return 'Nothing to clash against yet';
  }

  /// Lets the student see the electives that were being filtered out.
  Widget _clashToggle(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(
            Icons.filter_alt_outlined,
            size: 15,
            color: scheme.onSurface.withValues(alpha: 0.6),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              _hideCoreClashes
                  ? _hidingLabel
                  : 'Showing every course, with what it clashes with',
              style: TextStyle(
                fontSize: 11.5,
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
          Switch(
            value: _hideCoreClashes,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: (v) {
              // Pure client-side filter now, so nothing needs refetching.
              setState(() => _hideCoreClashes = v);
            },
          ),
        ],
      ),
    );
  }

  Widget _placeholder(IconData icon, String title, String body) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      // Scrollable: at 320 px the blurb wraps far enough that a fixed Column
      // overflowed the viewport by ~150 px.
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 40,
              color: scheme.onSurface.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobilePoolTitle() {
    final current = _pool;
    return PopupMenuButton<int>(
      clipBehavior: Clip.antiAlias,
      borderRadius: AppDesign.buttonBorderRadius(context),
      tooltip: 'Switch elective pool',
      menuPadding: const EdgeInsets.symmetric(vertical: 4),
      onSelected: (index) => _tabs.animateTo(index),
      itemBuilder:
          (context) => [
            for (final (index, pool) in ElectivePool.values.indexed)
              AppMenuChoice(value: index, label: pool.label, icon: pool.icon, selected: pool == current),
          ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              current.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.expand_more_rounded, size: 20),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveService.isMobile(context);
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: isMobile ? null : 'Electives',
        titleWidget: isMobile ? _buildMobilePoolTitle() : null,
        actions: [PageInfoHelper.infoButton(context, PageInfoHelper.electives)],
        bottom:
            isMobile
                ? null
                : AppTabBar(
                  controller: _tabs,
                  tabs: [
                    for (final p in ElectivePool.values)
                      Tab(text: p.label),
                  ],
                ),
      ),
      body: _loading
          ? const CourseListSkeleton()
          : ShortPage(
              minHeight: isMobile
                  ? MediaQuery.textScalerOf(context).scale(660)
                  : 540,
              child: Column(
                children: [
                  AnimatedSwitcher(
                    duration: AppDesign.motionStandard,
                    switchInCurve: AppDesign.curveStandard,
                    switchOutCurve: AppDesign.curveStandard,
                    child: KeyedSubtree(
                      key: ValueKey((_primary == null, _selectionExpanded)),
                      child: _buildHeader(context),
                    ),
                  ),
                  Expanded(child: _buildBody(context)),
                ],
              ),
            ),
    );
  }
}

/// Keeps the catalogue link reachable even for long searches and large type.
class ElectiveResultHeader extends StatelessWidget {
  const ElectiveResultHeader({
    super.key,
    required this.query,
    required this.count,
    required this.pool,
    required this.onlyShortlist,
    required this.unavailable,
    required this.openCatalog,
  });

  final String query;
  final int count;
  final ElectivePool pool;
  final bool onlyShortlist;
  final int unavailable;
  final VoidCallback openCatalog;

  @override
  Widget build(BuildContext context) {
    final title = query.isNotEmpty
        ? '$count ${count == 1 ? 'match' : 'matches'}'
        : onlyShortlist
        ? '$count on your shortlist'
        : '$count ${pool.short} course${count == 1 ? '' : 's'}';
    return SectionHeader(
      padding: EdgeInsets.zero,
      title: title,
      subtitle: unavailable > 0 ? '$unavailable not offered this sem' : null,
      trailing: TextButton.icon(
        onPressed: openCatalog,
        icon: const Icon(Icons.library_books_outlined, size: 14),
        label: Text(
          unavailable > 0 ? 'See all in Catalog' : 'Course Catalog',
          style: const TextStyle(fontSize: 12),
        ),
        style: AppButtonStyles.barAction,
      ),
    );
  }
}
