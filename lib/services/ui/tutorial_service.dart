import 'package:flutter/material.dart';
import '../../constants/app_constants.dart';
import '../../widgets/app_destinations.dart';
import '../../widgets/common/tutorial_overlay.dart';
import '../data/user_settings_service.dart';
import '../data/auth_service.dart';

class TutorialKeys {
  TutorialKeys._();

  // TimetablesScreen
  static final sidebarNav = GlobalKey(debugLabel: 'tutorial_sidebar');
  static final newTimetableBtn = GlobalKey(debugLabel: 'tutorial_new_tt');
  static final importCodeBtn = GlobalKey(debugLabel: 'tutorial_import_code');
  static final compareBtn = GlobalKey(debugLabel: 'tutorial_compare');
  static final timetableCard = GlobalKey(debugLabel: 'tutorial_tt_card');

  // Timetable Editor (HomeScreen)
  static final commandPalette = GlobalKey(
    debugLabel: 'tutorial_command_palette',
  );
  static final courseBrowser = GlobalKey(debugLabel: 'tutorial_course_browser');
  static final courseSearch = GlobalKey(debugLabel: 'tutorial_search');
  static final timetableGrid = GlobalKey(debugLabel: 'tutorial_grid');
  static final generatorFab = GlobalKey(debugLabel: 'tutorial_generator');
  static final addSwapFab = GlobalKey(debugLabel: 'tutorial_add_swap');
  static final campusSelector = GlobalKey(debugLabel: 'tutorial_campus');
  static final shareButton = GlobalKey(debugLabel: 'tutorial_share');
  static final toolsMenu = GlobalKey(debugLabel: 'tutorial_tools');

  // CGPA Calculator
  static final cgpaSummary = GlobalKey(debugLabel: 'tutorial_cgpa_summary');
  static final semesterTabs = GlobalKey(debugLabel: 'tutorial_semester_tabs');
  static final cgpaActions = GlobalKey(debugLabel: 'tutorial_cgpa_actions');

  // Acad Drives
  static final acadDrivesYourCourses = GlobalKey(
    debugLabel: 'tutorial_your_courses',
  );
  static final acadDrivesSubmit = GlobalKey(
    debugLabel: 'tutorial_submit_drive',
  );
  static final acadDrivesSearch = GlobalKey(debugLabel: 'tutorial_acad_search');

  // Admin
  static final adminManagement = GlobalKey(debugLabel: 'tutorial_admin_mgmt');
  static final adminTimetableUpload = GlobalKey(
    debugLabel: 'tutorial_admin_tt_upload',
  );
  static final adminExamUpload = GlobalKey(
    debugLabel: 'tutorial_admin_exam_upload',
  );

  // Page info buttons (per screen)
  static final infoTimetableList = GlobalKey(
    debugLabel: 'tutorial_info_tt_list',
  );
  static final infoCalendar = GlobalKey(debugLabel: 'tutorial_info_calendar');
  static final infoFreeSlot = GlobalKey(debugLabel: 'tutorial_info_free_slot');
  static final infoCGPA = GlobalKey(debugLabel: 'tutorial_info_cgpa');
  static final infoExamSeating = GlobalKey(debugLabel: 'tutorial_info_exam');
  static final infoAcadDrives = GlobalKey(debugLabel: 'tutorial_info_acad');
  static final infoProfChambers = GlobalKey(debugLabel: 'tutorial_info_prof');
  static final infoAnnouncements = GlobalKey(
    debugLabel: 'tutorial_info_announce',
  );
}

enum TutorialSection {
  timetableList('Timetable List'),
  timetableEditor('Timetable Editor');

  final String label;
  const TutorialSection(this.label);
}

class TutorialService {
  TutorialService._();
  static final TutorialService _instance = TutorialService._();
  factory TutorialService() => _instance;

  bool _isShowing = false;
  OverlayEntry? _overlayEntry;
  GlobalKey<TutorialOverlayState>? _overlayKey;
  String? _currentSection;

  /// Spotlights are one-shot: dismissing (skip) marks them seen just like
  /// finishing, whereas skipping a full tour only defers it (see [_skipTutorial]).
  bool _currentIsSpotlight = false;

  /// Sections dismissed via Skip in this app session. Combined with the
  /// persisted `{section}_skipped` marker, this stops a skipped tour from
  /// re-popping immediately while still allowing an explicit replay.
  final Set<String> _dismissedThisSession = {};

  static String _skippedFlag(String section) => '${section}_skipped';

  /// Set once the user skips *any* tour — suppresses all further auto-tours and
  /// spotlights so a new user isn't nagged screen after screen. Explicit replay
  /// (force: true, e.g. "Show me around") bypasses it.
  static const String _globalSkipFlag = 'onboarding_skipped';

  bool get _onboardingSkipped =>
      UserSettingsService().isTutorialCompleted(_globalSkipFlag);

  bool _shouldShow(String section) {
    final settings = UserSettingsService();
    // Settings not loaded for this account yet. Every flag below would read
    // false — "never seen it" — which is how a finished tour came back on the
    // next launch. [_autoStart] retries, so the tour still runs if it should.
    if (!settings.isReady) return false;
    // Guests too, once they've chosen guest mode: they are mostly first-years,
    // who need the tour most. Their flags live in this browser's settings.
    if (!AuthService().hasChosenAuthMethod) return false;
    if (_onboardingSkipped) return false;
    if (_dismissedThisSession.contains(section)) return false;
    return !settings.isTutorialCompleted(section) &&
        !settings.isTutorialCompleted(_skippedFlag(section));
  }

  static const _sectionTimetableList = TutorialSections.timetableList;
  static const _sectionEditor = TutorialSections.editor;
  static const _sectionCGPA = TutorialSections.cgpa;
  static const _sectionAcadDrives = TutorialSections.acadDrives;
  static const _sectionAdmin = TutorialSections.admin;

  void showTimetableListTutorial(BuildContext context, {bool force = false}) {
    if (_isShowing) return;
    if (!force && !_shouldShow(_sectionTimetableList)) return;
    _isShowing = true;
    _currentSection = _sectionTimetableList;
    _currentIsSpotlight = false;

    final targets = <TutorialStep>[];

    _addTarget(
      targets,
      key: TutorialKeys.sidebarNav,
      title: 'Everything lives here',
      description:
          'Choose a workspace: Timetables, Degree, Calendar, Explore or Exams. Related pages live in its tabs; Help & support stays in the footer.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.right,
    );

    _addTarget(
      targets,
      key: TutorialKeys.newTimetableBtn,
      title: 'Create a Timetable',
      description:
          'Tap here to create a new timetable. You can have multiple timetables to compare different course combinations.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.importCodeBtn,
      title: 'Import from Friends',
      description:
          'Got a share code from a friend? Import their timetable instantly.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.compareBtn,
      title: 'Compare Timetables',
      description:
          'View two timetables side by side to decide which one works best.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addInfoButtonTarget(targets, TutorialKeys.infoTimetableList);

    if (targets.isEmpty) {
      _isShowing = false;
      return;
    }

    _showTutorial(context, targets);
  }

  void showEditorTutorial(BuildContext context, {bool force = false}) {
    if (_isShowing) return;
    if (!force && !_shouldShow(_sectionEditor)) return;
    _isShowing = true;
    _currentSection = _sectionEditor;
    _currentIsSpotlight = false;

    final targets = <TutorialStep>[];

    _addTarget(
      targets,
      key: TutorialKeys.commandPalette,
      title: 'Search anything (⌘K / Ctrl+K)',
      description:
          'Press this — or ⌘K / Ctrl+K — to jump to any feature, action, theme or saved timetable from one search box. The fastest way around Tabulr.',
      shape: TutorialHighlightShape.circle,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.campusSelector,
      title: 'Select Campus',
      description:
          'Choose your campus — Pilani, Goa, or Hyderabad. This loads the correct course catalog and time slots.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.courseBrowser,
      title: 'Build your plan',
      description:
          'Open the course browser to search the catalog, review My Plan and check exam dates. On desktop it stays beside the timetable; on mobile it opens as a sheet.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.auto,
    );

    _addTarget(
      targets,
      key: TutorialKeys.generatorFab,
      title: 'Build your timetable',
      description:
          'Generate a clash-free timetable automatically, or use Add / Swap when you want to choose sections yourself.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.auto,
    );

    _addTarget(
      targets,
      key: TutorialKeys.toolsMenu,
      title: 'Tools & more',
      description:
          'Use samples, Trim to Fit, electives, minors and faculty sections with this timetable. Global planning lives in Degree and Explore; sharing and export stay with the editor.',
      shape: TutorialHighlightShape.circle,
      align: TutorialCardAlign.bottom,
    );

    if (targets.isEmpty) {
      _isShowing = false;
      return;
    }

    _showTutorial(context, targets);
  }

  void _addInfoButtonTarget(List<TutorialStep> targets, GlobalKey key) {
    _addTarget(
      targets,
      key: key,
      title: 'Page Guide',
      description:
          'Tap this anytime to see what you can do on this page — features, shortcuts, and tips.',
      shape: TutorialHighlightShape.circle,
      align: TutorialCardAlign.bottom,
    );
  }

  void showCGPATutorial(BuildContext context, {bool force = false}) {
    if (_isShowing) return;
    if (!force && !_shouldShow(_sectionCGPA)) return;
    _isShowing = true;
    _currentSection = _sectionCGPA;
    _currentIsSpotlight = false;

    final targets = <TutorialStep>[];

    _addTarget(
      targets,
      key: TutorialKeys.cgpaSummary,
      title: 'Your CGPA',
      description:
          'Your overall CGPA and total units or credit hours at a glance. Tap to see a semester-by-semester breakdown.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.semesterTabs,
      title: 'Semester Tabs',
      description:
          'Switch between semesters to add courses and grades. Long-press a tab to remove it, or tap + to add a new one.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.cgpaActions,
      title: 'Quick Actions',
      description:
          'Import grades from your performance sheet PDF, load CDCs automatically, or plan future grades with Grade Planner and CG Booster.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addInfoButtonTarget(targets, TutorialKeys.infoCGPA);

    if (targets.isEmpty) {
      _isShowing = false;
      return;
    }

    _showTutorial(context, targets);
  }

  void showAcadDrivesTutorial(BuildContext context, {bool force = false}) {
    if (_isShowing) return;
    if (!force && !_shouldShow(_sectionAcadDrives)) return;
    _isShowing = true;
    _currentSection = _sectionAcadDrives;
    _currentIsSpotlight = false;

    final targets = <TutorialStep>[];

    _addTarget(
      targets,
      key: TutorialKeys.acadDrivesYourCourses,
      title: 'Your Courses',
      description:
          'Courses from your timetable appear here first for quick access to their study materials.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.acadDrivesSearch,
      title: 'Search Resources',
      description:
          'Search across all courses to find notes, slides, past papers, and assignments.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.acadDrivesSubmit,
      title: 'Contribute',
      description:
          'Have study materials? Submit a Google Drive link to share resources with everyone.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addInfoButtonTarget(targets, TutorialKeys.infoAcadDrives);

    if (targets.isEmpty) {
      _isShowing = false;
      return;
    }

    _showTutorial(context, targets);
  }

  void showAdminTutorial(BuildContext context, {bool force = false}) {
    if (_isShowing) return;
    if (!force && !_shouldShow(_sectionAdmin)) return;
    _isShowing = true;
    _currentSection = _sectionAdmin;
    _currentIsSpotlight = false;

    final targets = <TutorialStep>[];

    _addTarget(
      targets,
      key: TutorialKeys.adminManagement,
      title: 'Data Management',
      description:
          'Edit courses, exam seating, professor chambers, and CDC structure. Changes go live immediately.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.adminTimetableUpload,
      title: 'Timetable Upload',
      description:
          'Upload timetable PDFs per campus. Set page ranges and header exclusions, then parse and push to Firestore.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.top,
      maxContentWidth: 320,
    );

    _addTarget(
      targets,
      key: TutorialKeys.adminExamUpload,
      title: 'Exam Seating Upload',
      description:
          'Upload exam seating PDFs to parse room and seat assignments for students.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.top,
      maxContentWidth: 320,
    );

    if (targets.isEmpty) {
      _isShowing = false;
      return;
    }

    _showTutorial(context, targets);
  }

  /// Auto-starts a shell screen's tour as soon as it's eligible and its target
  /// widgets are laid out. See [_autoStart] for why a fixed delay isn't enough.
  void autoStart(
    BuildContext context,
    DrawerScreen screen, {
    required bool Function() isMounted,
  }) {
    final section = _sectionForScreen(screen);
    if (section == null) return;
    _autoStart(
      context,
      section: section,
      isMounted: isMounted,
      start: (ctx) => _showForScreen(ctx, screen),
      spotlight: _spotlightForScreen(screen),
    );
  }

  /// Auto-starts the timetable editor tour (the editor isn't a shell screen, so
  /// it has its own entry point). Falls back to the Tools spotlight for users
  /// who previously skipped the full editor tour.
  void autoStartEditor(
    BuildContext context, {
    required bool Function() isMounted,
  }) {
    _autoStart(
      context,
      section: _sectionEditor,
      isMounted: isMounted,
      start: showEditorTutorial,
      spotlight: showToolsSpotlight,
    );
  }

  /// Cold start races two things we can't predict — auth restoring and the
  /// first layout pass — so a fixed delay either fires too early (auth not ready
  /// → tour silently skipped) or misses entirely. This retries on a short
  /// cadence until the tour shows, the section is permanently done, the widget
  /// unmounts, or the window elapses. When the tour is already done (e.g. the
  /// user skipped it in a past session), [spotlight] gets a chance instead.
  void _autoStart(
    BuildContext context, {
    required String section,
    required bool Function() isMounted,
    required void Function(BuildContext) start,
    void Function(BuildContext)? spotlight,
  }) {
    void attempt(int remaining) {
      if (!isMounted()) return;
      if (_isShowing) return; // something (maybe this) is already up
      if (_permanentlyDone(section)) {
        // Tour won't run — offer the skipper spotlight instead (it self-guards
        // so finishers and same-session skippers still see nothing).
        spotlight?.call(context);
        return;
      }
      start(context);
      if (_isShowing || remaining <= 1) return; // started, or gave up
      // Not shown yet — auth still restoring or targets not laid out. Retry.
      Future.delayed(
        const Duration(milliseconds: 200),
        () => attempt(remaining - 1),
      );
    }

    // ~5s window: enough to outlast a slow auth restore without nagging forever.
    WidgetsBinding.instance.addPostFrameCallback((_) => attempt(25));
  }

  /// True once the tour has been finished, skipped, or dismissed this session —
  /// i.e. there's permanently nothing to auto-show. Distinct from a transient
  /// "auth not ready yet", which [_autoStart] must keep retrying through.
  bool _permanentlyDone(String section) {
    final settings = UserSettingsService();
    // Same reason as [_shouldShow]: unloaded settings answer "no" to
    // everything, and here that would hand the screen to the skipper spotlight
    // — for a user who never skipped anything.
    if (!settings.isReady) return false;
    if (_onboardingSkipped) return true;
    if (_dismissedThisSession.contains(section)) return true;
    return settings.isTutorialCompleted(section) ||
        settings.isTutorialCompleted(_skippedFlag(section));
  }

  String? _sectionForScreen(DrawerScreen screen) => switch (screen) {
    DrawerScreen.timetables => _sectionTimetableList,
    DrawerScreen.cgpaCalculator => _sectionCGPA,
    DrawerScreen.acadDrives => _sectionAcadDrives,
    DrawerScreen.admin => _sectionAdmin,
    _ => null,
  };

  void Function(BuildContext)? _spotlightForScreen(DrawerScreen screen) =>
      switch (screen) {
        DrawerScreen.cgpaCalculator => showCgpaToolsSpotlight,
        _ => null,
      };

  void _showForScreen(BuildContext context, DrawerScreen screen) {
    switch (screen) {
      case DrawerScreen.timetables:
        showTimetableListTutorial(context);
        break;
      case DrawerScreen.cgpaCalculator:
        showCGPATutorial(context);
        break;
      case DrawerScreen.acadDrives:
        showAcadDrivesTutorial(context);
        break;
      case DrawerScreen.admin:
        showAdminTutorial(context);
        break;
      default:
        break;
    }
  }

  /// Replays the tour for the given [screen] regardless of prior state.
  /// Returns false if the screen has no guided tour.
  bool replayForScreen(BuildContext context, DrawerScreen screen) {
    switch (screen) {
      case DrawerScreen.timetables:
        showTimetableListTutorial(context, force: true);
        return true;
      case DrawerScreen.cgpaCalculator:
        showCGPATutorial(context, force: true);
        return true;
      case DrawerScreen.acadDrives:
        showAcadDrivesTutorial(context, force: true);
        return true;
      case DrawerScreen.admin:
        showAdminTutorial(context, force: true);
        return true;
      default:
        return false;
    }
  }

  /// One-time spotlight on the editor Tools menu, shown to users who skipped
  /// the full editor tour so its nested tools (Course Guide, Prerequisites,
  /// electives, import/export) aren't lost.
  void showToolsSpotlight(BuildContext context) {
    _maybeShowSpotlight(
      context,
      flag: 'spotlight_tools',
      afterSection: _sectionEditor,
      key: TutorialKeys.toolsMenu,
      title: 'More tools in here',
      description:
          'Course Guide, Prerequisites, Discipline & Humanities electives, and import/export all live in this menu.',
      shape: TutorialHighlightShape.circle,
    );
  }

  /// One-time spotlight on the CGPA quick actions (Grade Planner, CG Booster,
  /// imports) for users who skipped the CGPA tour.
  void showCgpaToolsSpotlight(BuildContext context) {
    _maybeShowSpotlight(
      context,
      flag: 'spotlight_cgpa_tools',
      afterSection: _sectionCGPA,
      key: TutorialKeys.cgpaActions,
      title: 'Plan ahead from here',
      description:
          'Grade Planner, CG Booster, performance-sheet import and auto-load CDCs are all tucked into these quick actions.',
      shape: TutorialHighlightShape.rRect,
    );
  }

  void _maybeShowSpotlight(
    BuildContext context, {
    required String flag,
    required String afterSection,
    required GlobalKey key,
    required String title,
    required String description,
    required TutorialHighlightShape shape,
  }) {
    if (_isShowing) return;
    if (!AuthService().hasChosenAuthMethod) return;
    final settings = UserSettingsService();
    if (!settings.isReady) return; // flags not loaded — see [_shouldShow]
    if (_onboardingSkipped) return; // user opted out of onboarding entirely
    if (settings.isTutorialCompleted(flag)) return; // already seen
    // Only surface to users who skipped the full tour (finishers already saw
    // it); and never in the same session as the skip.
    if (settings.isTutorialCompleted(afterSection)) return;
    if (!settings.isTutorialCompleted(_skippedFlag(afterSection))) return;
    if (_dismissedThisSession.contains(afterSection)) return;

    final targets = <TutorialStep>[];
    _addTarget(
      targets,
      key: key,
      title: title,
      description: description,
      shape: shape,
      align: TutorialCardAlign.bottom,
    );
    if (targets.isEmpty) return;

    _isShowing = true;
    _currentSection = flag;
    _currentIsSpotlight = true;
    _showTutorial(context, targets);
  }

  void _showTutorial(BuildContext context, List<TutorialStep> targets) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      _isShowing = false;
      _currentSection = null;
      _currentIsSpotlight = false;
      return;
    }

    _removeOverlay();
    final key = GlobalKey<TutorialOverlayState>();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder:
          (_) => TutorialOverlay(
            key: key,
            steps: targets,
            onFinish: () {
              if (identical(_overlayEntry, entry)) {
                _removeOverlay();
              } else if (entry.mounted) {
                entry.remove();
              }
              _completeTutorial();
            },
            onSkip: () {
              if (identical(_overlayEntry, entry)) {
                _removeOverlay();
              } else if (entry.mounted) {
                entry.remove();
              }
              _skipTutorial();
            },
          ),
    );
    _overlayKey = key;
    _overlayEntry = entry;
    overlay.insert(entry);
  }

  void _removeOverlay() {
    final entry = _overlayEntry;
    _overlayEntry = null;
    _overlayKey = null;
    if (entry != null && entry.mounted) {
      entry.remove();
    }
  }

  void _completeTutorial() {
    _isShowing = false;
    _currentIsSpotlight = false;
    if (_currentSection != null) {
      UserSettingsService().markTutorialCompleted(_currentSection!);
      _currentSection = null;
    }
  }

  /// Skipping a full tour opts the user out of onboarding globally — the
  /// `_globalSkipFlag` stops every other tour/spotlight from auto-firing so they
  /// aren't nagged screen after screen. Individual tours stay replayable via
  /// force (e.g. "Show me around"). Skipping a spotlight just marks it seen.
  void _skipTutorial() {
    _isShowing = false;
    final section = _currentSection;
    final wasSpotlight = _currentIsSpotlight;
    _currentSection = null;
    _currentIsSpotlight = false;
    if (section == null) return;
    if (wasSpotlight) {
      UserSettingsService().markTutorialCompleted(section);
    } else {
      _dismissedThisSession.add(section);
      UserSettingsService().markTutorialCompleted(_skippedFlag(section));
      // One skip = done with onboarding everywhere.
      UserSettingsService().markTutorialCompleted(_globalSkipFlag);
    }
  }

  void dismiss() {
    final state = _overlayKey?.currentState;
    if (state != null) {
      state.skip();
      return;
    }
    _removeOverlay();
    _isShowing = false;
  }

  /// Tears everything down on sign-out.
  ///
  /// The coach mark lives in the root overlay, so it survives the swap to the
  /// login screen and keeps running over it. And every "seen it" answer this
  /// service holds belongs to the account that just left — carrying
  /// [_dismissedThisSession] into the next sign-in is what makes a tour skip
  /// (or repeat) for the wrong person.
  ///
  /// Removes the overlay directly rather than via [dismiss]: `skip()` would
  /// fire `onSkip` and write a completion flag for whoever is signed in by the
  /// time it lands.
  void reset() {
    _removeOverlay();
    _isShowing = false;
    _currentSection = null;
    _currentIsSpotlight = false;
    _dismissedThisSession.clear();
  }

  /// Where [key]'s widget sits and how big the screen under it is, or null when
  /// it isn't laid out and visible. Guards the tour against targets that exist
  /// in the tree but aren't visible — offstage tab pages (translated off to the
  /// side), closed drawers/menus, or anything scrolled fully out of view.
  ({Rect rect, Size screen})? _targetGeometry(GlobalKey key) {
    final context = key.currentContext;
    if (context == null) return null;
    final render = context.findRenderObject();
    // `attached` must hold before localToGlobal (it walks the ancestor chain).
    if (render is! RenderBox || !render.attached || !render.hasSize) {
      return null;
    }
    final size = render.size;
    if (size.shortestSide <= 0) return null;
    final screen = MediaQuery.maybeOf(context)?.size;
    if (screen == null) return null;
    final rect = render.localToGlobal(Offset.zero) & size;
    // Require a real overlap with the screen — an offstage page sits at a large
    // negative/positive x and won't intersect.
    if (!rect.overlaps(Offset.zero & screen)) return null;
    return (rect: rect, screen: screen);
  }

  void _addTarget(
    List<TutorialStep> targets, {
    required GlobalKey key,
    required String title,
    required String description,
    TutorialHighlightShape shape = TutorialHighlightShape.rRect,
    TutorialCardAlign align = TutorialCardAlign.auto,
    double maxContentWidth = 380,
  }) {
    // Skip anything that isn't actually visible on the current screen — a null
    // context, or a widget that's built but off-screen (a closed drawer, an
    // inactive tab, a collapsed menu). Spotlighting those produces a dark
    // screen with the highlight in empty space and no way forward on mobile.
    final geometry = _targetGeometry(key);
    if (geometry == null) return;

    targets.add(
      TutorialStep(
        targetKey: key,
        title: title,
        description: description,
        shape: shape,
        align: align,
        maxWidth: maxContentWidth,
        initialRect: geometry.rect,
      ),
    );
  }
}
