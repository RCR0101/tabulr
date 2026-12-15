import 'dart:async';
import 'package:flutter/material.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../services/core/timetable_service.dart';
import '../services/data/auth_service.dart';
import '../services/ui/page_leave_warning_service.dart';
import '../services/ui/toast_service.dart';
import '../utils/app_routes.dart';
import '../widgets/common/app_dialog.dart';
import '../services/data/campus_service.dart';
import '../services/data/course_data_service.dart';
import '../services/data/courses_master_service.dart';
import '../services/data/user_settings_service.dart';
import '../services/ui/responsive_service.dart';
import '../utils/design_constants.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/timetable_changes_dialog.dart';
import '../mixins/timetable_editor_mixin.dart';
import '../services/ui/tutorial_service.dart';

class HomeScreen extends StatefulWidget {
  final Timetable? timetable;
  final Function(bool)? onUnsavedChangesChanged;

  const HomeScreen({super.key, this.timetable, this.onUnsavedChangesChanged});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Kept for backward compatibility — redirects to [HomeScreen].
class HomeScreenWithTimetable extends StatelessWidget {
  final Timetable timetable;
  final Function(bool)? onUnsavedChangesChanged;

  const HomeScreenWithTimetable({
    super.key,
    required this.timetable,
    this.onUnsavedChangesChanged,
  });

  @override
  Widget build(BuildContext context) {
    return HomeScreen(
      timetable: timetable,
      onUnsavedChangesChanged: onUnsavedChangesChanged,
    );
  }
}

class _HomeScreenState extends State<HomeScreen>
    with TimetableEditorMixin<HomeScreen> {
  final TimetableService _timetableService = TimetableService();
  final AuthService _authService = AuthService();
  final PageLeaveWarningService _pageLeaveWarning = PageLeaveWarningService();
  final UserSettingsService _userSettingsService = UserSettingsService();
  final GlobalKey _timetableKey = GlobalKey();
  Timetable? _timetable;
  List<Course> _filteredCourses = [];
  bool _isLoading = true;
  bool _hasUnsavedChanges = false;

  // Bumped per timetable load; a stale campus-change reload that finishes late
  // compares unequal and drops its result instead of overwriting fresher data.
  int _loadSeq = 0;
  bool _isSaving = false;
  StreamSubscription<Campus>? _campusSubscription;

  bool get _isStandalone => widget.timetable == null;

  @override
  Timetable? get currentTimetable => _timetable;
  @override
  bool get isSaving => _isSaving;
  @override
  set isSaving(bool v) => _isSaving = v;
  @override
  bool get hasUnsavedChanges => _hasUnsavedChanges;
  @override
  set hasUnsavedChanges(bool v) => _hasUnsavedChanges = v;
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
  void setCurrentTimetable(Timetable tt) => _timetable = tt;

  @override
  void initState() {
    super.initState();
    if (_isStandalone) {
      _loadTimetable();
      _offerSignInForSharedLink();
      _campusSubscription = CampusService.campusChangeStream.listen((_) {
        _loadTimetable();
      });
    } else {
      _timetable = widget.timetable;
      _filteredCourses = _timetable!.availableCourses;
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
        _timetable = widget.timetable;
        _filteredCourses = _timetable!.availableCourses;
      });
    }
  }

  @override
  void dispose() {
    disposeSavedIndicator();
    _campusSubscription?.cancel();
    // Leaving the editor (incl. discarding unsaved changes) must drop the web
    // beforeunload prompt so it doesn't linger on other screens.
    _pageLeaveWarning.clear('timetable');
    super.dispose();
  }

  @override
  void onCampusChanged(Campus campus) async {
    // The timetable is about to be replaced with another campus's. Undo
    // snapshots hold the old campus's sections, and undoing restored them into
    // the new timetable.
    undoRedoService.clear();
    CourseDataService().clearCache();
    CoursesMasterService().clear();
    CoursesMasterService().loadForCampus(forceRefresh: true);

    if (_isStandalone) {
      _loadTimetable();
      ToastService.showInfo(
        'Switched to ${CampusService.getCampusDisplayName(campus)} campus',
      );
    } else {
      try {
        final courseDataService = CourseDataService();
        final newCourses = await courseDataService.fetchCourses();
        if (!mounted) return;
        setState(() {
          _timetable = Timetable(
            id: _timetable!.id,
            name: _timetable!.name,
            createdAt: _timetable!.createdAt,
            updatedAt: DateTime.now(),
            campus: campus,
            availableCourses: newCourses,
            selectedSections: [],
            clashWarnings: [],
          );
          _filteredCourses = newCourses;
          _hasUnsavedChanges = true;
        });
        markUnsaved(true);
        ToastService.showInfo(
          'Switched to ${CampusService.getCampusDisplayName(campus)} campus. Timetable cleared.',
        );
      } catch (e) {
        ToastService.showError('Error switching campus: $e');
      }
    }
  }

  /// A guest who arrived on a `/s/<code>` link cannot read it (shares are
  /// BITS-only in firestore.rules), and only the signed-in timetable list
  /// imports one. Say so instead of dropping the link. The code is left in
  /// place either way, so signing in later this visit still imports it.
  void _offerSignInForSharedLink() {
    if (AppRoutes.pendingShareCode == null || !_authService.isGuest) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final signIn = await AppDialog.confirm(
        context: context,
        icon: Icons.group_add_outlined,
        title: 'A friend shared a timetable with you',
        message:
            'Shared timetables open only for BITS Google accounts. Sign in '
            'to add it to your timetables. Anything you made as a guest '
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
        _timetable = timetable;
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
            'Course data is not available. Please contact the administrator to upload the latest timetable data.';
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

        if (_timetable == null) {
          return Scaffold(
            appBar: AppDesign.appBar(
              context,
              titleWidget: AppDesign.appLogo(context),
            ),
            body: EmptyStateWidget(
              icon: Icons.error_outline,
              title: 'Failed to load timetable',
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
                          // maybePop, not pop: the editor's PopScope guard only sees
                          // pops that go through the pop-disposition machinery, so an
                          // unconditional pop here would skip the unsaved-changes
                          // prompt.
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
