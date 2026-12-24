import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, listEquals;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/app_constants.dart';
import '../utils/web_utils.dart' as web_utils;
import '../models/course.dart';
import '../utils/page_transitions.dart';
import '../models/timetable.dart';
import '../models/credit_mix.dart';
import '../models/elective_pool.dart';
import '../models/export_options.dart';
import '../services/data/branch_structure_service.dart';
import '../services/data/profile_service.dart';
import '../services/core/timetable_service.dart';
import '../utils/course_utils.dart';
import '../services/ui/export_service.dart';
import '../services/data/calendar_feed_service.dart';
import '../services/data/config_service.dart';
import '../services/ui/secure_logger.dart';
import '../services/data/auth_service.dart';
import '../services/ui/toast_service.dart';
import '../services/data/auto_load_cdc_service.dart';
import '../widgets/auto_load_cdc_dialog.dart';
import '../services/data/campus_service.dart';
import '../services/ui/page_leave_warning_service.dart';
import '../services/data/timetable_sharing_service.dart';
import '../services/core/undo_redo_service.dart';
import '../services/core/clash_detector.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/theme_service.dart';
import '../services/data/user_settings_service.dart';
import '../utils/design_constants.dart';
import '../utils/platform_shortcuts.dart';
import '../widgets/error_dialog.dart';
import '../widgets/section_preview.dart';
import '../widgets/timetable_widget.dart';
import '../widgets/export_options_dialog.dart';
import '../widgets/share_timetable_dialog.dart';
import '../widgets/courses_tab_widget.dart';
import '../widgets/credit_basis_notice.dart';
import '../widgets/clash_warnings_widget.dart';
import '../widgets/search_filter_widget.dart';
import '../widgets/theme_selector_widget.dart';
import '../widgets/command_palette.dart';
import '../widgets/app_destinations.dart';
import '../widgets/app_tools.dart';
import '../widgets/app_shell.dart';
import '../services/ui/tutorial_service.dart';
import '../widgets/campus_selector_widget.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_button.dart';
import '../screens/generator_screen.dart';
import '../screens/add_swap_screen.dart';
import '../widgets/timetable_stats_panel.dart';
import '../models/academic_record.dart';
import '../models/prerequisite_status.dart';
import '../models/timetable_selection_link.dart';
import '../repositories/prerequisites_repository.dart';
import '../services/data/academic_record_service.dart';
import '../utils/page_info_helper.dart';
import '../utils/route_utils.dart';

mixin TimetableEditorMixin<T extends StatefulWidget> on State<T> {
  // Abstract getters/setters that subclasses must implement
  Timetable? get currentTimetable;
  bool get isSaving;
  set isSaving(bool value);
  bool get hasUnsavedChanges;
  set hasUnsavedChanges(bool value);
  GlobalKey get timetableKey;
  TimetableService get timetableService;
  AuthService get authService;
  PageLeaveWarningService get pageLeaveWarning;

  /// Notifies the host that unsaved-changes state flipped. Hosts without a
  /// listener may implement this as a no-op.
  void onUnsavedChangesChanged(bool value);

  /// Marks the timetable dirty or clean. Every edit goes through here so the
  /// back guard and the browser's refresh prompt can't disagree.
  void markUnsaved(bool value) {
    if (value) _editRevision++;
    onUnsavedChangesChanged(value);
    pageLeaveWarning.enableWarning(value);
  }

  UserSettingsService get userSettingsService;

  // -- Shared filteredCourses state --
  List<Course> get filteredCourses;
  set filteredCourses(List<Course> value);

  /// Bumped by every edit, via [markUnsaved]; a save compares it to tell
  /// whether anything changed while it was in flight.
  int _editRevision = 0;

  final UndoRedoService undoRedoService = UndoRedoService();

  // Wide layouts only: whether the course panel is folded to a rail. Not saved.
  bool _coursesCollapsed = false;

  // -- Clash / credit bypasses -- Only an explicit "on" is session state.
  // Whether a bypass reads as on is derived from the timetable below, since a
  // saved clash outlives a reload.
  bool _allowExamClash = false;
  bool _allowSectionClash = false;
  bool _allowCreditBypass = false;

  bool get allowExamClash => _allowExamClash || _hasExamClash;
  bool get allowSectionClash => _allowSectionClash || _hasSectionClash;
  bool get allowCreditBypass => _allowCreditBypass || _isOverCreditCap;

  /// Clashes currently on the grid, however they got there (an active bypass
  /// or a timetable loaded with one already in it).
  List<ClashWarning> _currentClashes() {
    final tt = currentTimetable;
    if (tt == null) return const [];
    // Read several times per build. The selection is edited in place, so it is
    // compared section by section with what was last checked.
    if (!identical(tt.availableCourses, _clashCourses) ||
        !listEquals(tt.selectedSections, _clashSections)) {
      _clashCourses = tt.availableCourses;
      _clashSections = List.of(tt.selectedSections);
      _clashes = ClashDetector.detectClashes(
        tt.selectedSections,
        tt.availableCourses,
      );
    }
    return _clashes;
  }

  List<Course>? _clashCourses;
  List<SelectedSection> _clashSections = const [];
  List<ClashWarning> _clashes = const [];

  bool get _hasExamClash => _currentClashes().any(
    (w) => w.type == ClashType.midSemExam || w.type == ClashType.endSemExam,
  );
  bool get _hasSectionClash =>
      _currentClashes().any((w) => w.type == ClashType.regularClass);
  bool get _isOverCreditCap => _currentTotalCredits() > capFor(creditBasis);

  bool setBypassAllowed(TimetableBypass bypass, bool allowed) {
    if (!allowed) {
      final String? refusal = switch (bypass) {
        TimetableBypass.examClash =>
          _hasExamClash
              ? 'An exam clash is still on the grid. Remove one of the clashing courses first.'
              : null,
        TimetableBypass.sectionClash =>
          _hasSectionClash
              ? 'A section clash is still on the grid. Remove one of the clashing sections first.'
              : null,
        TimetableBypass.creditLimit =>
          _isOverCreditCap
              ? 'Still over the ${capFor(creditBasis).toInt()} ${creditBasis.label} limit. Remove a course first.'
              : null,
      };
      if (refusal != null) {
        ToastService.showError(refusal);
        return false;
      }
    }
    setState(() {
      switch (bypass) {
        case TimetableBypass.examClash:
          _allowExamClash = allowed;
        case TimetableBypass.sectionClash:
          _allowSectionClash = allowed;
        case TimetableBypass.creditLimit:
          _allowCreditBypass = allowed;
      }
    });
    return true;
  }

  // -- Selection broadcast -- Tells screens pushed over the editor that
  // selectedSections changed.
  final ValueNotifier<int> _selectionRevision = ValueNotifier(0);

  /// Wires a pushed browser screen to the timetable being edited. Null when no
  /// timetable is open, which leaves those screens read-only.
  TimetableSelectionLink? get selectionLink {
    final tt = currentTimetable;
    if (tt == null) return null;
    return TimetableSelectionLink(
      selectedSections: tt.selectedSections,
      availableCourses: tt.availableCourses,
      onSectionToggle: (courseCode, sectionId, isSelected) {
        if (isSelected) {
          removeSection(courseCode, sectionId);
        } else {
          addSection(courseCode, sectionId);
        }
      },
      onReplace: sectionShuffle,
      revision: _selectionRevision,
      timetableName: tt.name,
      creditBasis: tt.creditBasis,
    );
  }

  void _pushUndo(String description) {
    final tt = currentTimetable;
    if (tt != null) undoRedoService.pushState(tt, description);
  }

  /// Puts [sections] on the grid in place of everything there, with the clash
  /// banner to match.
  void _replaceSections(Timetable tt, List<SelectedSection> sections) {
    tt.selectedSections
      ..clear()
      ..addAll(sections);
    tt.clashWarnings
      ..clear()
      ..addAll(
        ClashDetector.detectClashes(tt.selectedSections, tt.availableCourses),
      );
    setState(() {
      hasUnsavedChanges = true;
    });
    markUnsaved(true);
    _selectionRevision.value++;
  }

  void _applySnapshot(TimetableSnapshot snapshot) {
    final tt = currentTimetable;
    if (tt == null) return;
    tt.creditBasis = snapshot.creditBasis ?? tt.creditBasis;
    _replaceSections(tt, snapshot.sections);
  }

  void undo() {
    final tt = currentTimetable;
    if (tt == null) return;
    final snapshot = undoRedoService.undo(tt);
    if (snapshot != null) _applySnapshot(snapshot);
  }

  void redo() {
    final tt = currentTimetable;
    if (tt == null) return;
    final snapshot = undoRedoService.redo(tt);
    if (snapshot != null) _applySnapshot(snapshot);
  }

  // -- Academic record -- Empty until loaded, and for anyone who hasn't used
  // the CGPA calculator.
  AcademicRecord _academicRecord = AcademicRecord.empty;
  AcademicRecord get academicRecord => _academicRecord;

  Future<void> _loadAcademicRecord() async {
    final record = await AcademicRecordService().load();
    if (mounted) setState(() => _academicRecord = record);
  }

  /// Warns when a newly added course has outstanding prerequisites. Never
  /// blocks: the data is incomplete, and so may be the student's record.
  Future<void> _warnAboutPrerequisites(String courseCode) async {
    try {
      if (_academicRecord.isEmpty) return;
      final prereqs = await PrerequisitesRepository().getCoursePrerequisites(
        courseCode,
      );
      if (prereqs == null || !mounted) return;

      final status = PrerequisiteStatus.of(prereqs, _academicRecord);
      if (status.isMet != false) return;

      ToastService.showWarning(
        '$courseCode normally needs '
        '${status.outstanding.map((g) => g.label).join(', ')} first. '
        'Check before you register.',
      );
    } catch (e) {
      SecureLogger.warning('EDITOR', 'Prerequisite check failed', {
        'courseCode': courseCode,
        'error': e.toString(),
      });
    }
  }

  // Handled at the keyboard level so Cmd/Ctrl+K still works once focus has left
  // the editor. Only the topmost route responds.
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalCommandPaletteKey);
    _loadAcademicRecord();
    loadElectivePools();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalCommandPaletteKey);
    _selectionRevision.dispose();
    super.dispose();
  }

  bool _handleGlobalCommandPaletteKey(KeyEvent event) {
    if (!mounted) return false;
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.keyK) return false;
    final keyboard = HardwareKeyboard.instance;
    if (!keyboard.isMetaPressed && !keyboard.isControlPressed) return false;
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) return false;
    _showCommandPalette();
    return true;
  }

  void _showCommandPalette() {
    CommandPalette.show(
      context,
      currentScreen: DrawerScreen.timetables,
      contextEntries: [
        CommandPaletteEntry(
          label: 'TT Generator',
          subtitle: 'Auto-generate optimal timetables',
          icon: Icons.auto_awesome_mosaic,
          category: CommandCategory.context,
          onSelect: openGenerator,
        ),
        CommandPaletteEntry(
          label: 'Add courses',
          subtitle: 'Search every course and see it on your week',
          icon: Icons.swap_horiz,
          category: CommandCategory.context,
          onSelect: openAddSwap,
        ),
        CommandPaletteEntry(
          label: 'Add compulsory courses',
          subtitle: 'Your branch\'s core courses (CDCs)',
          icon: Icons.school,
          category: CommandCategory.context,
          onSelect: autoLoadCDCs,
        ),
        if ((currentTimetable?.selectedSections.isNotEmpty ?? false)) ...[
          CommandPaletteEntry(
            label: 'Replace a course',
            subtitle: 'A section is full, or a course has to go',
            icon: Icons.find_replace,
            category: CommandCategory.context,
            onSelect: () => openAddSwap(replacing: true),
          ),
          CommandPaletteEntry(
            label: 'Clear timetable',
            subtitle: 'Remove all courses from this timetable',
            icon: Icons.delete_sweep,
            category: CommandCategory.context,
            onSelect: clearTimetable,
          ),
        ],
        if (hasUnsavedChanges && !isSaving)
          CommandPaletteEntry(
            label: 'Save timetable',
            subtitle: 'Save current changes',
            icon: Icons.save,
            category: CommandCategory.context,
            shortcut: PlatformShortcuts.save(context),
            onSelect: saveTimetable,
          ),
        if (undoRedoService.canUndo)
          CommandPaletteEntry(
            label: 'Undo',
            subtitle: undoRedoService.undoDescription ?? 'Undo last change',
            icon: Icons.undo,
            category: CommandCategory.context,
            shortcut: PlatformShortcuts.undo(context),
            onSelect: undo,
          ),
        if (undoRedoService.canRedo)
          CommandPaletteEntry(
            label: 'Redo',
            subtitle: undoRedoService.redoDescription ?? 'Redo last change',
            icon: Icons.redo,
            category: CommandCategory.context,
            shortcut: PlatformShortcuts.redo(context),
            onSelect: redo,
          ),
        CommandPaletteEntry(
          label: 'Share timetable',
          subtitle: 'Share via code',
          icon: Icons.share,
          category: CommandCategory.context,
          onSelect: shareTimetable,
        ),
        CommandPaletteEntry(
          label: 'Export as image',
          subtitle: 'Save timetable as PNG',
          icon: Icons.image,
          category: CommandCategory.context,
          onSelect: exportToPNG,
        ),
        CommandPaletteEntry(
          label: 'Export to Calendar',
          subtitle: 'Save as .ics file',
          icon: Icons.calendar_today,
          category: CommandCategory.context,
          onSelect: exportToICS,
        ),
        CommandPaletteEntry(
          label: 'Live calendar link',
          subtitle: 'Subscribe so your calendar updates itself',
          icon: Icons.event_repeat_rounded,
          category: CommandCategory.context,
          onSelect: subscribeToCalendar,
        ),
        CommandPaletteEntry(
          label: 'Export timetable file',
          subtitle: 'Save as .tt file',
          icon: Icons.file_upload,
          category: CommandCategory.context,
          onSelect: exportToTTWithFilePicker,
        ),
        CommandPaletteEntry(
          label: 'Import timetable file',
          subtitle: 'Load from .tt file',
          icon: Icons.file_download,
          category: CommandCategory.context,
          onSelect: importFromTT,
        ),
      ],
      onNavigate: navigateToShellScreen,
      selectionLink: selectionLink,
      onToggleTheme: () => ThemeSelectorDialog.show(context),
      onReplayTour:
          () => TutorialService().showEditorTutorial(context, force: true),
      onSignOut: logout,
    );
  }

  Widget wrapWithKeyboardShortcuts(Widget child) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): undo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): undo,
        const SingleActivator(
              LogicalKeyboardKey.keyZ,
              control: true,
              shift: true,
            ):
            redo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true):
            redo,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
          if (hasUnsavedChanges && !isSaving) saveTimetable();
        },
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () {
          if (hasUnsavedChanges && !isSaving) saveTimetable();
        },
        // Cmd/Ctrl+K is handled globally in _handleGlobalCommandPaletteKey so it
        // survives focus drifting off this subtree.
      },
      child: Focus(autofocus: true, child: child),
    );
  }

  // -- Shared methods --

  /// The student's elective pools, resolved up front because the search filter
  /// can't await.
  ElectivePools _electivePools = ElectivePools.empty;

  /// Whether to offer the elective-type chips. Reads the profile, so they
  /// appear before the branch data.
  bool get hasBranchForPools =>
      (ProfileService().cached.primaryBranch ?? '').isNotEmpty;

  /// Loads the pools in the background. On failure they stay empty, which
  /// filters nothing.
  Future<void> loadElectivePools() async {
    final profile = ProfileService().cached;
    if (!hasBranchForPools || !_electivePools.isEmpty) return;
    try {
      final pools = await BranchStructureService().electivePoolsFor([
        profile.primaryBranch,
        profile.secondaryBranch,
      ]);
      if (mounted) setState(() => _electivePools = pools);
    } catch (e) {
      SecureLogger.warning(
        'EDITOR',
        'Could not resolve elective pools (filter stays open)',
        {'error': e.toString()},
      );
    }
  }

  void onSearchChanged(String query, Map<String, dynamic> filters) {
    final tt = currentTimetable;
    if (tt == null) return;

    setState(() {
      var courses = tt.availableCourses;

      courses = CourseUtils.searchCourses(courses, query);

      _includeSectionless = filters['includeSectionless'] == true;

      if (filters['courseCode'] != null &&
          filters['courseCode'].toString().isNotEmpty) {
        courses = CourseUtils.filterByCourseCode(
          courses,
          filters['courseCode'],
        );
      }

      if (filters['instructor'] != null &&
          filters['instructor'].toString().isNotEmpty) {
        courses = CourseUtils.filterByInstructor(
          courses,
          filters['instructor'],
        );
      }

      courses = CourseUtils.filterByCredits(
        courses,
        filters['minCredits'],
        filters['maxCredits'],
      );

      if (filters['days'] != null &&
          (filters['days'] as List<DayOfWeek>).isNotEmpty) {
        courses = CourseUtils.filterByDays(courses, filters['days']);
      }

      if (filters['hours'] != null &&
          (filters['hours'] as List<int>).isNotEmpty) {
        courses = CourseUtils.filterByHours(courses, filters['hours']);
      }

      if (filters['midSemDate'] != null) {
        courses = CourseUtils.filterByExamDate(
          courses,
          filters['midSemDate'],
          true,
        );
      }

      if (filters['endSemDate'] != null) {
        courses = CourseUtils.filterByExamDate(
          courses,
          filters['endSemDate'],
          false,
        );
      }

      // Elective type. Skipped when the pools never resolved.
      final pools = filters['electivePools'] as Set<ElectivePool>? ?? const {};
      if (pools.isNotEmpty && !_electivePools.isEmpty) {
        courses =
            courses
                .where((c) => _electivePools.matchesAny(pools, c.courseCode))
                .toList();
      }

      filteredCourses = courses;
    });
  }

  /// What this timetable counts in — units unless it was switched.
  CreditBasis get creditBasis =>
      currentTimetable?.creditBasis ?? CreditBasis.units;

  bool _includeSectionless = false;

  /// Only the courses that can be taken on this timetable's basis. Most courses
  /// with no sections aren't running this term, so they are left out unless
  /// asked for in the advanced filters. Projects stay.
  List<Course> get coursesInBasis {
    final courses =
        filteredCourses.where((c) => c.offersBasis(creditBasis)).toList();
    return _includeSectionless
        ? courses
        : CourseUtils.filterOutSectionless(courses);
  }

  /// Switches the timetable between units and contact hours. Refuses while
  /// courses of the other basis are still on it.
  void setCreditBasis(CreditBasis basis) {
    final tt = currentTimetable;
    if (tt == null || tt.creditBasis == basis) return;

    // A course printed both ways changes row; one printed only the other way
    // can't come along.
    final byCode = {for (final c in tt.availableCourses) c.courseCode: c};
    final stranded = <String>{
      for (final s in tt.selectedSections)
        if (!(byCode[s.courseCode]?.offersBasis(basis) ?? false)) s.courseCode,
    };
    if (stranded.isNotEmpty) {
      ToastService.showError(
        'Remove ${stranded.length} course${stranded.length == 1 ? '' : 's'} first: '
        '${stranded.take(3).join(', ')}${stranded.length > 3 ? '…' : ''} '
        '${stranded.length == 1 ? 'is' : 'are'} not offered in ${basis.label}.',
      );
      return;
    }

    _pushUndo('Switch to ${basis.label}');
    setState(() {
      _restateOn(tt, basis);
      hasUnsavedChanges = true;
    });
    markUnsaved(true);
    _selectionRevision.value++;
  }

  /// Puts [tt] on [basis] and re-registers every selection under that basis's
  /// com cod. The caller checks that everything on the grid is offered on
  /// [basis].
  void _restateOn(Timetable tt, CreditBasis basis) {
    final byCode = {for (final c in tt.availableCourses) c.courseCode: c};
    tt.creditBasis = basis;
    for (var i = 0; i < tt.selectedSections.length; i++) {
      final sel = tt.selectedSections[i];
      final comCode = byCode[sel.courseCode]?.variantOn(basis)?.comCode;
      tt.selectedSections[i] = sel.withComCode(comCode);
    }
  }

  /// What this timetable currently counts in, and whether it is coherent.
  CreditMix get creditMix {
    final tt = currentTimetable;
    if (tt == null) return CreditMix.empty;
    return CreditMix.of(tt.selectedSections, tt.availableCourses);
  }

  /// The timetable's load on its own basis. Units would read 0 on a
  /// credit-hours timetable and never reach the cap.
  double _currentTotalCredits() {
    final tt = currentTimetable;
    if (tt == null) return 0;
    final basis = creditBasis;
    final credits = creditMix.amountFor(basis);
    // Timetables saved before projects were added as courses still carry a
    // count of them, 3 units each with no hours figure.
    return basis == CreditBasis.units ? credits + tt.projectCount * 3 : credits;
  }

  /// Drops every course counted in [basis] — the escape hatch from a timetable
  /// holding both units and credit hours.
  Future<void> removeAllInBasis(CreditBasis basis) async {
    final tt = currentTimetable;
    if (tt == null) return;
    final codes = creditMix.coursesFor(basis).toSet();
    if (codes.isEmpty) return;

    final confirmed = await AppDialog.confirm(
      context: context,
      title: 'Remove ${basis.label} courses',
      message:
          codes.length == 1
              ? 'Remove ${codes.first} from this timetable?'
              : 'Remove all ${codes.length} courses counted in ${basis.label}?\n\n'
                  '${codes.join(', ')}',
      confirmLabel: 'Remove',
      isDangerous: true,
    );
    if (!mounted || !confirmed) return;

    _pushUndo('Remove all ${basis.label} courses');
    tt.selectedSections.removeWhere((s) => codes.contains(s.courseCode));
    tt.clashWarnings.clear();
    setState(() {
      hasUnsavedChanges = true;
    });
    markUnsaved(true);
    _selectionRevision.value++;
    ToastService.showSuccess(
      'Removed ${codes.length} ${basis.label} course${codes.length == 1 ? '' : 's'}',
    );
  }

  /// Adds a section, explaining any refusal. When only an exam clash is in the
  /// way, the toast offers an Override that retries with [overrideExamClash].
  void addSection(
    String courseCode,
    String sectionId, {
    bool overrideExamClash = false,
    int? comCode,
  }) {
    final tt = currentTimetable;
    if (tt == null) return;

    // Read once, before the add: they depend on the clashes on the grid, so
    // afterwards they would include this one.
    final examClashAllowed = overrideExamClash || allowExamClash;
    final sectionClashAllowed = allowSectionClash;

    final isNewCourse =
        !tt.selectedSections.any((s) => s.courseCode == courseCode);
    final course = tt.availableCourses.cast<Course?>().firstWhere(
      (c) => c!.courseCode == courseCode,
      orElse: () => null,
    );
    // A course already on the grid keeps the basis it was added under. A new
    // one takes the timetable's.
    final basisCode =
        isNewCourse
            ? (comCode ?? course?.variantOn(creditBasis)?.comCode)
            : tt.selectedSections
                .firstWhere((s) => s.courseCode == courseCode)
                .comCode;
    final variant = course?.variantFor(basisCode);

    // The course list is already filtered by basis. This catches quick replace,
    // imports and deep links, which bypass it.
    if (isNewCourse && course != null && !course.offersBasis(creditBasis)) {
      ToastService.showError(
        '$courseCode is not offered in ${creditBasis.label}; '
        'this timetable counts in ${creditBasis.label}.',
      );
      return;
    }

    // 25 units, or 70 contact hours for a 2026-batch timetable.
    final cap = capFor(creditBasis);
    if (isNewCourse && !allowCreditBypass) {
      final addedCredits = variant?.amount ?? 0;
      if (_currentTotalCredits() + addedCredits > cap) {
        ToastService.showError(
          'Adding this course would exceed the ${cap.toInt()} ${creditBasis.label} limit',
        );
        return;
      }
    }

    // Adding a second L, T or P of a course already on the grid means switching
    // to it.
    final incoming = course?.sections.cast<Section?>().firstWhere(
      (s) => s!.sectionId == sectionId,
      orElse: () => null,
    );
    final replaced =
        incoming == null
            ? null
            : tt.selectedSections.cast<SelectedSection?>().firstWhere(
              (s) =>
                  s!.courseCode == courseCode &&
                  s.section.type == incoming.type &&
                  s.sectionId != sectionId,
              orElse: () => null,
            );

    try {
      // Snapshot before the attempt, commit to the undo stack only on success —
      // a refused add must not leave a no-op entry for the user to undo.
      final sectionsBefore = List<SelectedSection>.of(tt.selectedSections);
      // Removed first, or the add is refused as a duplicate type. Restored
      // below if the add fails for another reason.
      if (replaced != null) {
        timetableService.removeSectionWithoutSaving(
          courseCode,
          replaced.sectionId,
          tt,
        );
      }
      final result = timetableService.addSectionWithoutSaving(
        courseCode,
        sectionId,
        tt,
        allowExamClash: examClashAllowed,
        allowSectionClash: sectionClashAllowed,
      );
      if (!result.isAllowed && replaced != null) {
        tt.selectedSections
          ..clear()
          ..addAll(sectionsBefore);
      }

      if (result.isAllowed) {
        // The service doesn't know about com cods, so record the basis here.
        if (basisCode != null) {
          for (var i = 0; i < tt.selectedSections.length; i++) {
            final s = tt.selectedSections[i];
            if (s.courseCode == courseCode &&
                (s.comCode == null || s.sectionId == sectionId)) {
              tt.selectedSections[i] = s.withComCode(basisCode);
            }
          }
        }
        // One entry for a switch, so undo puts the old section back in a step.
        final what =
            replaced == null
                ? 'Add $courseCode $sectionId'
                : 'Switch $courseCode ${replaced.sectionId} to $sectionId';
        undoRedoService.pushSections(
          sectionsBefore,
          overrideExamClash
              ? '$what (exam clash overridden)'
              : (examClashAllowed || sectionClashAllowed)
              ? '$what (clash bypassed)'
              : what,
        );
        setState(() {
          hasUnsavedChanges = true;
        });
        markUnsaved(true);
        _selectionRevision.value++;
        if (isNewCourse) _warnAboutPrerequisites(courseCode);
        // Warn only when the add actually produced a clash — a bypass that is
        // on but unused shouldn't cry wolf on every add.
        if (examClashAllowed || sectionClashAllowed) {
          final clashes =
              ClashDetector.detectClashes(
                    tt.selectedSections,
                    tt.availableCourses,
                  )
                  .where((w) => w.conflictingCourses.contains(courseCode))
                  .toList();
          if (clashes.isNotEmpty) {
            ToastService.showWarning(
              'Added $courseCode-$sectionId with a clash: ${clashes.first.message}',
            );
          }
        }
      } else if (result.isOverridable) {
        ToastService.showError(
          result.message,
          actionLabel: 'Override',
          onAction:
              () => addSection(courseCode, sectionId, overrideExamClash: true),
        );
      } else {
        ToastService.showError(result.message);
      }
    } catch (e) {
      showErrorDialog('Error adding section: $e');
    }
  }

  void removeSection(String courseCode, String sectionId) {
    final tt = currentTimetable;
    if (tt == null) return;

    try {
      _pushUndo('Remove $courseCode $sectionId');
      timetableService.removeSectionWithoutSaving(courseCode, sectionId, tt);
      setState(() {
        hasUnsavedChanges = true;
      });
      markUnsaved(true);
      _selectionRevision.value++;
    } catch (e) {
      showErrorDialog('Error removing section: $e');
    }
  }

  /// Puts a replacement week on the timetable. False when it was refused.
  bool sectionShuffle(List<SelectedSection> newSections) {
    final tt = currentTimetable;
    if (tt == null) return false;

    // Same rule as Add: a heavier course must not slip past the limit here. A
    // swap that lowers an over-limit load is still let through.
    double load(List<SelectedSection> s) =>
        CreditMix.of(s, tt.availableCourses).amountFor(creditBasis);
    final added = load(newSections) - load(tt.selectedSections);
    final cap = capFor(creditBasis);
    if (added > 0 &&
        !allowCreditBypass &&
        _currentTotalCredits() + added > cap) {
      ToastService.showError(
        'This swap would exceed the ${cap.toInt()} ${creditBasis.label} limit',
      );
      return false;
    }

    try {
      _pushUndo('Replace');
      // Repair plans already contain catalogue-backed, clash-checked selections.
      // Assign them directly so their com codes survive the apply operation.
      tt.selectedSections
        ..clear()
        ..addAll(newSections);
      tt.clashWarnings
        ..clear()
        ..addAll(
          ClashDetector.detectClashes(tt.selectedSections, tt.availableCourses),
        );

      setState(() {
        hasUnsavedChanges = true;
      });
      markUnsaved(true);
      _selectionRevision.value++;
      ToastService.showSuccess('Timetable updated');
      return true;
    } catch (e) {
      showErrorDialog('Error applying the change: $e');
      return false;
    }
  }

  Future<void> autoLoadCDCs() async {
    final tt = currentTimetable;
    if (tt == null) return;

    try {
      final autoLoadService = AutoLoadCDCService();
      final result = await AppDialog.open<AutoLoadCDCResult>(
        context: context,
        builder: (_) => const AutoLoadCDCDialog(),
      );

      if (!mounted) return;

      if (result != null) {
        final selectedSections = await autoLoadService.loadCDCsForDegree(
          primaryBranch: result.primaryBranch,
          secondaryBranch: result.secondaryBranch,
          semester: result.semester,
          availableCourses: tt.availableCourses,
          chosen: result.chosen,
          batch: result.batch,
        );

        if (!mounted) return;

        if (selectedSections.isNotEmpty) {
          _pushUndo('Add compulsory courses');
          for (final selectedSection in selectedSections) {
            timetableService.addSectionWithoutSaving(
              selectedSection.courseCode,
              selectedSection.sectionId,
              tt,
            );
          }

          setState(() {
            hasUnsavedChanges = true;
          });
          markUnsaved(true);

          ToastService.showSuccess(
            'Added ${selectedSections.length} compulsory courses',
          );
        } else {
          ToastService.showInfo(
            'No compulsory courses found for that branch and year',
          );
        }
      }
    } catch (e) {
      showErrorDialog('Error adding compulsory courses: $e');
    }
  }

  Future<void> clearTimetable() async {
    final tt = currentTimetable;
    if (tt == null) return;

    final confirmed = await AppDialog.confirm(
      context: context,
      title: 'Clear timetable',
      message:
          'Are you sure you want to remove all selected courses from your timetable?',
      confirmLabel: 'Clear All',
      isDangerous: true,
    );

    if (!mounted) return;

    if (confirmed) {
      try {
        _pushUndo('Clear timetable');
        tt.selectedSections.clear();
        tt.clashWarnings.clear();
        setState(() {
          hasUnsavedChanges = true;
        });
        markUnsaved(true);

        ToastService.showSuccess('Timetable cleared');
      } catch (e) {
        showErrorDialog('Error clearing timetable: $e');
      }
    }
  }

  /// True once every change so far is kept, even if only on this device.
  Future<bool> saveTimetable() async {
    final tt = currentTimetable;
    if (tt == null) return false;
    if (isSaving) {
      ToastService.showInfo('Still saving. Try again in a moment.');
      return false;
    }

    // An edit made during the save isn't in what was written, so the flag must
    // stay set.
    final revision = _editRevision;
    setState(() {
      isSaving = true;
    });

    try {
      final outcome = await timetableService.saveTimetable(tt);
      if (!mounted) return true;
      final cloudPending =
          outcome == TimetableSaveOutcome.savedLocallyAfterCloudFailure;
      final stillUnsaved = cloudPending || _editRevision != revision;
      setState(() {
        hasUnsavedChanges = stillUnsaved;
        isSaving = false;
      });
      markUnsaved(stillUnsaved);
      if (!cloudPending) triggerSavedIndicator();

      if (cloudPending) {
        ToastService.showWarning(
          'Saved on this device only. Cloud sync failed; retry when online.',
        );
      } else if (outcome == TimetableSaveOutcome.savedLocally) {
        ToastService.showSuccess('Timetable saved on this device');
      } else {
        ToastService.showSuccess('Timetable saved');
      }
      return _editRevision == revision;
    } catch (e) {
      if (!mounted) return false;
      setState(() {
        isSaving = false;
      });
      showErrorDialog('Error saving timetable: $e');
      return false;
    }
  }

  Future<void> shareTimetable() async {
    final tt = currentTimetable;
    if (tt == null) return;
    if (!authService.isBitsAccount) {
      ToastService.showInfo('Sign in with your BITS email to share timetables.');
      return;
    }
    if (tt.selectedSections.isEmpty) {
      ToastService.showWarning('Add some courses before sharing');
      return;
    }

    // Assign a persistent shareId if this timetable doesn't have one yet
    if (tt.shareId == null) {
      final newId = TimetableSharingService().generateShareId();
      final updated = tt.copyWith(shareId: () => newId);
      setCurrentTimetable(updated);
      setState(() {});
      await timetableService.saveTimetable(updated);
    }

    final current = currentTimetable!;
    if (!mounted) return;
    final returnedShareId = await ShareTimetableDialog.show(context, current);
    // If revoked, the dialog returns a new shareId
    if (returnedShareId != null &&
        returnedShareId != current.shareId &&
        mounted) {
      final updated = current.copyWith(shareId: () => returnedShareId);
      setCurrentTimetable(updated);
      setState(() {});
      await timetableService.saveTimetable(updated);
    }
  }

  void setCurrentTimetable(Timetable tt);

  void showErrorDialog(String message) {
    ErrorDialog.show(context, message);
  }

  Future<bool> showIncompleteWarningDialog() async {
    return await AppDialog.confirm(
      context: context,
      title: 'Incomplete course selections',
      message:
          'Some courses have incomplete selections (missing lab/tutorial/lecture sections). Do you want to continue exporting anyway?',
      confirmLabel: 'Continue',
      icon: Icons.warning_amber_rounded,
    );
  }

  Future<void> exportToICS() async {
    final tt = currentTimetable;
    if (tt == null || tt.selectedSections.isEmpty) {
      ToastService.showWarning(
        'Add courses to your timetable before exporting.',
      );
      return;
    }

    // Same conditional-export dialog the PNG export uses, so the calendar file
    // carries only the fields the user wants.
    final ExportOptions? exportOptions = await ExportOptionsDialog.show(
      context,
      image: false,
    );
    if (exportOptions == null) return; // User cancelled.
    if (!mounted) return;

    try {
      final filePath = await ExportService.exportToICS(
        tt.selectedSections,
        timetableId: tt.id,
        calendarName: tt.name,
        campusId: tt.campus.code,
        options: exportOptions,
      );

      if (!mounted) return;

      AppDialog.adaptive(
        context: context,
        title: 'Export successful',
        icon: Icons.check_circle_outline,
        content: Text('Timetable exported to: $filePath'),
        actions: [AppButton(label: 'OK', onTap: () => Navigator.pop(context))],
      );
    } catch (e) {
      showErrorDialog('Export failed: $e');
    }
  }

  /// A link the student's calendar app subscribes to, so section changes,
  /// holidays and their exam room arrive without re-exporting.
  Future<void> subscribeToCalendar() async {
    final tt = currentTimetable;
    final owner = authService.bitsDocId;
    if (owner == null || !authService.isAuthenticated) {
      ToastService.showInfo('Sign in with your BITS email to get a live calendar link.');
      return;
    }
    if (ConfigService().calendarFeedsOff) {
      ToastService.showInfo('Live calendar links are switched off right now.');
      return;
    }
    if (tt == null || tt.selectedSections.isEmpty) {
      ToastService.showWarning('Add courses to your timetable first.');
      return;
    }
    final String token;
    try {
      token = await CalendarFeedService().tokenFor(owner: owner, timetableId: tt.id);
    } catch (e) {
      showErrorDialog('Could not create the link: $e');
      return;
    }
    if (!mounted) return;

    Future<void> open(String url) =>
        launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

    AppDialog.adaptive(
      context: context,
      title: 'Live calendar',
      icon: Icons.event_repeat_rounded,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Subscribe once and your calendar keeps itself up to date: room and '
            'timing changes, holidays and suspended classwork, and your exam '
            'room once seating is out. Calendar apps re-check every few hours '
            '(Google can take up to a day).',
          ),
          const SizedBox(height: 8),
          Text(
            'It shows this timetable as last saved. Anyone with the link can see it.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          AppButton(
            label: 'Add to Google Calendar',
            onTap: () => open(CalendarFeedService.googleCalendarUrl(token)),
          ),
          const SizedBox(height: 8),
          AppButton(
            label: 'Apple Calendar / Outlook',
            variant: AppButtonVariant.secondary,
            onTap: () => open(CalendarFeedService.webcalUrl(token)),
          ),
          const SizedBox(height: 8),
          AppButton(
            label: 'Copy link',
            variant: AppButtonVariant.ghost,
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: CalendarFeedService.httpsUrl(token)));
              ToastService.showSuccess('Link copied');
            },
          ),
        ],
      ),
      actions: [
        AppButton(
          label: 'Turn off link',
          variant: AppButtonVariant.ghost,
          onTap: () async {
            final navigator = Navigator.of(context);
            try {
              await CalendarFeedService().turnOff(owner: owner, timetableId: tt.id);
              ToastService.showSuccess('Link turned off. Calendars using it stop updating.');
              navigator.pop();
            } catch (e) {
              SecureLogger.error('UI', 'Could not turn the link off', e);
              ToastService.showError(
                'Couldn\'t turn the link off. Check your connection and try again.',
              );
            }
          },
        ),
        AppButton(label: 'Done', onTap: () => Navigator.pop(context)),
      ],
    );
  }

  Future<void> exportToPNG() async {
    final tt = currentTimetable;
    if (tt == null || tt.selectedSections.isEmpty) {
      ToastService.showWarning(
        'Add courses to your timetable before exporting.',
      );
      return;
    }

    final warnings = timetableService.getIncompleteSelectionWarnings(
      tt.selectedSections,
      tt.availableCourses,
    );
    if (warnings.isNotEmpty) {
      final shouldContinue = await showIncompleteWarningDialog();
      if (!shouldContinue) {
        return;
      }
    }

    if (!mounted) return;

    final ExportOptions? exportOptions = await ExportOptionsDialog.show(
      context,
    );

    if (exportOptions == null) return; // User cancelled
    if (!mounted) return;

    try {
      GlobalKey tableExportKey = GlobalKey();

      final overlay = Overlay.of(context);
      late OverlayEntry overlayEntry;

      // The capture follows the option, not the app's current brightness, so a
      // user in light mode can still export the dark PNG (the default).
      final themeService = ThemeService();
      final exportTheme =
          exportOptions.darkBackground
              ? themeService.getDarkThemeData(themeService.currentTheme)
              : themeService.getLightThemeData(themeService.currentTheme);

      overlayEntry = OverlayEntry(
        builder:
            (context) => Positioned(
              left: -10000,
              top: -10000,
              child: Theme(
                data: exportTheme,
                child: Material(
                  // Unbounded on both axes so the grid and the exam table size
                  // to their content.
                  child: UnconstrainedBox(
                    child: TimetableWidget(
                      timetableSlots: timetableService.generateTimetableSlots(
                        tt.selectedSections,
                        tt.availableCourses,
                      ),
                      incompleteSelectionWarnings: timetableService
                          .getIncompleteSelectionWarnings(
                            tt.selectedSections,
                            tt.availableCourses,
                          ),
                      selectedSections: tt.selectedSections,
                      availableCourses: tt.availableCourses,
                      size: TimetableSize.extraLarge,
                      isForExport: true,
                      tableKey: tableExportKey,
                      exportOptions: exportOptions,
                    ),
                  ),
                ),
              ),
            ),
      );

      overlay.insert(overlayEntry);

      final String filePath;
      try {
        // Wait for the offscreen widget to lay out and paint before capturing.
        await WidgetsBinding.instance.endOfFrame;
        await WidgetsBinding.instance.endOfFrame;
        filePath = await ExportService.exportToPNG(tableExportKey);
      } finally {
        // Always tear down the offscreen overlay — leaving it inserted on a
        // failed capture leaks a mounted timetable subtree.
        overlayEntry.remove();
      }

      if (!mounted) return;

      AppDialog.adaptive(
        context: context,
        title: 'Export successful',
        icon: Icons.check_circle_outline,
        content: Text('Timetable downloaded as: $filePath'),
        actions: [AppButton(label: 'OK', onTap: () => Navigator.pop(context))],
      );
    } catch (e) {
      SecureLogger.error('EXPORT', 'PNG export failed', e);
      showErrorDialog('Export failed: $e');
    }
  }

  /// Opens one of the shell's screens from inside the editor. [popThen] waits
  /// for the unsaved-changes prompt, so cancelling leaves the shell untouched.
  void navigateToShellScreen(DrawerScreen screen) {
    popThen(context, () => AppShell.goTo(screen));
  }

  void openTool(AppTool tool) {
    Navigator.push(
      context,
      FadeSlidePageRoute(page: AppTools.of(tool).build(selectionLink)),
    );
  }

  Future<void> openGenerator() async {
    final tt = currentTimetable;
    final result = await Navigator.push<GeneratorSelection>(
      context,
      FadeSlidePageRoute(
        page: GeneratorScreen(
          currentCourses: {...?tt?.selectedSections.map((s) => s.courseCode)},
          creditBasis: tt?.creditBasis ?? CreditBasis.units,
        ),
      ),
    );

    // Only "apply to current" returns a selection; "save as new" is handled
    // inside the generator screen and never pops back here.
    if (!mounted || result == null || tt == null) return;
    try {
      _pushUndo('Apply generated timetable');
      tt.selectedSections.clear();

      for (final section in result.sections) {
        timetableService.addSectionWithoutSaving(
          section.courseCode,
          section.sectionId,
          tt,
        );
      }
      // The service builds selections without com cods; without this a
      // contact-hours run would be counted in units.
      _restateOn(tt, result.creditBasis);
      await timetableService.saveTimetable(tt);

      if (!mounted) return;
      setState(() {});

      ToastService.showSuccess('Timetable applied');
    } catch (e) {
      showErrorDialog('Error applying generated timetable: $e');
    }
  }

  /// [replacing] opens it on replacing a course instead of adding one.
  Future<void> openAddSwap({bool replacing = false}) async {
    final tt = currentTimetable;
    if (tt == null) return;

    await Navigator.push(
      context,
      FadeSlidePageRoute(
        page: AddSwapScreen(
          timetable: tt,
          // Not coursesInBasis: a filter left on in the editor would hide
          // courses here with nothing on screen saying so.
          courses: [
            for (final c in tt.availableCourses)
              if (c.offersBasis(creditBasis)) c,
          ],
          record: _academicRecord,
          allowSectionClash: () => allowSectionClash,
          onReplace: sectionShuffle,
          shortlist: UserSettingsService().electiveShortlist,
          backups: UserSettingsService().electiveBackups,
          onBackupsChanged: UserSettingsService().setElectiveBackups,
          replacing: replacing,
          revision: _selectionRevision,
          undoRedo: undoRedoService,
          onUndo: undo,
          onSectionToggle: (courseCode, sectionId, isSelected) {
            if (isSelected) {
              removeSection(courseCode, sectionId);
            } else {
              addSection(courseCode, sectionId);
            }
          },
        ),
      ),
    );
  }

  // -- Saved indicator --
  bool _showSavedIndicator = false;
  bool get showSavedIndicator => _showSavedIndicator;
  Timer? _savedIndicatorTimer;

  void triggerSavedIndicator() {
    _savedIndicatorTimer?.cancel();
    setState(() => _showSavedIndicator = true);
    _savedIndicatorTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _showSavedIndicator = false);
    });
  }

  void disposeSavedIndicator() {
    _savedIndicatorTimer?.cancel();
  }

  // -- Shared helpers --

  void initializeUserSettings() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      userSettingsService.initializeSettings();
    });
  }

  Future<bool> confirmCampusSwitch() async {
    return await AppDialog.confirm(
      context: context,
      title: 'Switch campus?',
      message:
          'Switching campus will clear all courses and sections from this timetable. Are you sure you want to continue?',
      confirmLabel: 'Clear and switch',
      isDangerous: true,
    );
  }

  // -- Shared UI builders --

  /// Wraps [buildCoursesPanel] with a slim header carrying the collapse
  /// control, shown only in the wide two-pane layout.
  Widget _buildExpandedCoursesPanel() {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: TutorialKeys.courseBrowser,
      color: scheme.surface,
      child: Column(
        children: [
          Container(
            height: 52,
            padding: const EdgeInsets.fromLTRB(16, 0, 6, 0),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: scheme.outline.withValues(alpha: 0.12),
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.library_books_outlined,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 9),
                Text(
                  'Course browser',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded),
                  tooltip: 'Collapse course browser',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _coursesCollapsed = true),
                ),
              ],
            ),
          ),
          Expanded(child: buildCoursesPanel()),
        ],
      ),
    );
  }

  /// The folded course panel: a narrow rail that restores it. Carries the build
  /// actions too, which otherwise sit under the open panel.
  Widget _buildCollapsedCoursesRail() {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Material(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: AppDesign.cardBorderRadius(context),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 44,
          child: Column(
            children: [
              const SizedBox(height: 4),
              IconButton(
                icon: const Icon(Icons.chevron_right),
                tooltip: 'Expand courses panel',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _coursesCollapsed = false),
              ),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _coursesCollapsed = false),
                  child: Center(
                    child: RotatedBox(
                      quarterTurns: 3,
                      child: Text(
                        'Courses',
                        style: Theme.of(
                          context,
                        ).textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 8, endIndent: 8),
              IconButton(
                icon: const Icon(Icons.swap_horiz),
                tooltip: 'Add / Replace',
                visualDensity: VisualDensity.compact,
                onPressed: openAddSwap,
              ),
              IconButton(
                icon: Icon(Icons.auto_awesome_mosaic, color: scheme.primary),
                tooltip: 'TT Generator',
                visualDensity: VisualDensity.compact,
                onPressed: openGenerator,
              ),
              const SizedBox(height: 4),
            ],
          ),
        ),
      ),
    );
  }

  /// The credit-vs-credit-hours notice for this timetable. Same widget the
  /// generator shows, so the two places the choice is made explain it once.
  Widget _buildCreditBasisNotice() {
    final tt = currentTimetable!;
    return CreditBasisNotice(
      noticeId: tt.id,
      courses: tt.availableCourses,
      toggleHint:
          'Set it with the Units / Credit hours toggle above the '
          'timetable',
    );
  }

  Widget buildCoursesPanel({VoidCallback? onPanelChanged}) {
    final tt = currentTimetable!;
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      child: Column(
        children: [
          _buildCreditBasisNotice(),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: SearchFilterWidget(
              key: TutorialKeys.courseSearch,
              onSearchChanged: (query, filters) {
                onSearchChanged(query, filters);
                onPanelChanged?.call();
              },
              hasBranch: hasBranchForPools,
            ),
          ),
          Expanded(
            child: CoursesTabWidget(
              courses: coursesInBasis,
              selectedSections: tt.selectedSections,
              record: _academicRecord,
              projectCount: tt.projectCount,
              allowSectionClash: allowSectionClash,
              creditBasis: creditBasis,
              onRemoveBasis: (basis) async {
                await removeAllInBasis(basis);
                onPanelChanged?.call();
              },
              onTrimToFit:
                  AppTools.of(AppTool.trimTimetable).isReachable
                      ? () => openTool(AppTool.trimTimetable)
                      : null,
              onProjectCountChanged: (count) {
                setState(() {
                  tt.projectCount = count;
                  hasUnsavedChanges = true;
                });
                markUnsaved(true);
                onPanelChanged?.call();
              },
              onSectionToggle: (courseCode, sectionId, isSelected) {
                if (isSelected) {
                  removeSection(courseCode, sectionId);
                } else {
                  addSection(courseCode, sectionId);
                }
                onPanelChanged?.call();
              },
            ),
          ),
          if (ResponsiveService.isDesktop(context)) _buildBuildActionsBar(),
        ],
      ),
    );
  }

  /// The "build my timetable" actions, docked under the courses panel on wide
  /// layouts so they never cover the grid.
  Widget _buildBuildActionsBar() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          top: BorderSide(color: scheme.outline.withValues(alpha: 0.12)),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              key: TutorialKeys.addSwapFab,
              onPressed: openAddSwap,
              icon: const Icon(Icons.swap_horiz_rounded, size: 18),
              label: const Text('Add / Replace'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 42),
                side: BorderSide(color: scheme.outline.withValues(alpha: 0.25)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              key: TutorialKeys.generatorFab,
              onPressed: openGenerator,
              icon: const Icon(Icons.auto_awesome_mosaic_outlined, size: 18),
              label: const Text('Generate'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 42),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildTimetablePanel() {
    final tt = currentTimetable!;
    final isMobile =
        ResponsiveService.isMobile(context) ||
        ResponsiveService.isTablet(context);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      child: Column(
        children: [
          if (tt.clashWarnings.isNotEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(
                isMobile ? 8 : 12,
                8,
                isMobile ? 8 : 12,
                0,
              ),
              child: ClashWarningsWidget(warnings: tt.clashWarnings),
            ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: RepaintBoundary(
              key: timetableKey,
              child: TimetableWidget(
                timetableSlots: timetableService.generateTimetableSlots(
                  tt.selectedSections,
                  tt.availableCourses,
                ),
                incompleteSelectionWarnings: timetableService
                    .getIncompleteSelectionWarnings(
                      tt.selectedSections,
                      tt.availableCourses,
                    ),
                onClear: clearTimetable,
                onRemoveSection: removeSection,
                size: userSettingsService.getTimetableSize(tt.id),
                onAutoLoadCDCs: autoLoadCDCs,
                onSizeChanged: (newSize) {
                  userSettingsService.updateTimetableSettings(
                    tt.id,
                    newSize,
                    null,
                  );
                },
                layout: userSettingsService.getTimetableLayout(
                  tt.id,
                  phone: ResponsiveService.isMobile(context),
                ),
                onLayoutChanged: (newLayout) {
                  final phone = ResponsiveService.isMobile(context);
                  userSettingsService.updateTimetableSettings(
                    tt.id,
                    null,
                    phone ? null : newLayout,
                    phoneLayout: phone ? newLayout : null,
                  );
                },
                availableCourses: tt.availableCourses,
                selectedSections: tt.selectedSections,
                creditBasis: tt.creditBasis,
                onCreditBasisChanged: setCreditBasis,
                onReplace: () => openAddSwap(replacing: true),
                onSwitchSection: addSection,
                onUndo: isMobile ? undo : null,
                onRedo: isMobile ? redo : null,
                canUndo: isMobile && undoRedoService.canUndo,
                canRedo: isMobile && undoRedoService.canRedo,
                onShowStats: () => _showStatsSheet(context),
                allowExamClash: allowExamClash,
                allowSectionClash: allowSectionClash,
                allowCreditBypass: allowCreditBypass,
                currentCredits: _currentTotalCredits(),
                onBypassChanged: setBypassAllowed,
              ),
            )),
                // Outside the RepaintBoundary, so exports never include it.
                if (tt.selectedSections.isEmpty)
                  Center(
                    child: SingleChildScrollView(
                      child: _buildEmptyTimetableCard(),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// What a new student sees on an empty grid: the step most of them need
  /// first.
  Widget _buildEmptyTimetableCard() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final samples = AppTools.of(AppTool.sampleTimetables);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: Card(
        margin: const EdgeInsets.all(AppDesign.spacingLg),
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: AppDesign.cardBorderRadius(context),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppDesign.spacingLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Start your timetable',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppDesign.spacingSm),
              Text(
                'Most people add their compulsory courses first, then electives.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppDesign.spacingLg),
              AppButton(
                label: 'Add my compulsory courses',
                icon: Icons.school_outlined,
                expand: true,
                onTap: autoLoadCDCs,
              ),
              if (samples.isReachable) ...[
                const SizedBox(height: AppDesign.spacingSm),
                AppButton(
                  label: 'See ready-made timetables',
                  icon: samples.icon,
                  variant: AppButtonVariant.secondary,
                  expand: true,
                  onTap: () => openTool(AppTool.sampleTimetables),
                ),
              ],
              const SizedBox(height: AppDesign.spacingSm),
              AppButton(
                label: 'Generate one for me',
                icon: Icons.auto_awesome_mosaic,
                variant: AppButtonVariant.secondary,
                expand: true,
                onTap: openGenerator,
              ),
              const SizedBox(height: AppDesign.spacingSm),
              AppButton(
                label: 'Pick courses myself',
                icon: Icons.search_rounded,
                variant: AppButtonVariant.secondary,
                expand: true,
                onTap: openAddSwap,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showStatsSheet(BuildContext context) {
    showTimetableStats(
      context,
      timetable: () => currentTimetable,
      revision: _selectionRevision,
      canSwitch: !ConfigService().isPastTerm(currentTimetable?.term),
      onSwitch: addSection,
      onUndo: undo,
      onReplaceCourse: () => openAddSwap(replacing: true),
    );
  }

  Widget buildEditorTitle({required bool standalone}) {
    if (standalone) return AppDesign.appLogo(context, height: 32);

    final scheme = Theme.of(context).colorScheme;
    final compact = !ResponsiveService.isDesktop(context);
    final status =
        authService.isGuest
            ? 'Guest plan'
            : isSaving
            ? 'Saving'
            : hasUnsavedChanges
            ? 'Unsaved'
            : 'Saved';
    final statusColor =
        authService.isGuest
            ? scheme.onSurfaceVariant
            : isSaving || hasUnsavedChanges
            ? scheme.primary
            : AppDesign.success(context);

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: currentTimetable!.name),
          if (!compact)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      status,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  List<Widget> buildCommonActions() {
    final isCompactLayout = !ResponsiveService.isDesktop(context);
    return [
      IconButton(
        key: TutorialKeys.commandPalette,
        icon: const Icon(Icons.search_rounded),
        onPressed: _showCommandPalette,
        tooltip: isCompactLayout
            ? 'Search actions'
            : 'Search actions  ·  ${PlatformShortcuts.commandPalette(context)}',
      ),
      if (!isCompactLayout) ...[
        IconButton(
          onPressed: undoRedoService.canUndo ? undo : null,
          icon: const Icon(Icons.undo_rounded),
          tooltip: undoRedoService.undoDescription ??
              'Undo (${PlatformShortcuts.undo(context)})',
        ),
        IconButton(
          onPressed: undoRedoService.canRedo ? redo : null,
          icon: const Icon(Icons.redo_rounded),
          tooltip: undoRedoService.redoDescription ??
              'Redo (${PlatformShortcuts.redo(context)})',
        ),
      ],
      if (!authService.isGuest && !isCompactLayout)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: FilledButton.icon(
            key: const ValueKey('editor-save'),
            onPressed: hasUnsavedChanges && !isSaving ? saveTimetable : null,
            icon:
                isSaving
                    ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : Icon(
                      hasUnsavedChanges ? Icons.save_outlined : Icons.check,
                      size: 17,
                    ),
            label: Text(
              isSaving
                  ? 'Saving'
                  : hasUnsavedChanges
                  ? 'Save'
                  : 'Saved',
            ),
            style: FilledButton.styleFrom(
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
          ),
        ),
      if (!isCompactLayout) ...[
        CampusSelectorWidget(
          key: TutorialKeys.campusSelector,
          confirmSwitch: () => confirmCampusSwitch(),
          onCampusChanged: onCampusChanged,
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.download_rounded),
          tooltip: 'Export & calendar sync',
          onSelected: (value) {
            switch (value) {
              case 'import_tt':
                importFromTT();
                break;
              case 'export_tt':
                exportToTTWithFilePicker();
                break;
              case 'export_ics':
                exportToICS();
                break;
              case 'calendar_feed':
                subscribeToCalendar();
                break;
              case 'export_png':
                exportToPNG();
                break;
            }
          },
          itemBuilder:
              (context) => [
                const PopupMenuItem(
                  value: 'export_ics',
                  child: ListTile(
                    leading: Icon(Icons.calendar_today_outlined),
                    title: Text('Export calendar (.ics)'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                if (authService.isBitsAccount && !ConfigService().calendarFeedsOff)
                  const PopupMenuItem(
                    value: 'calendar_feed',
                    child: ListTile(
                      leading: Icon(Icons.event_repeat_rounded),
                      title: Text('Live calendar link'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                const PopupMenuItem(
                  value: 'export_png',
                  child: ListTile(
                    leading: Icon(Icons.image_outlined),
                    title: Text('Export image (.png)'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'import_tt',
                  child: ListTile(
                    leading: Icon(Icons.file_download_outlined),
                    title: Text('Import .tt file'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem(
                  value: 'export_tt',
                  child: ListTile(
                    leading: Icon(Icons.file_upload_outlined),
                    title: Text('Export .tt file'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
        ),
        IconButton(
          key: TutorialKeys.shareButton,
          icon: const Icon(Icons.ios_share_rounded),
          onPressed: shareTimetable,
          tooltip: 'Share timetable',
        ),
      ],
      PopupMenuButton<String>(
        key: TutorialKeys.toolsMenu,
        icon: const Icon(Icons.more_horiz_rounded),
        tooltip: 'Editor menu',
        onSelected: (value) {
          final tool = AppTools.byName(value);
          if (tool != null) {
            openTool(tool);
            return;
          }
          switch (value) {
            case 'share':
              shareTimetable();
              break;
            case 'page_info':
              PageInfoHelper.show(context, PageInfoHelper.timetableCreator);
              break;
            case 'appearance':
              ThemeSelectorDialog.show(context);
              break;
            case 'import_tt':
              importFromTT();
              break;
            case 'export_tt':
              exportToTTWithFilePicker();
              break;
            case 'export_ics':
              exportToICS();
              break;
            case 'calendar_feed':
              subscribeToCalendar();
              break;
            case 'export_png':
              exportToPNG();
              break;
            case 'logout':
              logout();
              break;
            case 'github':
              openGitHub();
              break;
          }
        },
        itemBuilder:
            (context) => [
              if (isCompactLayout) ...[
                CampusSelectorWidget.menuEntry<String>(
                  context,
                  confirmSwitch: () => confirmCampusSwitch(),
                  onCampusChanged: onCampusChanged,
                ),
                const PopupMenuItem(
                  value: 'share',
                  child: ListTile(
                    leading: Icon(Icons.ios_share_rounded),
                    title: Text('Share timetable'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
              const PopupMenuItem(
                value: 'page_info',
                child: ListTile(
                  leading: Icon(Icons.info_outline_rounded),
                  title: Text('About this editor'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              for (final info in AppTools.editorMenu)
                PopupMenuItem(
                  value: info.tool.name,
                  child: ListTile(
                    leading: Icon(info.icon),
                    title: Text(info.label),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              if (isCompactLayout) ...[
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'import_tt',
                  child: ListTile(
                    leading: Icon(Icons.file_download_outlined),
                    title: Text('Import .tt file'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem(
                  value: 'export_tt',
                  child: ListTile(
                    leading: Icon(Icons.file_upload_outlined),
                    title: Text('Export .tt file'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem(
                  value: 'export_ics',
                  child: ListTile(
                    leading: Icon(Icons.calendar_today_outlined),
                    title: Text('Export calendar'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                if (authService.isBitsAccount && !ConfigService().calendarFeedsOff)
                  const PopupMenuItem(
                    value: 'calendar_feed',
                    child: ListTile(
                      leading: Icon(Icons.event_repeat_rounded),
                      title: Text('Live calendar link'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                const PopupMenuItem(
                  value: 'export_png',
                  child: ListTile(
                    leading: Icon(Icons.image_outlined),
                    title: Text('Export image'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'appearance',
                child: ListTile(
                  leading: Icon(Icons.palette_outlined),
                  title: Text('Appearance'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              // Guests sign in the same way: leaving guest mode opens the
              // sign-in page.
              if (authService.isAuthenticated || authService.isGuest)
                PopupMenuItem(
                  value: 'logout',
                  child: ListTile(
                    leading: Icon(
                      authService.isGuest
                          ? Icons.login_rounded
                          : Icons.logout_rounded,
                    ),
                    title: Text(authService.isGuest ? 'Sign in' : 'Sign out'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              const PopupMenuItem(
                value: 'github',
                child: ListTile(
                  leading: Icon(Icons.star_border_rounded),
                  title: Text('Star on GitHub'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
      ),
      const SizedBox(width: 6),
    ];
  }

  Widget buildBodyLayout(bool isWideScreen) {
    final scheme = Theme.of(context).colorScheme;
    if (isWideScreen) {
      return SectionPreviewScope(child: Material(
        color: scheme.surface,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final preferred = constraints.maxWidth * 0.29;
            final expandedWidth = preferred.clamp(340.0, 410.0);
            const railWidth = 56.0;
            final collapsed = _coursesCollapsed;
            final duration =
                MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 260);
            const curve = Curves.easeOutCubic;
            return Row(
              children: [
                AnimatedContainer(
                  duration: duration,
                  curve: curve,
                  width: collapsed ? railWidth : expandedWidth,
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.centerLeft,
                      minWidth: expandedWidth,
                      maxWidth: expandedWidth,
                      child: Stack(
                        children: [
                          AnimatedOpacity(
                            opacity: collapsed ? 0 : 1,
                            duration: duration,
                            curve: curve,
                            child: IgnorePointer(
                              ignoring: collapsed,
                              child: _buildExpandedCoursesPanel(),
                            ),
                          ),
                          Positioned(
                            left: 0,
                            top: 0,
                            bottom: 0,
                            width: railWidth,
                            child: AnimatedOpacity(
                              opacity: collapsed ? 1 : 0,
                              duration: duration,
                              curve: curve,
                              child: IgnorePointer(
                                ignoring: !collapsed,
                                child: _buildCollapsedCoursesRail(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: scheme.outline.withValues(alpha: 0.14),
                ),
                Expanded(child: buildTimetablePanel()),
              ],
            );
          },
        ),
      ));
    }

    return Column(
      children: [
        Expanded(child: buildTimetablePanel()),
        _buildMobileEditorDock(),
      ],
    );
  }

  Widget _buildMobileEditorDock() {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: Container(
          height: 62,
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: scheme.outline.withValues(alpha: 0.14)),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  key: TutorialKeys.courseBrowser,
                  onPressed: _showMobileCourses,
                  icon: const Icon(Icons.library_books_outlined, size: 19),
                  label: const Text('Courses'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  key: TutorialKeys.generatorFab,
                  onPressed: () => _showMobileBuildActions(context),
                  icon: const Icon(
                    Icons.auto_awesome_mosaic_outlined,
                    size: 19,
                  ),
                  label: const Text('Build'),
                  style: FilledButton.styleFrom(elevation: 0),
                ),
              ),
              if (!authService.isGuest) ...[
                const SizedBox(width: 8),
                IconButton.outlined(
                  key: const ValueKey('mobile-editor-save'),
                  onPressed:
                      hasUnsavedChanges && !isSaving ? saveTimetable : null,
                  icon:
                      isSaving
                          ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                          : Icon(
                            hasUnsavedChanges
                                ? Icons.save_outlined
                                : Icons.check_rounded,
                          ),
                  tooltip: hasUnsavedChanges ? 'Save timetable' : 'Saved',
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showMobileCourses() async {
    final scheme = Theme.of(context).colorScheme;
    // The sheet is a separate route, so editor setState calls do not rebuild it.
    final revision = ValueNotifier<int>(0);
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: scheme.surface,
        builder:
            (sheetContext) => ValueListenableBuilder<int>(
              valueListenable: revision,
              builder:
                  (context, _, __) => DraggableScrollableSheet(
                    initialChildSize: 0.94,
                    minChildSize: 0.65,
                    maxChildSize: 0.98,
                    expand: false,
                    builder:
                        (context, scrollController) => Column(
                          children: [
                            Container(
                              height: 52,
                              padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: scheme.outline.withValues(
                                      alpha: 0.12,
                                    ),
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    'Course browser',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    onPressed:
                                        () => Navigator.pop(sheetContext),
                                    icon: const Icon(Icons.close_rounded),
                                    tooltip: 'Close course browser',
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: buildCoursesPanel(
                                onPanelChanged: () => revision.value++,
                              ),
                            ),
                          ],
                        ),
                  ),
            ),
      );
    } finally {
      revision.dispose();
      // A reopened sheet has a fresh, blank search field; its results must match.
      final tt = currentTimetable;
      if (mounted && tt != null) {
        setState(() => filteredCourses = tt.availableCourses);
      }
    }
  }

  Widget? buildFABs(bool isWideScreen) => null;

  /// Compact-layout chooser for automatic generation or manual section work.
  void _showMobileBuildActions(BuildContext context) {
    AppDialog.adaptive<void>(
      context: context,
      title: 'Change this timetable',
      icon: Icons.tune_rounded,
      content: Column(
        children: [
          AppDialogOption(
            icon: Icons.auto_awesome_mosaic,
            title: 'TT Generator',
            subtitle: 'Finds timetables with no clashes',
            onTap: () {
              Navigator.pop(context);
              openGenerator();
            },
          ),
          AppDialogOption(
            icon: Icons.swap_horiz_rounded,
            title: 'Add / Replace',
            subtitle: 'Add a course, or change one you have',
            onTap: () {
              Navigator.pop(context);
              openAddSwap();
            },
          ),
        ],
      ),
    );
  }

  // -- Import / Export --

  void onCampusChanged(Campus campus);

  Future<void> importFromTT() async {
    try {
      final importedTimetable =
          await ExportService.importFromTTWithFilePicker();
      if (importedTimetable == null || !mounted) return;

      final shouldReplace = await AppDialog.confirm(
        context: context,
        title: 'Import timetable',
        message:
            'Are you sure you want to import "${importedTimetable.name}"?\n\n'
            'This will replace your current timetable with the imported one.\n\n'
            'Campus: ${importedTimetable.campus.toString().split('.').last}\n'
            'Courses: ${importedTimetable.selectedSections.length} sections',
        confirmLabel: 'Import',
      );

      if (shouldReplace) {
        if (CampusService.currentCampus != importedTimetable.campus) {
          await CampusService.setCampus(importedTimetable.campus);
        }
        final reloadedTimetable = await timetableService.loadTimetable();
        final clashWarnings = ClashDetector.detectClashes(
          importedTimetable.selectedSections,
          reloadedTimetable.availableCourses,
        );

        final updatedImportedTimetable = importedTimetable.copyWith(
          availableCourses: reloadedTimetable.availableCourses,
          clashWarnings: clashWarnings,
          // Imported files must not inherit control of another timetable's share.
          shareId: () => null,
        );

        await timetableService.saveTimetable(updatedImportedTimetable);

        setState(() {
          setCurrentTimetable(updatedImportedTimetable);
          filteredCourses = updatedImportedTimetable.availableCourses;
          hasUnsavedChanges = false;
        });

        markUnsaved(false);

        if (!mounted) return;
        ToastService.showSuccess(
          'Timetable "${importedTimetable.name}" imported',
        );
      }
    } catch (e) {
      showErrorDialog('Import failed: $e');
    }
  }

  Future<void> exportToTTWithFilePicker() async {
    final tt = currentTimetable;
    if (tt == null || tt.selectedSections.isEmpty) {
      ToastService.showWarning(
        'Add courses to your timetable before exporting.',
      );
      return;
    }

    try {
      final filePath = await ExportService.exportToTTWithFilePicker(tt);
      if (!mounted) return;
      AppDialog.adaptive(
        context: context,
        title: 'Export successful',
        icon: Icons.check_circle_outline,
        content: Text('Timetable exported to: $filePath'),
        actions: [
          AppButton(label: 'OK', onTap: () => Navigator.of(context).pop()),
        ],
      );
    } catch (e) {
      showErrorDialog('Export failed: $e');
    }
  }

  Future<void> openGitHub() async {
    const String githubUrl = AppUrls.githubRepo;

    try {
      if (kIsWeb) {
        web_utils.openUrl(githubUrl);
      } else {
        await launchUrl(Uri.parse(githubUrl));
      }
    } catch (e) {
      // Silently ignore URL launch errors
    }
  }

  /// Signs out, or for a guest signs in, the same as the shell's account
  /// button: no "are you sure?", except when edits would be lost.
  Future<void> logout() async {
    final guest = authService.isGuest;
    if (hasUnsavedChanges) {
      final leave = await AppDialog.confirmLeave(
        context: context,
        message: 'This timetable has changes you haven\'t saved.',
        verb: guest ? 'sign in' : 'sign out',
        save: saveTimetable,
      );
      if (!mounted || !leave) return;
    }

    try {
      await authService.signOut();
    } on AuthFlowException catch (e) {
      ToastService.showError(e.message);
      return;
    }
    // The edits were given up above: disarm the leave-page warning, then
    // leave the editor (popUntil skips its back-guard, which is the point).
    if (!mounted) {
      pageLeaveWarning.enableWarning(false);
      return;
    }
    markUnsaved(false);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }
}
