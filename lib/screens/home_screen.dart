import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/academic_record.dart';
import '../models/course.dart';
import '../models/credit_mix.dart';
import '../models/elective_pool.dart';
import '../models/prerequisite_status.dart';
import '../models/timetable.dart';
import '../models/timetable_selection_link.dart';
import '../repositories/prerequisites_repository.dart';
import 'add_swap_screen.dart';
import 'generator_screen.dart';
import '../services/core/clash_detector.dart';
import '../services/core/timetable_editor_controller.dart';
import '../services/core/timetable_service.dart';
import '../services/core/undo_redo_service.dart';
import '../services/data/academic_record_service.dart';
import '../services/data/auth_service.dart';
import '../services/data/auto_load_cdc_service.dart';
import '../services/data/branch_structure_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/config_service.dart';
import '../services/data/course_data_service.dart';
import '../services/data/courses_master_service.dart';
import '../services/data/profile_service.dart';
import '../services/data/timetable_sharing_service.dart';
import '../services/data/user_settings_service.dart';
import '../services/ui/export_service.dart';
import '../services/ui/page_leave_warning_service.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/secure_logger.dart';
import '../services/ui/toast_service.dart';
import '../utils/app_routes.dart';
import '../utils/course_utils.dart';
import '../utils/design_constants.dart';
import '../utils/page_info_helper.dart';
import '../utils/page_transitions.dart';
import '../utils/platform_shortcuts.dart';
import '../utils/route_utils.dart';
import '../widgets/app_destinations.dart';
import '../widgets/app_shell.dart';
import '../widgets/app_tools.dart';
import '../widgets/auto_load_cdc_dialog.dart';
import '../widgets/campus_selector_widget.dart';
import '../widgets/clash_warnings_widget.dart';
import '../widgets/command_palette.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/courses_tab_widget.dart';
import '../widgets/credit_basis_notice.dart';
import '../widgets/error_dialog.dart';
import '../widgets/search_filter_widget.dart';
import '../widgets/section_preview.dart';
import '../widgets/share_timetable_dialog.dart';
import '../widgets/theme_selector_widget.dart';
import '../widgets/timetable/editor_exports.dart';
import '../widgets/timetable/editor_parts.dart';
import '../widgets/timetable_changes_dialog.dart';
import '../widgets/timetable_stats_panel.dart';
import '../widgets/timetable_widget.dart';
import '../widgets/tutorial_service.dart';

/// Ctrl/Cmd+Z, left alone while a text box has focus: it has its own undo.
class _UndoKeys extends SingleActivator {
  const _UndoKeys({super.control, super.meta, super.shift})
    : super(LogicalKeyboardKey.keyZ);

  @override
  bool accepts(KeyEvent event, HardwareKeyboard state) =>
      FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<EditableText>() ==
          null &&
      super.accepts(event, state);
}

class HomeScreen extends StatefulWidget {
  final Timetable? timetable;
  final Function(bool)? onUnsavedChangesChanged;

  /// Lets tests decide how a save ends.
  @visibleForTesting
  final TimetableService? timetableService;

  const HomeScreen({
    super.key,
    this.timetable,
    this.onUnsavedChangesChanged,
    this.timetableService,
  });

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  late final TimetableService timetableService =
      widget.timetableService ?? TimetableService();
  final AuthService authService = AuthService();
  final PageLeaveWarningService pageLeaveWarning = PageLeaveWarningService();
  final UserSettingsService userSettingsService = UserSettingsService();
  final GlobalKey timetableKey = GlobalKey();
  List<Course> filteredCourses = [];
  bool _isLoading = true;

  // Bumped per timetable load; a stale campus-change reload that finishes late
  // compares unequal and drops its result instead of overwriting fresher data.
  int _loadSeq = 0;

  bool get _isStandalone => widget.timetable == null;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalCommandPaletteKey);
    _loadAcademicRecord();
    loadElectivePools();
    if (_isStandalone) {
      _loadTimetable();
      _offerSignInForSharedLink();
    } else {
      editor.currentTimetable = widget.timetable;
      filteredCourses = currentTimetable!.availableCourses;
      _isLoading = false;
    }
    initializeUserSettings();
    // Robust auto-start (survives the cold-start auth/layout race); recovers the
    // Tools menu spotlight for users who skipped the full editor tour.
    TutorialService().autoStartEditor(context, isMounted: () => mounted);
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isStandalone &&
        widget.timetable != null &&
        !identical(widget.timetable, oldWidget.timetable)) {
      setState(() {
        editor.currentTimetable = widget.timetable;
        filteredCourses = currentTimetable!.availableCourses;
      });
    }
  }

  @override
  void dispose() {
    // Leaving the editor (incl. discarding unsaved changes) must drop the web
    // beforeunload prompt so it doesn't linger on other screens.
    pageLeaveWarning.clear('timetable');
    HardwareKeyboard.instance.removeHandler(_handleGlobalCommandPaletteKey);
    editor.dispose();
    super.dispose();
  }

  void onCampusChanged(Campus campus) async {
    // Undo snapshots hold the old campus's sections.
    undoRedoService.clear();
    CourseDataService().clearCache();
    CoursesMasterService().clear();
    CoursesMasterService().loadForCampus(forceRefresh: true);

    if (_isStandalone) {
      // A guest's page opens their newest timetable and follows it to its
      // campus, so the switch needs a new one. The old one stays saved
      // if it has anything in it.
      final old = currentTimetable;
      final untouched =
          old != null &&
          old.selectedSections.isEmpty &&
          old.name == 'My Timetable' &&
          !hasUnsavedChanges;
      setState(() => _isLoading = true);
      markUnsaved(false);
      try {
        await timetableService.createNewTimetable('My Timetable');
        // Nothing was ever put in it, so it would only be clutter.
        if (untouched) await timetableService.deleteTimetable(old.id);
      } catch (e) {
        SecureLogger.error('UI', 'Error switching campus', e);
        ToastService.showError('Couldn\'t switch campus. Try again.');
      }
      if (!mounted) return;
      await _loadTimetable();
      if (!mounted || CampusService.currentCampus != campus) return;
      ToastService.showInfo(
        'Switched to ${CampusService.getCampusDisplayName(campus)} campus',
      );
    } else {
      final seq = ++_loadSeq;
      try {
        final courseDataService = CourseDataService();
        final newCourses = await courseDataService.fetchCourses();
        // A later switch has taken over.
        if (!mounted || seq != _loadSeq) return;
        final term = ConfigService().currentTerm;
        setState(() {
          editor.currentTimetable = Timetable(
            id: currentTimetable!.id,
            name: currentTimetable!.name,
            createdAt: currentTimetable!.createdAt,
            updatedAt: DateTime.now(),
            campus: campus,
            availableCourses: newCourses,
            selectedSections: [],
            clashWarnings: [],
            creditBasis: currentTimetable!.creditBasis,
            term: term.isEmpty ? null : term,
          );
          filteredCourses = newCourses;
        });
        markUnsaved(true);
        ToastService.showInfo(
          'Switched to ${CampusService.getCampusDisplayName(campus)} campus. Timetable cleared.',
        );
      } catch (e) {
        SecureLogger.error('UI', 'Error switching campus', e);
        ToastService.showError(
          'Couldn\'t switch campus. Check your connection and try again.',
        );
      }
    }
  }

  /// Shares need a sign-in, so a guest can't open this link. The code is kept,
  /// so signing in later still imports it.
  void _offerSignInForSharedLink() {
    if (AppRoutes.pendingShareCode == null || !authService.isGuest) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final signIn = await AppDialog.confirm(
        context: context,
        icon: Icons.group_add_outlined,
        title: 'Sign in to open this timetable',
        message:
            'Sign in with Google to add it to your timetables. Anything you made as a guest '
            'stays on this device.',
        confirmLabel: 'Sign in',
        cancelLabel: 'Not now',
      );
      // Signing out of guest mode is how a guest reaches the sign-in page.
      if (!signIn || !mounted) return;
      try {
        await authService.signOut();
      } catch (_) {
        ToastService.showError("Couldn't open the sign-in page. Try again.");
      }
    });
  }

  Future<void> _loadTimetable() async {
    final seq = ++_loadSeq;
    try {
      final timetable = await timetableService.loadTimetable();
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        editor.currentTimetable = timetable;
        filteredCourses = timetable.availableCourses;
        _isLoading = false;
      });
      TimetableChangesNotice.notify(context, timetable.reconciliation);
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() => _isLoading = false);
      String errorMessage = 'Error loading timetable: $e';
      if (e.toString().contains('No course data available')) {
        errorMessage =
            'Courses for this campus have not been added yet. Please check back soon.';
      }
      showErrorDialog(errorMessage);
    }
  }

  late final TimetableEditorController editor = TimetableEditorController(
    service: timetableService,
    onUnsavedChanged: (value) {
      widget.onUnsavedChangesChanged?.call(value);
      pageLeaveWarning.enableWarning(value);
    },
    onCourseAdded: _warnAboutPrerequisites,
    onError: showErrorDialog,
  )..addListener(_editorChanged);

  void _editorChanged() {
    if (mounted) setState(() {});
  }

  Timetable? get currentTimetable => editor.currentTimetable;
  bool get isSaving => editor.isSaving;
  bool get hasUnsavedChanges => editor.hasUnsavedChanges;
  UndoRedoService get undoRedoService => editor.undoRedo;
  bool get allowExamClash => editor.allowExamClash;
  bool get allowSectionClash => editor.allowSectionClash;
  bool get allowCreditBypass => editor.allowCreditBypass;
  CreditBasis get creditBasis => editor.creditBasis;
  CreditMix get creditMix => editor.creditMix;

  void markUnsaved(bool value) => editor.markUnsaved(value);
  bool setBypassAllowed(TimetableBypass bypass, bool allowed) =>
      editor.setBypassAllowed(bypass, allowed);
  void undo() => editor.undo();
  void redo() => editor.redo();
  void setCreditBasis(CreditBasis basis) => editor.setCreditBasis(basis);
  void addSection(String courseCode, String sectionId, {int? comCode}) =>
      editor.addSection(courseCode, sectionId, comCode: comCode);
  void removeSection(String courseCode, String sectionId) =>
      editor.removeSection(courseCode, sectionId);
  bool sectionShuffle(List<SelectedSection> newSections) =>
      editor.sectionShuffle(newSections);
  Future<bool> saveTimetable({String? success}) =>
      editor.saveTimetable(success: success);

  // Wide layouts only: whether the course panel is folded to a rail. Not saved.
  bool _coursesCollapsed = false;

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
      revision: editor.selectionRevision,
      timetableName: tt.name,
      creditBasis: tt.creditBasis,
    );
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
          onSelect: () => exportTimetableToPng(context, currentTimetable, timetableService),
        ),
        CommandPaletteEntry(
          label: 'Export to Calendar',
          subtitle: 'Save as .ics file',
          icon: Icons.calendar_today,
          category: CommandCategory.context,
          onSelect: () => exportTimetableToIcs(context, currentTimetable),
        ),
        CommandPaletteEntry(
          label: 'Live calendar link',
          subtitle: 'Subscribe so your calendar updates itself',
          icon: Icons.event_repeat_rounded,
          category: CommandCategory.context,
          onSelect: () => showLiveCalendarLink(context, currentTimetable),
        ),
        CommandPaletteEntry(
          label: 'Export timetable file',
          subtitle: 'Save as .tt file',
          icon: Icons.file_upload,
          category: CommandCategory.context,
          onSelect: () => exportTimetableToFile(context, currentTimetable),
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
        const _UndoKeys(control: true): undo,
        const _UndoKeys(meta: true): undo,
        const _UndoKeys(control: true, shift: true): redo,
        const _UndoKeys(meta: true, shift: true): redo,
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

  void onSearchChanged(String query, CourseFilters filters) {
    final tt = currentTimetable;
    if (tt == null) return;
    setState(() {
      _includeSectionless = filters.includeSectionless;
      filteredCourses = filters.apply(
        tt.availableCourses,
        query,
        _electivePools,
      );
    });
  }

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

    editor.edit('Remove all ${basis.label} courses', (tt) {
      tt.selectedSections.removeWhere((s) => codes.contains(s.courseCode));
      tt.clashWarnings.clear();
    });
    ToastService.showSuccess(
      'Removed ${codes.length} ${basis.label} course${codes.length == 1 ? '' : 's'}',
    );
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
          editor.addCompulsory(selectedSections);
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
        editor.edit('Clear timetable', (tt) {
          tt.selectedSections.clear();
          tt.clashWarnings.clear();
        });

        ToastService.showSuccess('Timetable cleared');
      } catch (e) {
        showErrorDialog('Error clearing timetable: $e');
      }
    }
  }

  Future<void> shareTimetable() async {
    final tt = currentTimetable;
    if (tt == null) return;
    if (!authService.isAuthenticated) {
      ToastService.showInfo('Sign in with Google to share timetables.');
      return;
    }
    if (tt.selectedSections.isEmpty) {
      ToastService.showWarning('Add some courses before sharing');
      return;
    }

    // Assign a persistent shareId if this timetable doesn't have one yet
    if (tt.shareId == null) {
      await _setShareId(tt, TimetableSharingService().generateShareId());
    }

    final current = currentTimetable!;
    if (!mounted) return;
    await ShareTimetableDialog.show(
      context,
      current,
      onNewCode: (code) => _setShareId(current, code),
    );
  }

  Future<void> _setShareId(Timetable tt, String id) async {
    final updated = tt.copyWith(shareId: () => id);
    if (mounted) editor.currentTimetable = updated;
    await timetableService.saveTimetable(updated);
  }

  void showErrorDialog(String message) {
    ErrorDialog.show(context, message);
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
      editor.edit('Apply generated timetable', (tt) {
        // The generator can't place projects and other courses without class
        // hours, so the ones already here stay.
        final chosen = {for (final s in result.sections) s.courseCode};
        final untimed = {
          for (final c in tt.availableCourses)
            if (c.isUnscheduled &&
                c.offersBasis(result.creditBasis) &&
                !chosen.contains(c.courseCode))
              c.courseCode,
        };
        final kept = [
          for (final s in tt.selectedSections)
            if (untimed.contains(s.courseCode)) s,
        ];
        tt.selectedSections.clear();
        for (final section in result.sections) {
          timetableService.addSectionWithoutSaving(
            section.courseCode,
            section.sectionId,
            tt,
          );
        }
        tt.selectedSections.addAll(kept);
        tt.clashWarnings
          ..clear()
          ..addAll(
            ClashDetector.detectClashes(
              tt.selectedSections,
              tt.availableCourses,
            ),
          );
        // The service builds selections without com cods; without this a
        // contact-hours run would be counted in units.
        editor.restateOn(tt, result.creditBasis);
      });
      await saveTimetable(success: 'Timetable applied');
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
          revision: editor.selectionRevision,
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
                tt.projectCount = count;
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
          if (ResponsiveService.isDesktop(context)) BuildActionsBar(onAddSwap: openAddSwap, onGenerate: openGenerator),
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
                currentCredits: editor.currentTotalCredits(),
                onBypassChanged: setBypassAllowed,
              ),
            )),
                // Outside the RepaintBoundary, so exports never include it.
                if (tt.selectedSections.isEmpty)
                  Center(
                    child: SingleChildScrollView(
                      child: EmptyTimetableCard(
                        onCompulsory: autoLoadCDCs,
                        onSamples: () => openTool(AppTool.sampleTimetables),
                        onGenerate: openGenerator,
                        onAddSwap: openAddSwap,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showStatsSheet(BuildContext context) {
    showTimetableStats(
      context,
      timetable: () => currentTimetable,
      revision: editor.selectionRevision,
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
        isSaving
            ? 'Saving'
            : hasUnsavedChanges
            ? 'Unsaved'
            : 'Saved';
    final statusColor =
        isSaving || hasUnsavedChanges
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
      if (!isCompactLayout)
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
                exportTimetableToFile(context, currentTimetable);
                break;
              case 'export_ics':
                exportTimetableToIcs(context, currentTimetable);
                break;
              case 'calendar_feed':
                showLiveCalendarLink(context, currentTimetable);
                break;
              case 'export_png':
                exportTimetableToPng(context, currentTimetable, timetableService);
                break;
            }
          },
          itemBuilder:
              (context) => [
                _menuRow('export_ics', Icons.calendar_today_outlined, 'Export calendar (.ics)'),
                if (authService.isAuthenticated && !ConfigService().calendarFeedsOff)
                  _menuRow('calendar_feed', Icons.event_repeat_rounded, 'Live calendar link'),
                _menuRow('export_png', Icons.image_outlined, 'Export image (.png)'),
                const PopupMenuDivider(),
                _menuRow('import_tt', Icons.file_download_outlined, 'Import .tt file'),
                _menuRow('export_tt', Icons.file_upload_outlined, 'Export .tt file'),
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
              exportTimetableToFile(context, currentTimetable);
              break;
            case 'export_ics':
              exportTimetableToIcs(context, currentTimetable);
              break;
            case 'calendar_feed':
              showLiveCalendarLink(context, currentTimetable);
              break;
            case 'export_png':
              exportTimetableToPng(context, currentTimetable, timetableService);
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
                _menuRow('share', Icons.ios_share_rounded, 'Share timetable'),
              ],
              _menuRow('page_info', Icons.info_outline_rounded, 'About this editor'),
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
                _menuRow('import_tt', Icons.file_download_outlined, 'Import .tt file'),
                _menuRow('export_tt', Icons.file_upload_outlined, 'Export .tt file'),
                _menuRow('export_ics', Icons.calendar_today_outlined, 'Export calendar'),
                if (authService.isAuthenticated && !ConfigService().calendarFeedsOff)
                  _menuRow('calendar_feed', Icons.event_repeat_rounded, 'Live calendar link'),
                _menuRow('export_png', Icons.image_outlined, 'Export image'),
              ],
              const PopupMenuDivider(),
              _menuRow('appearance', Icons.palette_outlined, 'Appearance'),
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
              _menuRow('github', Icons.star_border_rounded, 'Star on GitHub'),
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
                                child: CollapsedCoursesRail(
                                  onExpand: () => setState(() => _coursesCollapsed = false),
                                  onAddSwap: openAddSwap,
                                  onGenerate: openGenerator,
                                ),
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
        MobileEditorDock(
          unsaved: hasUnsavedChanges,
          saving: isSaving,
          onCourses: _showMobileCourses,
          onBuild: () => _showMobileBuildActions(context),
          onSave: saveTimetable,
        ),
      ],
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
        final courses = await CourseDataService().fetchCourses();
        final clashWarnings = ClashDetector.detectClashes(
          importedTimetable.selectedSections,
          courses,
        );

        final updatedImportedTimetable = importedTimetable.copyWith(
          availableCourses: courses,
          clashWarnings: clashWarnings,
          // Imported files must not inherit control of another timetable's share.
          shareId: () => null,
        );

        await timetableService.saveTimetable(updatedImportedTimetable);

        if (!mounted) return;
        filteredCourses = updatedImportedTimetable.availableCourses;
        editor.currentTimetable = updatedImportedTimetable;
        // Those steps belong to the timetable this one replaced.
        undoRedoService.clear();
        markUnsaved(false);

        ToastService.showSuccess(
          'Timetable "${importedTimetable.name}" imported',
        );
      }
    } catch (e) {
      showErrorDialog('Import failed: $e');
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: userSettingsService,
      builder: (context, child) {
        if (_isLoading) {
          return const Scaffold(body: TimetableListSkeleton());
        }

        if (currentTimetable == null) {
          return Scaffold(
            appBar: AppDesign.appBar(
              context,
              titleWidget: AppDesign.appLogo(context),
            ),
            body: EmptyStateWidget(
              icon: Icons.error_outline,
              title: 'Couldn\'t load that timetable',
              subtitle: 'Check your connection, then try again.',
              actionLabel: 'Try again',
              actionIcon: Icons.refresh_rounded,
              onAction: () {
                // Show the skeleton again so the tap visibly does something.
                setState(() => _isLoading = true);
                _loadTimetable();
              },
            ),
          );
        }

        final isWideScreen = ResponsiveService.isDesktop(context);

        return GestureDetector(
          onHorizontalDragUpdate: (_) {},
          child: wrapWithKeyboardShortcuts(
            Scaffold(
              appBar: AppDesign.appBar(
                context,
                titleWidget: buildEditorTitle(standalone: _isStandalone),
                leading:
                    _isStandalone
                        ? null
                        : IconButton(
                          icon: const Icon(Icons.arrow_back),
                          // maybePop, so the editor's unsaved-changes guard is
                          // asked.
                          onPressed: () => Navigator.maybePop(context),
                          tooltip: 'Back',
                        ),
                actions: buildCommonActions(),
              ),
              body: buildBodyLayout(isWideScreen),
            ),
          ),
        );
      },
    );
  }
}

PopupMenuItem<String> _menuRow(String value, IconData icon, String title) =>
    PopupMenuItem(
      value: value,
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        contentPadding: EdgeInsets.zero,
      ),
    );
