import '../utils/app_routes.dart';
import 'package:flutter/material.dart';
import '../constants/app_constants.dart';
import 'app_destinations.dart';
import 'common/tutorial_overlay.dart';
import '../services/data/user_settings_service.dart';
import '../services/data/auth_service.dart';

class TutorialKeys {
  TutorialKeys._();

  // TimetablesScreen
  static final sidebarNav = GlobalKey(debugLabel: 'tutorial_sidebar');
  static final newTimetableBtn = GlobalKey(debugLabel: 'tutorial_new_tt');
  static final importCodeBtn = GlobalKey(debugLabel: 'tutorial_import_code');
  static final compareBtn = GlobalKey(debugLabel: 'tutorial_compare');

  // Timetable Editor (HomeScreen)
  static final commandPalette = GlobalKey(
    debugLabel: 'tutorial_command_palette',
  );
  static final courseBrowser = GlobalKey(debugLabel: 'tutorial_course_browser');
  static final courseSearch = GlobalKey(debugLabel: 'tutorial_search');
  static final generatorFab = GlobalKey(debugLabel: 'tutorial_generator');
  static final addSwapFab = GlobalKey(debugLabel: 'tutorial_add_swap');
  static final campusSelector = GlobalKey(debugLabel: 'tutorial_campus');
  static final shareButton = GlobalKey(debugLabel: 'tutorial_share');
  static final toolsMenu = GlobalKey(debugLabel: 'tutorial_tools');

  // CGPA Calculator
  static final cgpaSummary = GlobalKey(debugLabel: 'tutorial_cgpa_summary');
  static final semesterTabs = GlobalKey(debugLabel: 'tutorial_semester_tabs');
  static final cgpaActions = GlobalKey(debugLabel: 'tutorial_cgpa_actions');

  static final acadDrivesYourCourses = GlobalKey(
    debugLabel: 'tutorial_your_courses',
  );
  static final acadDrivesSubmit = GlobalKey(
    debugLabel: 'tutorial_submit_drive',
  );
  static final acadDrivesSearch = GlobalKey(debugLabel: 'tutorial_acad_search');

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

  /// Sections skipped in this app session.
  final Set<String> _dismissedThisSession = {};

  static String _skippedFlag(String section) => '${section}_skipped';

  /// Set once the user skips any tour, which stops the others from starting by
  /// themselves.
  static const String _globalSkipFlag = 'onboarding_skipped';

  bool get _onboardingSkipped =>
      UserSettingsService().isTutorialCompleted(_globalSkipFlag);

  bool _shouldShow(String section) {
    final settings = UserSettingsService();
    // Until settings load, every flag reads "never seen". [_autoStart] retries.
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
      title: 'Find your way around',
      description:
          'Your timetables, degree, exams, past papers and courses are all here. Help & support is at the bottom.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.right,
    );

    _addTarget(
      targets,
      key: TutorialKeys.newTimetableBtn,
      title: 'Create a timetable',
      description:
          'Tap here to start. You can make as many timetables as you like and compare them.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.importCodeBtn,
      title: 'Import from friends',
      description:
          'Did a friend send you a link or code? Add their timetable here.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.compareBtn,
      title: 'Compare Timetables',
      description:
          'See what is different between two of your timetables.',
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
      title: 'Search anything',
      description:
          'Looking for something? Search for any page, course or timetable from here.',
      shape: TutorialHighlightShape.circle,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.campusSelector,
      title: 'Select campus',
      description:
          'Choose Pilani, Goa or Hyderabad to see the right courses.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.courseBrowser,
      title: 'Pick your courses',
      description:
          'Search for courses, see the ones you picked and check their exam dates. On a phone, this opens from the bottom.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.auto,
    );

    _addTarget(
      targets,
      key: TutorialKeys.generatorFab,
      title: 'Build your timetable',
      description:
          'Let Tabulr make one with no clashes, or tap Add / Replace to pick sections yourself.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.auto,
    );

    _addTarget(
      targets,
      key: TutorialKeys.toolsMenu,
      title: 'Tools & more',
      description:
          'Samples, Trim to Fit, electives, minors and faculty are in here.',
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
      title: 'Need help?',
      description:
          'Tap this to see what you can do on this page.',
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
          'Your CGPA and total units or credit hours. Tap it to see each semester.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.semesterTabs,
      title: 'Your semesters',
      description:
          'Pick a semester to add its courses and grades. You can also add or remove semesters here.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.cgpaActions,
      title: 'Import your grades',
      description:
          'Add every semester at once from your performance sheet PDF, or bring in a timetable or your compulsory courses.',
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
          'Courses from your timetables come first, so you can get to their files quickly.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.acadDrivesSearch,
      title: 'Search resources',
      description:
          'Search for a course to find its notes, slides and past papers.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.acadDrivesSubmit,
      title: 'Contribute',
      description:
          'Have notes or past papers? Share a Google Drive link.',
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
      title: 'Manage data',
      description:
          'Edit courses, exam seating, faculty and compulsory courses. Changes go live straight away.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.bottom,
    );

    _addTarget(
      targets,
      key: TutorialKeys.adminTimetableUpload,
      title: 'Timetable Upload',
      description:
          'Add the timetable PDF for a campus. Tabulr fills in the pages for you and shows what will change before you upload.',
      shape: TutorialHighlightShape.rRect,
      align: TutorialCardAlign.top,
      maxContentWidth: 320,
    );

    _addTarget(
      targets,
      key: TutorialKeys.adminExamUpload,
      title: 'Exam Seating Upload',
      description:
          'Add the seating PDF so students can find their rooms.',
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

  /// Starts the editor tour, or the Tools spotlight for users who skipped it.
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

  /// Auth and layout finish in no fixed order, so this retries until the tour
  /// shows, is already done, the widget goes away, or time runs out. When it is
  /// already done, [spotlight] gets a chance.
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
      // Not over a question or page opened meanwhile: it would cover its buttons.
      if (ModalRoute.of(context)?.isCurrent ?? true) start(context);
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

  /// True once there is nothing left to show, as opposed to auth not being
  /// ready yet.
  bool _permanentlyDone(String section) {
    final settings = UserSettingsService();
    // Unloaded settings would show the spotlight to someone who never skipped.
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

  /// One-time spotlight on the Tools menu, for users who skipped the editor
  /// tour.
  void showToolsSpotlight(BuildContext context) {
    _maybeShowSpotlight(
      context,
      flag: 'spotlight_tools',
      afterSection: _sectionEditor,
      key: TutorialKeys.toolsMenu,
      title: 'More tools in here',
      description:
          'Samples, electives, minors, faculty, import and export are all in this menu.',
      shape: TutorialHighlightShape.circle,
    );
  }

  /// One-time spotlight on the CGPA quick actions (targets,
  /// imports) for users who skipped the CGPA tour.
  void showCgpaToolsSpotlight(BuildContext context) {
    _maybeShowSpotlight(
      context,
      flag: 'spotlight_cgpa_tools',
      afterSection: _sectionCGPA,
      key: TutorialKeys.cgpaActions,
      title: 'Import your grades',
      description:
          'Add every semester at once from your performance sheet PDF.',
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
    final page = ModalRoute.of(context);
    final key = GlobalKey<TutorialOverlayState>();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      // Anything opened over the page goes under this, so it steps aside.
      builder:
          (_) => ValueListenableBuilder(
            valueListenable: AppRoutes.history.moves,
            builder: (_, _, tour) =>
                Offstage(offstage: !(page?.isCurrent ?? true), child: tour),
            child: TutorialOverlay(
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

  /// Skipping a full tour stops every other one from starting by itself.
  /// Skipping a spotlight only marks it seen.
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

  /// Clears everything on sign-out. Removes the overlay directly, because
  /// [dismiss] would mark the tour complete for the next account.
  void reset() {
    _removeOverlay();
    _isShowing = false;
    _currentSection = null;
    _currentIsSpotlight = false;
    _dismissedThisSession.clear();
  }

  /// Where [key]'s widget sits and the size of the screen under it, or null
  /// when it isn't visible.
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
    // Skip targets that aren't on screen, such as a closed drawer or another
    // tab.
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
