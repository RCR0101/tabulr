import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/data/auth_service.dart';
import '../services/data/cgpa_service.dart';
import '../services/data/profile_service.dart';
import '../services/ui/toast_service.dart';
import 'common/app_toast.dart';
import 'tutorial_service.dart';
import '../screens/timetables_screen.dart';
import '../screens/calendar_screen.dart' deferred as calendar_screen;
import '../screens/cgpa_calculator_screen.dart'
    deferred as cgpa_calculator_screen;
import '../screens/exam_seating_screen.dart' deferred as exam_seating_screen;
import '../screens/acad_drives_screen.dart';
import '../screens/professors_screen.dart' deferred as professors_screen;
import '../screens/course_announcements_screen.dart'
    deferred as course_announcements_screen;
import '../screens/bug_report_screen.dart' deferred as bug_report_screen;
import '../screens/faq_screen.dart' deferred as faq_screen;
import '../screens/minors_screen.dart' deferred as minors_screen;
import '../screens/guide_screen.dart';
// Deferred: ~7k lines across screens/admin/ that only allowlisted accounts can
// open, otherwise compiled into the bundle every visitor downloads.
import '../screens/admin_screen.dart' deferred as admin_screen;
import '../screens/availability_workspace.dart' deferred as availability;
import '../screens/free_slot_finder_screen.dart'
    deferred as free_slot_finder_screen;
import '../services/data/admin_service.dart';
import '../utils/app_routes.dart';
import '../utils/area_accent.dart';
import 'common/deferred_screen.dart';
import 'common/shimmer_loading.dart';
import 'account_button.dart';
import 'app_destinations.dart';
import '../services/ui/page_leave_warning_service.dart';
import 'common/app_dialog.dart';
import 'app_tools.dart';
import 'app_workspaces.dart';
import 'workspace_frame.dart';
import 'command_palette.dart';
import 'theme_selector_widget.dart';

class AppShell extends StatefulWidget {
  final DrawerScreen initialScreen;

  const AppShell({super.key, this.initialScreen = AppRoutes.defaultScreen});

  /// The mounted shell, if any. Routes pushed over it can't reach it through
  /// the widget tree.
  static _AppShellState? _active;

  /// Switches the screen the shell is showing, under whatever is pushed over
  /// it. Does nothing when no shell is mounted.
  static void goTo(DrawerScreen screen) => _active?._onScreenSelected(screen);

  /// Shows Acad Drives on [code], from another page.
  static void openAcadDrives(String code) {
    requestAcadCourse(code);
    _active?._onScreenSelected(DrawerScreen.acadDrives);
  }

  /// Sets the course Acad Drives shows next, without going there.
  static void requestAcadCourse(String code, {bool papers = false}) {
    final shell = _active;
    final c = code.trim().toUpperCase();
    // Acad Drives not built yet starts on it; one already built opens it.
    shell?._launchCourse = c;
    shell?._launchPapers = papers;
    AcadDrivesScreen.requestedCourse.value = null;
    AcadDrivesScreen.requestedCourse.value = (code: c, papers: papers);
  }

  /// The tab the mounted shell is showing, or null when none is mounted.
  static DrawerScreen? get currentScreen => _active?._currentScreen;

  static AppTool? get currentTool => _active?._currentTool;
  static String? get guideAnchor => _active?._guideAnchor;
  static bool get isMounted => _active != null;

  /// Only intercept at the shell root. A contextual editor tool must keep its
  /// selection link and its normal route/unsaved-changes behaviour.
  static bool openTool(AppTool tool, {String? guideAnchor}) {
    final active = _active;
    if (active == null ||
        AppWorkspaces.forTool(tool) == null ||
        !AppTools.of(tool).isReachable) {
      return false;
    }
    active._onToolSelected(tool, guideAnchor: guideAnchor);
    return true;
  }

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late DrawerScreen _currentScreen;
  String? _launchCourse;
  bool _launchPapers = false;
  AppTool? _currentTool;
  String? _guideAnchor;
  final Set<AppTool> _visitedTools = {};
  final Map<AppWorkspace, WorkspaceEntry> _lastEntries = {};
  final AdminService _adminService = AdminService();
  /// Opened on /admin before the server said whether this is an admin.
  bool _adminAsked = false;
  bool _sidebarCollapsed = false;
  final Set<DrawerScreen> _visitedScreens = {};

  static const _allScreens = DrawerScreen.values;

  @override
  void initState() {
    super.initState();
    CommandPaletteActions.restoreRecents();
    // [Uri.base] tracks the live URL, so a rebuilt shell reopens where the user
    // is.
    _currentScreen = AppRoutes.screenIn(Uri.base) ?? widget.initialScreen;
    _adminAsked = _currentScreen != DrawerScreen.admin &&
        AppRoutes.screenNamedIn(Uri.base) == DrawerScreen.admin;
    // Read once: the refresh below rewrites the address bar to `/acad-drives`.
    _launchCourse = AppRoutes.acadDrivesCourseIn(Uri.base);
    _visitedScreens.add(_currentScreen);
    final launchTool = AppRoutes.pageIn(Uri.base)?.tool;
    if (launchTool != null &&
        AppWorkspaces.forTool(launchTool) != null &&
        AppRoutes.history.topRouteName != AppRoutes.pagePathIn(Uri.base)) {
      _currentTool = launchTool;
      if (launchTool == AppTool.guide && Uri.base.fragment.isNotEmpty) {
        _guideAnchor = Uri.base.fragment;
      }
      _visitedTools.add(launchTool);
    }
    final initialEntry = _workspace.entries.firstWhere(
      (entry) => _currentTool == null
          ? entry.screen == _currentScreen
          : entry.tool == _currentTool,
    );
    _lastEntries[_workspace.workspace] = initialEntry;
    _adminService.addListener(_onAccessChanged);
    AppShell._active = this;
    // The address bar may name a tab this user cannot open, or nothing at all;
    // either way it should now say what this shell actually opened.
    AppRoutes.refresh();
    _openLaunchUrlPage();
    // Handled at the keyboard level so it works wherever focus is.
    HardwareKeyboard.instance.addHandler(_handleGlobalCommandPaletteKey);
    if (AuthService().isAuthenticated) {
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted && isSignedIn()) CGPAService().prefetch();
      });
      // Load saved defaults so consumers (exam seating, CDC loader, …) can
      // read them synchronously.
      ProfileService().load();
    }
  }

  /// Opens the screen the launch URL names, if it isn't open yet. Gated screens
  /// need this: the first attempt runs before the web session is restored.
  void _openLaunchUrlPage() {
    final path = AppRoutes.launchPageToOpen(
      Uri.base,
      AppRoutes.history.topRouteName,
    );
    if (path == null || _currentTool != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || AppRoutes.history.topRouteName == path) return;
      AppRoutes.navigatorKey.currentState?.pushNamed(path);
    });
  }

  @override
  void dispose() {
    _adminService.removeListener(_onAccessChanged);
    HardwareKeyboard.instance.removeHandler(_handleGlobalCommandPaletteKey);
    // Guarded so a shell being replaced by a newer one doesn't clear the
    // newcomer's registration on its way out.
    if (identical(AppShell._active, this)) AppShell._active = null;
    super.dispose();
  }

  bool _handleGlobalCommandPaletteKey(KeyEvent event) =>
      mounted && CommandPaletteActions.handleKey(context, event, _showCommandPalette);

  void _onAccessChanged() {
    if (!mounted) return;
    if (_adminAsked && _adminService.isAdmin) {
      _adminAsked = false;
      _onScreenSelected(DrawerScreen.admin);
      return;
    }
    if (!AppDestinations.of(_currentScreen).isVisible && _currentTool == null) {
      _onScreenSelected(AppRoutes.defaultScreen);
    } else {
      setState(() {});
    }
  }

  WorkspaceInfo get _workspace => _currentTool == null
      ? AppWorkspaces.forScreen(_currentScreen)
      : AppWorkspaces.forTool(_currentTool!)!;

  void _onScreenSelected(DrawerScreen screen) {
    if (!AppDestinations.of(screen).isVisible) return;
    if (screen == _currentScreen && _currentTool == null) return;
    _adminAsked = false; // they went somewhere else meanwhile
    setState(() {
      _currentScreen = screen;
      _currentTool = null;
      _visitedScreens.add(screen);
      final info = AppWorkspaces.forScreen(screen);
      _lastEntries[info.workspace] = info.entries.firstWhere(
        (e) => e.screen == screen,
      );
    });
    AppRoutes.refresh();
  }

  void _onToolSelected(AppTool tool, {String? guideAnchor}) {
    _adminAsked = false;
    final info = AppTools.of(tool);
    if (info.screen != null) {
      _onScreenSelected(info.screen!);
      return;
    }
    if (!info.isReachable ||
        (tool == _currentTool &&
            (tool != AppTool.guide || guideAnchor == _guideAnchor))) {
      return;
    }
    setState(() {
      _currentTool = tool;
      if (tool == AppTool.guide) _guideAnchor = guideAnchor;
      _visitedTools.add(tool);
      final workspace = AppWorkspaces.forTool(tool)!;
      _lastEntries[workspace.workspace] = workspace.entries.firstWhere(
        (e) => e.tool == tool,
      );
    });
    AppRoutes.refresh();
  }

  void _onEntrySelected(WorkspaceEntry entry) {
    if (entry.screen != null) {
      _onScreenSelected(entry.screen!);
    } else {
      _onToolSelected(entry.tool!);
    }
  }

  void _onWorkspaceSelected(AppWorkspace workspace) {
    if (workspace == _workspace.workspace) return;
    final entries = AppWorkspaces.of(workspace).visibleEntries;
    if (entries.isEmpty) return;
    final last = _lastEntries[workspace];
    _onEntrySelected(last != null && last.isVisible ? last : entries.first);
  }

  void _showCommandPalette() {
    CommandPalette.show(
      context,
      currentScreen: _currentTool == null ? _currentScreen : null,
      onNavigate: (screen) => _onScreenSelected(screen),
      onToggleTheme: () => ThemeSelectorDialog.show(context),
      onReplayTour: () {
        if (_currentTool != null ||
            !TutorialService().replayForScreen(context, _currentScreen)) {
          ToastService.showInfo('No guided tour for this page');
        }
      },
      onSignOut: _signOut,
    );
  }

  /// Also how a guest reaches the sign-in page: leaving guest mode lands there.
  Future<void> _signOut() async {
    if (PageLeaveWarningService().hasUnsavedChanges &&
        !await AppDialog.confirm(
          context: context,
          title: 'Leave without saving?',
          message:
              'Something you changed has not been saved yet. Go back and save '
              'it first, or it will be lost.',
          confirmLabel: 'Leave without saving',
          isDangerous: true,
        )) {
      return;
    }
    try {
      await AuthService().signOut();
    } on AuthFlowException catch (e) {
      ToastService.showError(e.message);
    }
  }

  void _openProfile() =>
      AppTools.of(AppTool.profile).pushOn(Navigator.of(context));

  Widget _accountButton() {
    final user = isSignedIn() ? AuthService().currentUser : null;
    if (user == null) return AccountButton.guest(onSignIn: _signOut);
    final name = user.displayName?.trim();
    return AccountButton.signedIn(
      name: name == null || name.isEmpty ? (user.email ?? 'Account') : name,
      email: user.email,
      onProfile: _openProfile,
      onAvailability: _adminService.isAdmin || _adminService.updaterCampus != null
          ? () => Navigator.push(context, MaterialPageRoute<void>(
              builder: (_) => DeferredScreen(
                load: availability.loadLibrary,
                builder: () => availability.AvailabilityWorkspace(
                    assignedCampus: _adminService.updaterCampus),
              )))
          : null,
      onSignOut: _signOut,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppToast.init(context);
    });
  }

  Widget _screenFor(DrawerScreen screen) {
    return switch (screen) {
      DrawerScreen.timetables => const TimetablesScreen(),
      DrawerScreen.calendar => DeferredScreen(
        load: calendar_screen.loadLibrary,
        builder: () => calendar_screen.CalendarScreen(),
        placeholder: const Scaffold(body: GenericListSkeleton()),
      ),
      DrawerScreen.freeSlotFinder => DeferredScreen(
        load: free_slot_finder_screen.loadLibrary,
        builder: () => free_slot_finder_screen.FreeSlotFinderScreen(),
        placeholder: const Scaffold(body: GenericListSkeleton()),
      ),
      DrawerScreen.cgpaCalculator => DeferredScreen(
        load: cgpa_calculator_screen.loadLibrary,
        builder: () => cgpa_calculator_screen.CGPACalculatorScreen(),
        placeholder: const Scaffold(body: GenericListSkeleton()),
      ),
      DrawerScreen.examSeating => DeferredScreen(
        load: exam_seating_screen.loadLibrary,
        builder: () => exam_seating_screen.ExamSeatingScreen(),
        placeholder: const Scaffold(body: GenericListSkeleton()),
      ),
      DrawerScreen.acadDrives => AcadDrivesScreen(
        initialCourse: _launchCourse,
        initialPapers: _launchPapers,
      ),
      DrawerScreen.profChambers => DeferredScreen(
        load: professors_screen.loadLibrary,
        builder: () => professors_screen.ProfessorsScreen(),
        placeholder: const Scaffold(body: GenericListSkeleton()),
      ),
      DrawerScreen.announcements => DeferredScreen(
        load: course_announcements_screen.loadLibrary,
        builder: () => course_announcements_screen.CourseAnnouncementsScreen(),
        placeholder: const Scaffold(body: GenericListSkeleton()),
      ),
      DrawerScreen.minors => DeferredScreen(
        load: minors_screen.loadLibrary,
        builder: () => minors_screen.MinorsScreen(),
        placeholder: const Scaffold(body: GenericListSkeleton()),
      ),
      DrawerScreen.faq => DeferredScreen(
        load: faq_screen.loadLibrary,
        builder: () => faq_screen.FaqScreen(),
        placeholder: const Scaffold(body: GenericListSkeleton()),
      ),
      DrawerScreen.bugReport => DeferredScreen(
        load: bug_report_screen.loadLibrary,
        builder: () => bug_report_screen.BugReportScreen(),
        placeholder: const Scaffold(body: GenericListSkeleton()),
      ),
      DrawerScreen.admin => DeferredScreen(
        load: admin_screen.loadLibrary,
        builder: () => admin_screen.AdminScreen(),
      ),
    };
  }

  Widget _buildIndexedStack() {
    final tools = AppTool.values
        .where(
          (tool) =>
              AppTools.of(tool).screen == null &&
              AppWorkspaces.forTool(tool) != null,
        )
        .toList();
    final currentIndex = _currentTool == null
        ? _allScreens.indexOf(_currentScreen)
        : _allScreens.length + tools.indexOf(_currentTool!);
    return IndexedStack(
      index: currentIndex,
      children: [
        for (final screen in _allScreens)
          if (_visitedScreens.contains(screen) &&
              AppDestinations.of(screen).isVisible)
            TickerMode(
              enabled: _currentTool == null && screen == _currentScreen,
              child: AreaAccent(
                workspace: AppWorkspaces.forScreen(screen).workspace,
                child: _screenFor(screen),
              ),
            )
          else
            const SizedBox.shrink(),
        for (final tool in tools)
          if (_visitedTools.contains(tool) &&
              AppTools.of(tool).isReachable &&
              (tool != AppTool.degreeAudit || tool == _currentTool))
            TickerMode(
              enabled: tool == _currentTool,
              child: AreaAccent(
                workspace: AppWorkspaces.forTool(tool)?.workspace,
                child: tool == AppTool.guide
                    ? GuideScreen(
                        key: ValueKey(_guideAnchor),
                        embedded: true,
                        initialAnchor: _guideAnchor,
                      )
                    : AppTools.of(tool).build(null),
              ),
            )
          else
            const SizedBox.shrink(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Focus(
        autofocus: true,
        child: WorkspaceFrame(
          workspace: _workspace,
          workspaces: AppWorkspaces.visible,
          entries: _workspace.visibleEntries,
          selectedId: _currentTool?.name ?? _currentScreen.name,
          onWorkspaceSelected: _onWorkspaceSelected,
          onEntrySelected: _onEntrySelected,
          onSearch: _showCommandPalette,
          onTheme: () => ThemeSelectorDialog.show(context),
          account: _accountButton(),
          collapsed: _sidebarCollapsed,
          onToggleCollapse: () =>
              setState(() => _sidebarCollapsed = !_sidebarCollapsed),
          child: _buildIndexedStack(),
        ),
      );
}
