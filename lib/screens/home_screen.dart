import 'dart:async';
import 'package:flutter/material.dart';
import '../services/ui/secure_logger.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../services/core/timetable_service.dart';
import '../services/data/auth_service.dart';
import '../services/ui/page_leave_warning_service.dart';
import '../services/ui/toast_service.dart';
import '../utils/app_routes.dart';
import '../widgets/common/app_dialog.dart';
import '../services/data/campus_service.dart';
import '../services/data/config_service.dart';
import '../services/data/course_data_service.dart';
import '../services/data/courses_master_service.dart';
import '../services/data/user_settings_service.dart';
import '../services/ui/responsive_service.dart';
import '../utils/design_constants.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/timetable_changes_dialog.dart';
import '../mixins/timetable_editor_mixin.dart';
import '../widgets/tutorial_service.dart';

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
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with TimetableEditorMixin<HomeScreen> {
  late final TimetableService _timetableService =
      widget.timetableService ?? TimetableService();
  final AuthService _authService = AuthService();
  final PageLeaveWarningService _pageLeaveWarning = PageLeaveWarningService();
  final UserSettingsService _userSettingsService = UserSettingsService();
  final GlobalKey _timetableKey = GlobalKey();
  List<Course> _filteredCourses = [];
  bool _isLoading = true;

  // Bumped per timetable load; a stale campus-change reload that finishes late
  // compares unequal and drops its result instead of overwriting fresher data.
  int _loadSeq = 0;

  bool get _isStandalone => widget.timetable == null;

  @override
  GlobalKey get timetableKey => _timetableKey;
  @override
  TimetableService get timetableService => _timetableService;
  @override
  AuthService get authService => _authService;
  @override
  PageLeaveWarningService get pageLeaveWarning => _pageLeaveWarning;
  @override
  UserSettingsService get userSettingsService => _userSettingsService;
  @override
  void onUnsavedChangesChanged(bool value) =>
      widget.onUnsavedChangesChanged?.call(value);
  @override
  List<Course> get filteredCourses => _filteredCourses;
  @override
  set filteredCourses(List<Course> v) => _filteredCourses = v;

  @override
  void initState() {
    super.initState();
    if (_isStandalone) {
      _loadTimetable();
      _offerSignInForSharedLink();
    } else {
      editor.currentTimetable = widget.timetable;
      _filteredCourses = currentTimetable!.availableCourses;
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
        _filteredCourses = currentTimetable!.availableCourses;
      });
    }
  }

  @override
  void dispose() {
    disposeSavedIndicator();
    // Leaving the editor (incl. discarding unsaved changes) must drop the web
    // beforeunload prompt so it doesn't linger on other screens.
    _pageLeaveWarning.clear('timetable');
    super.dispose();
  }

  @override
  void onCampusChanged(Campus campus) async {
    // Undo snapshots hold the old campus's sections.
    undoRedoService.clear();
    CourseDataService().clearCache();
    CoursesMasterService().clear();
    CoursesMasterService().loadForCampus(forceRefresh: true);

    if (_isStandalone) {
      // A guest's page opens their newest timetable and follows it to its
      // campus, so the switch needs a new one. The old one stays saved.
      setState(() => _isLoading = true);
      markUnsaved(false);
      try {
        await _timetableService.createNewTimetable('My Timetable');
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
          _filteredCourses = newCourses;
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
    if (AppRoutes.pendingShareCode == null || !_authService.isGuest) return;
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
        await _authService.signOut();
      } catch (_) {
        ToastService.showError("Couldn't open the sign-in page. Try again.");
      }
    });
  }

  Future<void> _loadTimetable() async {
    final seq = ++_loadSeq;
    try {
      final timetable = await _timetableService.loadTimetable();
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        editor.currentTimetable = timetable;
        _filteredCourses = timetable.availableCourses;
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _userSettingsService,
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
              floatingActionButton: buildFABs(isWideScreen),
            ),
          ),
        );
      },
    );
  }
}
