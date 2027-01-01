import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../constants/app_constants.dart';
import '../services/data/cgpa_service.dart';
import '../utils/page_transitions.dart';
import '../utils/course_utils.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/short_page.dart';
import '../services/core/cgpa_calculator_controller.dart';
import '../services/data/auth_service.dart';
import '../services/ui/responsive_service.dart';
import '../widgets/auto_load_cdc_dialog.dart';
import '../services/ui/toast_service.dart';
import '../services/ui/page_leave_warning_service.dart';
import '../widgets/error_dialog.dart';
import '../widgets/common/accent_panel.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/course_picker.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/app_loading_overlay.dart';
import '../widgets/common/tabulr_surface.dart';
import '../services/parsers/performance_sheet_parser.dart';
import '../models/cgpa_data.dart';
import '../models/course_type.dart';
import '../models/all_course.dart';
import '../utils/page_info_helper.dart';

import 'cgpa_target_screen.dart';
import 'cgpa_trajectory_screen.dart';
import '../utils/design_constants.dart';
import '../widgets/command_palette.dart';
import '../widgets/app_destinations.dart';
import '../widgets/tutorial_service.dart';
import '../services/core/timetable_service.dart';
import '../widgets/cgpa/course_selection_dialog.dart';
import '../widgets/cgpa/first_visit.dart';
import '../widgets/cgpa/import_choices.dart';
import '../widgets/cgpa/semester_list.dart';
import '../widgets/common/app_tappable.dart';
import '../widgets/cgpa/performance_sheet_preview_dialog.dart';
import '../widgets/cgpa/grade_picker.dart';

class CGPACalculatorScreen extends StatefulWidget {
  const CGPACalculatorScreen({super.key, this.timetableService});

  final TimetableService? timetableService;

  /// Test seam: grades without Firestore.
  @visibleForTesting
  static CGPACalculatorController Function()? controllerForTest;

  @override
  State<CGPACalculatorScreen> createState() => _CGPACalculatorScreenState();
}

class _CGPACalculatorScreenState extends State<CGPACalculatorScreen>
    with TickerProviderStateMixin {
  final CGPACalculatorController _controller =
      CGPACalculatorScreen.controllerForTest?.call() ??
      CGPACalculatorController();
  final AuthService _authService = AuthService();
  bool get _signedIn =>
      CGPACalculatorScreen.controllerForTest != null ||
      _authService.isAuthenticated;
  late final TimetableService _timetableService = widget.timetableService ?? TimetableService();

  late TabController _tabController;

  /// Chose to type the grades in, so the usual page shows though it is empty.
  bool _byHand = false;
  bool get _nothingYet =>
      _controller.semesters.isNotEmpty &&
      _controller.cgpaData.semesters.values.every((s) => s.courses.isEmpty);

  void _rebuildTabController({int? initialIndex}) {
    final prevIndex = _tabController.index;
    _tabController.dispose();
    final idx = (initialIndex ?? prevIndex).clamp(
      0,
      (_controller.semesters.length - 1).clamp(0, 999),
    );
    _tabController = TabController(
      length: _controller.semesters.length,
      vsync: this,
      initialIndex: idx,
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) setState(() {});
    });
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 0, vsync: this);
    _controller.addListener(_onControllerChanged);
    _loadData();
    _registerPaletteActions();
  }

  void _onControllerChanged() {
    // Keep the web "unsaved changes" prompt in sync with pending semester edits.
    PageLeaveWarningService().setUnsaved('cgpa', _controller.hasUnsavedChanges);
    if (mounted) setState(() {});
  }

  void _openTarget([CgpaTargetTab? tab]) =>
      Navigator.push(
        context,
        FadeSlidePageRoute<void>(
          page: CgpaTargetScreen(
            cgpaData: _controller.cgpaData,
            profileId: _controller.profileId,
            initialTab: tab,
          ),
        ),
      );

  void _openTrends() => Navigator.push(
    context,
    FadeSlidePageRoute<void>(
      page: CgpaTrajectoryScreen(
        cgpaData: _controller.cgpaData,
        profileId: _controller.profileId,
      ),
    ),
  );

  Widget _analysis({required bool compact}) => PopupMenuButton<VoidCallback>(
    clipBehavior: Clip.antiAlias,
    tooltip: compact ? 'Analysis' : 'See it by semester',
    onSelected: (open) => open(),
    itemBuilder: (_) => [
      if (compact) ...[
        PopupMenuItem(value: _openTarget, child: const Text('Reach a target')),
        PopupMenuItem(value: _openTrends, child: const Text('Trends')),
        const PopupMenuDivider(),
      ],
      PopupMenuItem(
        value: _showSemesterSGPADetails,
        child: const Text('SGPA by semester'),
      ),
      PopupMenuItem(
        value: _showSemesterCreditsDetails,
        child: Text(
          '${_creditWord[0].toUpperCase()}${_creditWord.substring(1)} by semester',
        ),
      ),
    ],
    icon: compact ? null : const Icon(Icons.bar_chart_rounded),
    child: compact
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Analysis',
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: Theme.of(context).colorScheme.primary),
                ),
                const Icon(Icons.arrow_drop_down),
              ],
            ),
          )
        : null,
  );

  void _registerPaletteActions() {
    CommandPaletteActions.register(
      DrawerScreen.cgpaCalculator,
      () => [
        CommandPaletteEntry(
          label: 'Reach a target',
          subtitle: 'The grades you need this semester',
          icon: Icons.calculate_outlined,
          category: CommandCategory.context,
          onSelect: _openTarget,
        ),
        CommandPaletteEntry(
          label: 'Retakes',
          subtitle: 'Which courses are worth taking again',
          icon: Icons.bolt_outlined,
          category: CommandCategory.context,
          onSelect: () => _openTarget(CgpaTargetTab.retakes),
        ),
        CommandPaletteEntry(
          label: 'CGPA Trends',
          subtitle: 'Chart your SGPA and CGPA over time',
          icon: Icons.show_chart,
          category: CommandCategory.context,
          onSelect: _openTrends,
        ),
        CommandPaletteEntry(
          label: 'Add compulsory courses',
          subtitle: 'Auto-load compulsory courses',
          icon: Icons.school_outlined,
          category: CommandCategory.context,
          onSelect: _loadCDCs,
        ),
        CommandPaletteEntry(
          label: 'Import from timetable',
          subtitle: 'Import courses from a timetable',
          icon: Icons.file_download_outlined,
          category: CommandCategory.context,
          onSelect: _importCoursesFromTimetable,
        ),
        CommandPaletteEntry(
          label: 'Import Performance Sheet',
          subtitle: 'Import grades from PDF',
          icon: Icons.picture_as_pdf_outlined,
          category: CommandCategory.context,
          onSelect: _importFromPerformanceSheet,
        ),
      ],
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    PageLeaveWarningService().clear('cgpa');
    CommandPaletteActions.unregister(DrawerScreen.cgpaCalculator);
    super.dispose();
  }

  /// Switches between the main record and the account's profiles. Each is a
  /// separate set of semesters, e.g. a what-if copy, or a sibling's grades.
  Widget _buildProfileMenu() {
    final active = _controller.profileId;
    return PopupMenuButton<String>(
      clipBehavior: Clip.antiAlias,
      borderRadius: AppDesign.buttonBorderRadius(context),
      tooltip: 'Switch record',
      onSelected: _onProfileAction,
      itemBuilder:
          (_) => [
            CheckedPopupMenuItem(
              value: 'open:',
              checked: active == null,
              child: const Text(CGPACalculatorController.mainProfileName),
            ),
            for (final p in _controller.profiles)
              CheckedPopupMenuItem(
                value: 'open:${p.id}',
                checked: active == p.id,
                child: Text(p.name, overflow: TextOverflow.ellipsis),
              ),
            const PopupMenuDivider(),
            if (_controller.cgpaData.uniqueCourseCount > 0)
              PopupMenuItem(
                value: 'copy',
                child: ListTile(
                  leading: const Icon(Icons.copy_rounded),
                  title: Text(active == null ? 'Copy my record, to try things' : 'Copy this profile'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            const PopupMenuItem(
              value: 'new',
              child: ListTile(
                leading: Icon(Icons.add_rounded),
                title: Text('New profile'),
                contentPadding: EdgeInsets.zero,
              ),
            ),
            if (active != null) ...[
              const PopupMenuItem(
                value: 'rename',
                child: ListTile(
                  leading: Icon(Icons.edit_outlined),
                  title: Text('Rename this profile'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  leading: Icon(Icons.delete_outline),
                  title: Text('Delete this profile'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.person_outline,
              size: 18,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                _controller.profileName,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            Icon(
              Icons.arrow_drop_down,
              color: Theme.of(context).colorScheme.primary,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onProfileAction(String action) async {
    if (action.startsWith('open:')) {
      final id = action.substring(5);
      final target = id.isEmpty ? null : id;
      if (target == _controller.profileId) return;
      if (!await _confirmDiscardEdits()) return;
      await _controller.switchProfile(target);
      if (mounted) setState(() => _rebuildTabController(initialIndex: _controller.latestIndex));
      return;
    }
    switch (action) {
      case 'new' || 'copy':
        final copy = action == 'copy';
        final name = await _askProfileName(
          title: copy ? 'Name the copy' : 'New profile',
          initialValue: copy ? 'What-if' : null,
          confirmLabel: 'Create',
        );
        if (name == null || !await _confirmDiscardEdits()) return;
        if (await _controller.createProfile(name, copy: copy)) {
          if (mounted) setState(() => _rebuildTabController(initialIndex: _controller.latestIndex));
          ToastService.showSuccess(
            copy
                ? 'You are in "$name". Your own record stays as it is.'
                : 'Created "$name". It starts empty.',
          );
        } else {
          ToastService.showError('Could not create the profile. Try again.');
        }
      case 'rename':
        final name = await _askProfileName(
          title: 'Rename profile',
          initialValue: _controller.profileName,
          confirmLabel: 'Rename',
        );
        if (name == null) return;
        if (!await _controller.renameProfile(name)) {
          ToastService.showError('Could not rename the profile. Try again.');
        }
      case 'delete':
        final name = _controller.profileName;
        final ok = await AppDialog.confirm(
          context: context,
          title: 'Delete "$name"?',
          message:
              'Every semester and grade in this profile is deleted. '
              '${CGPACalculatorController.mainProfileName} is not affected.',
          confirmLabel: 'Delete',
          isDangerous: true,
        );
        if (!ok) return;
        if (await _controller.deleteProfile()) {
          if (mounted) setState(() => _rebuildTabController(initialIndex: _controller.latestIndex));
          ToastService.showSuccess('Deleted "$name"');
        } else {
          ToastService.showError('Could not delete the profile. Try again.');
        }
    }
  }

  /// Switching record drops edits that were never saved, so ask first.
  Future<bool> _confirmDiscardEdits() async {
    if (!_controller.hasUnsavedChanges) return true;
    return AppDialog.confirmLeave(
      context: context,
      message: 'Some semesters have grades you haven\'t saved.',
      verb: 'switch',
      save: () async {
        final saved = await _controller.saveAll();
        if (!saved) {
          ToastService.showError('Some grades could not be saved. Try again.');
        }
        return saved;
      },
    );
  }

  Future<String?> _askProfileName({
    required String title,
    String? initialValue,
    required String confirmLabel,
  }) async {
    final raw = await AppDialog.input(
      context: context,
      title: title,
      initialValue: initialValue,
      hint: 'Profile name',
      confirmLabel: confirmLabel,
    );
    final name = raw?.trim() ?? '';
    if (name.isEmpty) return null;
    if (name.length > 40) {
      ToastService.showError('Keep the name under 40 characters.');
      return null;
    }
    return name;
  }

  Future<void> _loadData() async {
    await _controller.loadData();
    if (!mounted) return;
    if (_controller.semesters.isNotEmpty) {
      final first = _tabController.length == 0;
      _rebuildTabController(initialIndex: first ? _controller.latestIndex : null);
    }
    if (_controller.restoredDraft) {
      ToastService.showInfo(
        'We brought back grades that hadn\'t been saved to your account. '
        'Check them, then press Save.',
      );
    }
    // Its stops are on the page that comes after the first choice.
    if (mounted && !_nothingYet) {
      // Robust auto-start (survives the cold-start auth/layout race); the
      // skipper spotlight is handled internally when the tour is already done.
      TutorialService().autoStart(
        context,
        DrawerScreen.cgpaCalculator,
        isMounted: () => mounted,
      );
    }
  }

  Future<void> _saveSemester(String semesterName) async {
    final result = await _controller.saveSemester(semesterName);
    // Save means everything changed, not just the semester on screen.
    final others =
        result != SemesterSaveResult.failed && _controller.hasUnsavedChanges;
    final kept = !others || await _controller.saveAll();
    if (!mounted) return;
    switch (result) {
      case SemesterSaveResult.saved || SemesterSaveResult.nothingToSave when !kept:
        ToastService.showWarning('Some semesters could not be saved. Press Save again.');
      case SemesterSaveResult.saved:
        ToastService.showSuccess(others ? 'All semesters saved' : 'Semester saved');
      case SemesterSaveResult.nothingToSave:
        others
            ? ToastService.showSuccess('All semesters saved')
            : ToastService.showInfo('Nothing to save');
      case SemesterSaveResult.failed:
        ToastService.showWarning(
          'Couldn\'t reach your account, so these grades are saved on this '
          'device. Press Save again when you\'re back online.',
        );
      case SemesterSaveResult.unreadable:
        ToastService.showError(
          "Not saved: what you had in this semester couldn't be loaded, and "
          'saving would replace it. Reload the page and try again.',
        );
    }
  }

  Future<void> _import() async {
    final how = await askHowToImport(context);
    if (!mounted) return;
    switch (how) {
      case GradeImport.sheet:
        await _importFromPerformanceSheet();
      case GradeImport.timetable:
        await _importCoursesFromTimetable();
      case GradeImport.compulsory:
        await _loadCDCs();
      case null:
    }
  }

  Future<void> _importCoursesFromTimetable() async {
    try {
      final allTimetables = await _timetableService.getAllTimetables();

      if (allTimetables.isEmpty) {
        ToastService.showWarning(
          'No timetables yet. Create one first, then import its courses here.',
        );
        return;
      }

      if (!mounted) return;

      final selectedCourses = await CourseSelectionDialog.open(
        context,
        timetables: allTimetables,
        semesters: _controller.semesters,
        initialSemester: _controller.semesters[_tabController.index],
      );

      if (selectedCourses == null || selectedCourses.isEmpty) return;

      final (added: importedCount, :leftOut) = _controller
          .importCoursesFromTimetable(selectedCourses);
      _rebuildTabController();

      if (mounted && leftOut.isNotEmpty) {
        _showLeftOut(importedCount, leftOut);
      } else if (mounted && importedCount > 0) {
        ToastService.showSuccess(
          'Imported $importedCount course${importedCount != 1 ? 's' : ''}',
        );
      } else if (mounted) {
        ToastService.showInfo('Those courses are already in your record.');
      }
    } catch (e) {
      if (mounted) _showErrorDialog('Error importing courses: $e');
    }
  }

  Future<void> _importFromPerformanceSheet() async {
    var waiting = false;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        withData: true,
      );

      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      if (file.bytes == null) {
        ToastService.showError(
          'Could not read that file. It may be empty or corrupted. Try selecting it again.',
        );
        return;
      }

      if (mounted) {
        AppLoadingOverlay.show(
          context,
          message: 'Reading your performance sheet…',
        );
        waiting = true;
      }

      final parsed = await PerformanceSheetParser.parse(
        file.bytes!,
        onPicture: () {
          if (!mounted) return;
          Navigator.of(context).pop();
          AppLoadingOverlay.show(
            context,
            message: 'This PDF is a picture, so Tabulr is reading it by eye. '
                'It takes about ten seconds…',
          );
        },
      );

      if (!mounted) return;
      Navigator.of(context).pop();
      waiting = false;

      if (parsed.totalCourses == 0) {
        ErrorDialog.show(
          context,
          parsed.warnings.firstOrNull ?? 'Could not find any courses in that PDF.',
          translate: false,
        );
        return;
      }

      final confirmed = await PerformanceSheetPreviewDialog.open(
        context,
        parsed: parsed,
        allCourses: _controller.allCourses,
      );

      if (confirmed != true) return;

      final importResult = await _controller.importPerformanceSheetData(parsed);
      _rebuildTabController(initialIndex: _controller.latestIndex);

      if (mounted) {
        if (importResult.saveSuccess && importResult.leftOut.isNotEmpty) {
          _showLeftOut(importResult.importedCount, importResult.leftOut);
        } else if (importResult.saveSuccess) {
          ToastService.showSuccess(
            'Imported ${importResult.importedCount} courses from ${parsed.semesters.length} semesters',
          );
        } else {
          ToastService.showWarning(
            'Your grades were imported, but we couldn\'t reach your account. '
            'They are saved on this device. Press Save when you\'re back online.',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        if (waiting) Navigator.of(context).pop();
        _showErrorDialog('Error importing from Performance Sheet: $e');
      }
    }
  }

  /// Names the courses an import kept out, since a record is counted in units
  /// or credit hours and never both.
  void _showLeftOut(int added, List<String> codes) {
    final kind =
        _controller.cgpaData.isInCreditHours ?? false ? 'credit hours' : 'units';
    AppDialog.adaptive<void>(
      context: context,
      title: 'Import results',
      subtitle: '$added added · ${codes.length} skipped',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('These courses have no $kind listed for your record.'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final code in codes) Chip(label: Text(code))],
          ),
        ],
      ),
    );
  }

  Future<void> _loadCDCs() async {
    try {
      final semesterName = _controller.semesters[_tabController.index];
      final result = await AppDialog.open<AutoLoadCDCResult>(
        context: context,
        builder: (_) => AutoLoadCDCDialog(semester: semesterName),
      );

      if (result == null || !mounted) return;

      final (added: importedCount, :leftOut) = await _controller.loadCDCs(
        primaryBranch: result.primaryBranch,
        secondaryBranch: result.secondaryBranch,
        semester: result.semester,
        targetSemester: semesterName,
        chosen: result.chosen,
        batch: result.batch,
      );

      if (mounted) {
        if (leftOut.isNotEmpty) {
          _showLeftOut(importedCount, leftOut);
        } else if (importedCount > 0) {
          ToastService.showSuccess(
            'Added $importedCount compulsory course${importedCount != 1 ? 's' : ''} to $semesterName',
          );
        } else {
          ToastService.showInfo(
            '$semesterName already has the compulsory courses of ${result.semester}',
          );
        }
      }
    } catch (e) {
      if (mounted) _showErrorDialog('Error loading CDCs: $e');
    }
  }

  /// One line a semester, with [value] on the right.
  void _showBreakdown({
    required String title,
    required String total,
    required IconData icon,
    required String Function(SemesterData semester) value,
    required String Function(SemesterData semester) detail,
  }) {
    final semesters = [
      for (final e in _controller.cgpaData.orderedSemesters)
        if (e.value.courses.isNotEmpty) e,
    ];
    if (semesters.isEmpty) return;
    final theme = Theme.of(context);
    AppDialog.adaptive(
      context: context,
      title: title,
      subtitle: total,
      icon: icon,
      content: Column(
        children: [
          for (final (i, e) in semesters.indexed) ...[
            if (i > 0) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.key, style: theme.textTheme.titleSmall),
                        Text(
                          detail(e.value),
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Text(value(e.value), style: theme.textTheme.titleLarge),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _courseCount(SemesterData s) =>
      '${s.courses.length} course${s.courses.length == 1 ? '' : 's'}';

  static String _breakdownCount(SemesterData semester) {
    final pending = semester.courses.where((c) => c.grade == null).length;
    return [_courseCount(semester), if (pending > 0) '$pending pending'].join(' · ');
  }

  String get _creditWord =>
      _controller.cgpaData.isInCreditHours == true ? 'credit hours' : 'units';

  void _showSemesterSGPADetails() => _showBreakdown(
    title: 'SGPA by semester',
    total: 'CGPA ${gradeAverage(_controller.cgpaData.cgpa)}',
    icon: Icons.analytics_outlined,
    value: (s) => gradeAverage(s.sgpa),
    detail:
        (s) =>
            s.mixesCreditBasis
                // An average of units and contact hours isn't an SGPA.
                ? 'Mixes units and credit hours, so this is not a true SGPA'
                : '${_breakdownCount(s)} · ${wholeOrDecimal(s.totalCredits)} graded '
                    '$_creditWord',
  );

  double get _allCredits =>
      _controller.cgpaData.semesters.values.fold(0, (sum, s) => sum + s.totalCredits);

  void _showSemesterCreditsDetails() => _showBreakdown(
    title:
        '${_creditWord[0].toUpperCase()}${_creditWord.substring(1)} by semester',
    total:
        '${wholeOrDecimal(_allCredits)} graded $_creditWord'
        '${_allCredits == _controller.cgpaData.effectiveTotalCredits ? '' : ', with repeats counted each time'}',
    icon: Icons.school_outlined,
    value: (s) => wholeOrDecimal(s.totalCredits).toString(),
    detail: _breakdownCount,
  );

  void _removeSemester(String semesterName) async {
    final confirmed = await AppDialog.confirm(
      context: context,
      title: 'Remove semester',
      message: 'Remove "$semesterName" and all its courses?',
      confirmLabel: 'Remove',
      isDangerous: true,
    );

    if (confirmed) {
      if (!await _controller.removeSemester(semesterName)) {
        ToastService.showError(
          'Could not remove $semesterName. Check your connection and try again.',
        );
        return;
      }
      if (mounted) setState(_rebuildTabController);
    }
  }

  /// A semester label in plain English, noting when it is one the record is
  /// missing.
  String _describeSemester(String name) {
    final order = SemesterConstants.all.indexOf(name);
    final fillsGap =
        order >= 0 &&
        _controller.semesters.any(
          (s) => SemesterConstants.all.indexOf(s) > order,
        );

    final parts = name.split('-');
    final what =
        parts.length == 2
            ? 'Year ${parts[0]}, semester ${parts[1]}'
            : 'Summer term';
    return fillsGap ? '$what (missing from your record)' : what;
  }

  void _addCustomSemester() {
    final nextNormal = _controller.nextNormalSemester();
    final nextSummer = _controller.nextSummerTerm();
    AppDialog.adaptive(
      context: context,
      title: 'Add semester',
      icon: Icons.add_rounded,
      content: Column(
        children: [
          for (final (name, icon, key) in [
            ('Semester $nextNormal', Icons.school_outlined, nextNormal),
            (nextSummer, Icons.wb_sunny_outlined, nextSummer),
          ])
            AppDialogOption(
              icon: icon,
              title: name,
              subtitle: _describeSemester(key),
              onTap: () {
                Navigator.pop(context);
                if (_controller.addSemester(key)) {
                  _rebuildTabController(
                    initialIndex: _controller.semesters.indexOf(key),
                  );
                }
              },
            ),
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }

  /// Every semester at once, so the last is as close as the first.
  void _pickSemester(int index) {
    final semesters = _controller.semesters;
    void close(VoidCallback then) {
      Navigator.pop(context);
      then();
    }

    AppDialog.adaptive(
      context: context,
      title: 'Go to semester',
      icon: Icons.calendar_view_month_outlined,
      content: SemesterPicker(
        semesters: semesters,
        data: _controller.cgpaData,
        selected: index,
        onSelect: (i) => close(() => _tabController.animateTo(i)),
        onAdd: () => close(_addCustomSemester),
        onRemove:
            semesters.length > 1
                ? () => close(() => _removeSemester(semesters[index]))
                : null,
      ),
    );
  }

  Widget _buildMobileSemesterTitle() {
    final semesters = _controller.semesters;
    if (semesters.isEmpty) return const Text('CGPA Calculator');
    final index = _tabController.index.clamp(0, semesters.length - 1);
    final current = semesters[index];

    return Tooltip(
      key: TutorialKeys.semesterTabs,
      message: 'Switch semester',
      child: AppTappable(
        onTap: () => _pickSemester(index),
        borderRadius: AppDesign.buttonBorderRadius(context),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                'CGPA · $current',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.expand_more_rounded, size: 20),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_signedIn) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'CGPA Calculator'),
        body: EmptyStateWidget(
          icon: Icons.lock_outline,
          title: 'Sign in to use the CGPA calculator',
          subtitle:
              'Your semester grades and GPA history sync to your account.',
          actionLabel: 'Back',
          actionIcon: Icons.arrow_back,
          onAction: () => Navigator.pop(context),
        ),
      );
    }

    if (_controller.isLoading) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'CGPA Calculator'),
        body: const CourseListSkeleton(),
      );
    }

    if (_controller.loadFailed) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'CGPA Calculator'),
        body: EmptyStateWidget(
          icon: Icons.cloud_off_outlined,
          title: "Couldn't load your grades",
          subtitle: 'They are safe. Check your connection and try again.',
          actionLabel: 'Try again',
          actionIcon: Icons.refresh,
          onAction: _loadData,
        ),
      );
    }

    final isMobile = ResponsiveService.isMobile(context);

    final firstVisit = !_byHand && _nothingYet;
    final semesterPages = TabBarView(
      controller: _tabController,
      children: _controller.semesters.map(_buildSemesterView).toList(),
    );

    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: isMobile ? null : 'CGPA Calculator',
        titleWidget: isMobile
            ? firstVisit
                  ? const Text('CGPA')
                  : _buildMobileSemesterTitle()
            : null,
        actions: [
          PageInfoHelper.infoButton(
            context,
            PageInfoHelper.cgpaCalculator,
            key: TutorialKeys.infoCGPA,
          ),
          IconButton(
            icon: const Icon(Icons.refresh, size: 22),
            tooltip: 'Reload data',
            onPressed: _loadData,
          ),
        ],
      ),
      body: ShortPage(
        minHeight: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: _pageInset),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _buildProfileMenu(),
                  if (!firstVisit) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FilledButton.tonalIcon(
                        key: TutorialKeys.cgpaActions,
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        icon: isMobile
                            ? null
                            : const Icon(Icons.download_rounded, size: 18),
                        label: const Text('Import'),
                        onPressed: _import,
                      ),
                    ),
                    if (isMobile)
                      _analysis(compact: true)
                    else ...[
                      TextButton.icon(
                        icon: const Icon(Icons.flag_outlined, size: 18),
                        label: const Text('Reach a target'),
                        onPressed: _openTarget,
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.show_chart, size: 18),
                        label: const Text('Trends'),
                        onPressed: _openTrends,
                      ),
                    ],
                  ],
                ],
              ),
            ),
            if (!firstVisit) _buildCGPASummary(),
            Expanded(
              child: firstVisit
                  ? CgpaFirstVisit(
                      onImport: _importFromPerformanceSheet,
                      onByHand: () => setState(() => _byHand = true),
                    )
                  : isMobile
                  ? semesterPages
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          key: TutorialKeys.semesterTabs,
                          width: 232,
                          child: SemesterList(
                            semesters: _controller.semesters,
                            data: _controller.cgpaData,
                            selected: _tabController.index,
                            onSelect: (i) {
                              _tabController.animateTo(i);
                              setState(() {});
                            },
                            onAdd: _addCustomSemester,
                            onRemove:
                                _controller.semesters.length > 1
                                    ? _removeSemester
                                    : null,
                          ),
                        ),
                        Expanded(child: semesterPages),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  double get _pageInset => ResponsiveService.isMobile(context) ? 12 : 20;

  Widget _buildCGPASummary() {
    final theme = Theme.of(context);
    final data = _controller.cgpaData;
    final side = _pageInset;
    final semesters = data.semesters.length;
    final courses = data.uniqueCourseCount;
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    final summary = Padding(
      key: TutorialKeys.cgpaSummary,
      padding: EdgeInsets.fromLTRB(side, 4, side, 8),
      child: AccentPanel(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('CGPA', style: quiet),
                Text(
                  gradeAverage(data.cgpa),
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 24),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${wholeOrDecimal(data.effectiveTotalCredits)} graded $_creditWord',
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    '$courses course${courses == 1 ? '' : 's'}, '
                    '$semesters semester${semesters == 1 ? '' : 's'}',
                    style: quiet,
                  ),
                ],
              ),
            ),
            if (!ResponsiveService.isMobile(context)) _analysis(compact: false),
          ],
        ),
      ),
    );
    final odd = _controller.cgpaData.oddlyCounted;
    if (odd.isEmpty) return summary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [summary, _buildMixedCreditsNotice(odd)],
    );
  }

  /// Only a record saved before imports were checked can get here.
  Widget _buildMixedCreditsNotice(List<String> odd) {
    final scheme = Theme.of(context).colorScheme;
    final most =
        _controller.cgpaData.semesters.values
                    .expand((s) => s.courses)
                    .firstWhere((c) => !odd.contains(c.courseCode))
                    .isInCreditHours
            ? 'credit hours'
            : 'units';
    return Container(
      width: double.infinity,
      margin: EdgeInsets.fromLTRB(_pageInset, 0, _pageInset, 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, size: 20, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'This CGPA is wrong: your record mixes units and credit hours. '
              'Most of it is in $most. Remove ${odd.join(', ')}, then add '
              '${odd.length == 1 ? 'it' : 'them'} again.',
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSemesterView(String semesterName) {
    final semester = _controller.cgpaData.semesters[semesterName];
    final courses = semester?.courses ?? const <CourseEntry>[];
    final side = _pageInset;

    return Column(
      children: [
        Expanded(
          child:
              courses.isEmpty
                  ? EmptyStateWidget(
                    icon: Icons.menu_book_outlined,
                    title: 'No courses here yet',
                    subtitle: 'Add this semester\'s courses to see its SGPA.',
                    actionLabel: 'Add compulsory courses',
                    actionIcon: Icons.school_outlined,
                    onAction: _loadCDCs,
                    secondaryLabel: 'Import from a timetable',
                    onSecondary: _importCoursesFromTimetable,
                  )
                  : ListView(
                    key: PageStorageKey('cgpa-$semesterName'),
                    padding: EdgeInsets.fromLTRB(side, 4, side, 8),
                    children: [
                      _buildSemesterHeader(semesterName, semester!),
                      TabulrSurface(
                        child: Column(
                          children: [
                            for (final (i, course) in courses.indexed) ...[
                              if (i > 0) const Divider(height: 1),
                              _buildCourseRow(semesterName, i, course),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(side, 8, side, 16),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: AppButton(
                  label: 'Add course',
                  icon: Icons.add_rounded,
                  variant: AppButtonVariant.secondary,
                  onTap: () => _showAddCourseDialog(semesterName),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: AppButton(
                  label: 'Save',
                  icon: Icons.save_rounded,
                  isLoading: _controller.isSaving,
                  onTap: () => _saveSemester(semesterName),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSemesterHeader(String name, SemesterData semester) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    Widget figure(String label, double value) => Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          gradeAverage(value),
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(label, style: quiet),
      ],
    );
    final semesterInfo = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name.contains('Summer') ? name : 'Semester $name',
          style: theme.textTheme.titleMedium,
        ),
        Text(
          '${_courseCount(semester)}, '
          '${wholeOrDecimal(semester.totalCredits)} $_creditWord'
          '${semester.courses.any((c) => c.grade == null) ? ' graded' : ''}',
          style: quiet,
        ),
      ],
    );
    final figures = Wrap(
      spacing: 24,
      runSpacing: 4,
      children: [
        figure('SGPA', semester.sgpa),
        figure('CGPA so far', _controller.cumulativeCgpa(name)),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth < MediaQuery.textScalerOf(context).scale(300)) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [semesterInfo, figures],
            );
          }
          return Row(children: [Expanded(child: semesterInfo), figures]);
        },
      ),
    );
  }

  Widget _buildCourseRow(String semesterName, int index, CourseEntry course) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final normal = course.courseType == CourseType.normal;
    final supersededBy =
        normal
            ? _controller.supersededBy(semesterName, course.courseCode)
            : null;
    final n = course.credits;
    final unit = course.isInCreditHours ? 'credit hour' : 'unit';
    final isMobile = ResponsiveService.isMobile(context);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          course.courseTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          '${course.courseCode}  ·  ${n == 0 && normal ? 'units not known, so its grade is not counted' : '${wholeOrDecimal(n)} $unit${n == 1 ? '' : 's'}'}',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (supersededBy != null)
          Text(
            'Retaken in $supersededBy, so this grade is not counted',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.error,
            ),
          ),
      ],
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: isMobile ? MediaQuery.textScalerOf(context).scale(92) : 164,
          child: GradePicker(
            compact: isMobile,
            value: course.grade,
            grades:
                normal && !_controller.isGoodOrPoor(course.courseCode)
                    ? CGPAService.normalGrades
                    : CGPAService.atcGrades,
            onChanged: (g) => _controller.updateGrade(semesterName, index, g),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.close_rounded, size: 18),
          color: scheme.onSurfaceVariant,
          tooltip: 'Remove course',
          onPressed: () {
            final undo = _controller.removeCourseFromSemester(semesterName, index);
            ToastService.showInfo('Removed ${course.courseCode}',
                actionLabel: 'Undo', onAction: undo);
          },
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
      child: LayoutBuilder(
        builder: (context, box) {
          final minimum = MediaQuery.textScalerOf(context).scale(260);
          if (box.maxWidth < minimum) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [details, actions],
            );
          }
          return Row(
            children: [Expanded(child: details), const SizedBox(width: 12), actions],
          );
        },
      ),
    );
  }

  void _showErrorDialog(String message) {
    ErrorDialog.show(context, message);
  }

  Future<void> _showAddCourseDialog(String semesterName) async {
    final found = <String, AllCourse>{};
    final code = await pickCourse(
      context,
      title: 'Add a course',
      subtitle: 'To $semesterName',
      search: (query) {
        // Don't offer courses already in this semester.
        final existing = {
          ...?_controller.cgpaData.semesters[semesterName]?.courses.map(
            (c) => c.courseCode,
          ),
        };
        final courses = _controller
            .searchCourses(query)
            .where((c) => !existing.contains(c.courseCode));
        found.addAll({for (final c in courses) c.courseCode: c});
        return [for (final c in courses) (code: c.courseCode, title: c.courseTitle)];
      },
    );
    final course = found[code];
    if (course == null || !mounted) return;
    final result = _controller.addCourseToSemester(semesterName, course);
    if (result == AddCourseResult.duplicate) {
      ToastService.showError(
        '${course.courseCode} is already in $semesterName',
      );
    } else if (result == AddCourseResult.basisMismatch) {
      final inHours = _controller.cgpaData.isInCreditHours ?? false;
      ToastService.showError(
        '${course.courseCode} is counted in '
        '${course.isInCreditHours ? 'credit hours' : 'units'}, '
        'and your record is in ${inHours ? 'credit hours' : 'units'}. '
        'A record uses one or the other, never both.',
      );
    }
  }
}
