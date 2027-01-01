import '../screens/semester_plan_screen.dart' deferred as planning;
import '../screens/service_status_screen.dart' deferred as status;
import 'package:flutter/material.dart';
import '../models/timetable_selection_link.dart';
import '../utils/page_transitions.dart';
import '../screens/profile_screen.dart' deferred as profile_screen;
import '../screens/electives_screen.dart' deferred as electives_screen;
import '../screens/course_catalog_screen.dart'
    deferred as course_catalog_screen;
import '../screens/course_guide_screen.dart' deferred as course_guide_screen;
import '../screens/credits_screen.dart' deferred as credits_screen;
import '../screens/degree_audit_screen.dart' deferred as degree_audit_screen;
import '../screens/sample_timetables_screen.dart'
    deferred as sample_timetables_screen;
import '../screens/trim_timetable_screen.dart'
    deferred as trim_timetable_screen;
import '../screens/guide_screen.dart';
import '../screens/minors_screen.dart' deferred as minors_screen;
import '../screens/professors_screen.dart' deferred as professors_screen;
import '../screens/timetable_comparison_screen.dart';
import 'app_destinations.dart';
import 'app_shell.dart';
import 'common/deferred_screen.dart';

/// Screens reached by pushing a route rather than switching the shell.
enum AppTool {
  semesterPlan,
  serviceStatus,
  sampleTimetables,
  trimTimetable,
  courseGuide,
  courseCatalog,
  degreeAudit,
  electives,
  minors,
  profChambers,
  compareTimetables,
  credits,
  guide,
  profile,
}

@immutable
class AppToolInfo {
  const AppToolInfo({
    required this.tool,
    required this.icon,
    required this.label,
    required this.description,
    required this.build,
    this.inEditorMenu = false,
    this.screen,
    this.segment,
    this.signedInOnly = true,
  });

  final AppTool tool;
  final IconData icon;
  final String label;
  final String description;

  /// [link] is non-null only from the editor; tools that can add sections use
  /// it, the rest ignore it.
  final Widget Function(TimetableSelectionLink? link) build;

  /// Listed in the editor's Tools menu.
  final bool inEditorMenu;

  /// Set when this screen is also a shell destination, so the palette doesn't
  /// list it twice.
  final DrawerScreen? screen;

  /// URL path segment, e.g. `/electives`. Null when the screen is also a shell
  /// destination, or can't be rebuilt from a path. Permanent once shipped.
  final String? segment;

  /// Whether the screen is meaningless, or empty, to a signed-out visitor.
  /// Gates both the deep link and the palette entry.
  final bool signedInOnly;

  String? get path => segment == null ? null : '/$segment';

  bool get isReachable => !signedInOnly || isSignedIn();

  /// Opens this screen: by name, so it gets a URL, unless there is a [link],
  /// which a path can't carry.
  Future<void> pushOn(
    NavigatorState navigator, [
    TimetableSelectionLink? link,
  ]) {
    if (link == null && !navigator.canPop() && AppShell.openTool(tool)) {
      return Future<void>.value();
    }
    final named = path;
    if (link == null && named != null) return navigator.pushNamed(named);
    return navigator.push(FadeSlidePageRoute<void>(page: build(link)));
  }
}

/// Single source for the editor's Tools menu and the command palette's tool
/// entries.
abstract final class AppTools {
  /// Exhaustive: a new [AppTool] stops the build until it is described here.
  static AppToolInfo of(AppTool tool) => switch (tool) {
    AppTool.semesterPlan => AppToolInfo(
      tool: tool, icon: Icons.view_column_outlined, label: 'Semester planner',
      description: 'Plan future semesters, credit loads and prerequisites',
      segment: 'semester-plan',
      build: (_) => DeferredScreen(load: planning.loadLibrary,
          builder: () => planning.SemesterPlanScreen()),
    ),
    AppTool.serviceStatus => AppToolInfo(
      tool: tool, icon: Icons.monitor_heart_outlined, label: 'Service status',
      description: 'Check campus data, connection and last updates',
      signedInOnly: false, segment: 'status',
      build: (_) => DeferredScreen(load: status.loadLibrary,
          builder: () => status.ServiceStatusScreen()),
    ),
    AppTool.sampleTimetables => AppToolInfo(
      tool: tool,
      icon: Icons.calendar_view_week,
      label: 'Sample Timetables',
      signedInOnly: false,
      description: 'Ready-made timetables for your branch and semester',
      inEditorMenu: true,
      segment: 'sample-timetables',
      build:
          (link) => DeferredScreen(
            load: sample_timetables_screen.loadLibrary,
            builder:
                () => sample_timetables_screen.SampleTimetablesScreen(
                  selectionLink: link,
                ),
          ),
    ),
    // No segment: a trim is meaningless without the timetable being
    // trimmed, and that cannot be rebuilt from a URL.
    AppTool.trimTimetable => AppToolInfo(
      tool: tool,
      icon: Icons.content_cut,
      label: 'Trim to Fit',
      signedInOnly: false,
      description: 'Picked too many courses? See which to drop',
      inEditorMenu: true,
      build:
          (link) => DeferredScreen(
            load: trim_timetable_screen.loadLibrary,
            builder:
                () => trim_timetable_screen.TrimTimetableScreen(link: link),
          ),
    ),
    AppTool.courseGuide => AppToolInfo(
      tool: tool,
      icon: Icons.menu_book,
      label: 'Curriculum',
      description: 'What your branch takes each semester',
      inEditorMenu: false,
      segment: 'course-guide',
      build:
          (_) => DeferredScreen(
            load: course_guide_screen.loadLibrary,
            builder: () => course_guide_screen.CourseGuideScreen(),
          ),
    ),
    AppTool.courseCatalog => AppToolInfo(
      tool: tool,
      icon: Icons.library_books_outlined,
      label: 'Course Catalog',
      description:
          'Every course, its prerequisites and when it last ran',
      inEditorMenu: false,
      segment: 'catalog',
      build:
          (_) => DeferredScreen(
            load: course_catalog_screen.loadLibrary,
            builder: () => course_catalog_screen.CourseCatalogScreen(),
          ),
    ),
    AppTool.degreeAudit => AppToolInfo(
      tool: tool,
      icon: Icons.fact_check_outlined,
      label: 'Degree Audit',
      description: 'See which core courses you have left',
      inEditorMenu: false,
      segment: 'degree-audit',
      build:
          (_) => DeferredScreen(
            load: degree_audit_screen.loadLibrary,
            builder: () => degree_audit_screen.DegreeAuditScreen(),
          ),
    ),
    AppTool.electives => AppToolInfo(
      tool: tool,
      icon: Icons.school,
      label: 'Electives',
      description:
          'Discipline, humanities and open electives',
      inEditorMenu: true,
      segment: 'electives',
      // Guests get timetables and electives only; the Firestore rules keep
      // every other collection to signed-in accounts.
      signedInOnly: false,
      build:
          (link) => DeferredScreen(
            load: electives_screen.loadLibrary,
            builder:
                () => electives_screen.ElectivesScreen(selectionLink: link),
          ),
    ),
    AppTool.minors => AppToolInfo(
      tool: tool,
      icon: Icons.workspace_premium_outlined,
      label: 'Minors',
      description: 'Minors and how far along you are',
      inEditorMenu: true,
      screen: DrawerScreen.minors,
      build:
          (link) => DeferredScreen(
            load: minors_screen.loadLibrary,
            builder: () => minors_screen.MinorsScreen(selectionLink: link),
          ),
    ),
    AppTool.profChambers => AppToolInfo(
      tool: tool,
      icon: Icons.person_search,
      label: 'Faculty',
      description: "Find a professor's chamber, contact and courses",
      inEditorMenu: true,
      screen: DrawerScreen.profChambers,
      build:
          (link) => DeferredScreen(
            load: professors_screen.loadLibrary,
            builder: () => professors_screen.ProfessorsScreen(selectionLink: link),
          ),
    ),
    AppTool.compareTimetables => AppToolInfo(
      tool: tool,
      icon: Icons.compare,
      label: 'Compare Timetables',
      description: 'Side-by-side timetable comparison',
      segment: 'compare',
      build: (_) => const TimetableComparisonScreen(),
    ),
    AppTool.credits => AppToolInfo(
      tool: tool,
      icon: Icons.info_outline,
      label: 'About',
      description: 'The people behind Tabulr',
      segment: 'credits',
      signedInOnly: false,
      build:
          (_) => DeferredScreen(
            load: credits_screen.loadLibrary,
            builder: () => credits_screen.CreditsScreen(),
          ),
    ),
    AppTool.guide => AppToolInfo(
      tool: tool,
      icon: Icons.auto_stories_outlined,
      label: 'Using Tabulr',
      description:
          'How to use each part of Tabulr',
      segment: 'guide',
      signedInOnly: false,
      build: (_) => const GuideScreen(),
    ),
    AppTool.profile => AppToolInfo(
      tool: tool,
      icon: Icons.badge_outlined,
      label: 'Profile',
      description: 'Your ID, branch and semester',
      segment: 'profile',
      inEditorMenu: true,
      build:
          (_) => DeferredScreen(
            load: profile_screen.loadLibrary,
            builder: () => profile_screen.ProfileScreen(),
          ),
    ),
  };

  static List<AppToolInfo> get all => [
    for (final tool in AppTool.values) of(tool),
  ];

  static List<AppToolInfo> get editorMenu => [
    for (final info in all)
      if (info.inEditorMenu && info.isReachable) info,
  ];

  /// Pages that became part of another. Shared links must keep working.
  static const _moved = {
    '/prerequisites': '/catalog',
    '/course-history': '/catalog',
  };

  static String currentPath(String path) => _moved[path] ?? path;

  /// The tool a URL path names, or null. Unreachable tools resolve to null so a
  /// stale link opens the app rather than an empty screen.
  static AppToolInfo? byPath(String? path) {
    if (path == null) return null;
    path = currentPath(path);
    for (final info in all) {
      if (info.path == path) return info.isReachable ? info : null;
    }
    return null;
  }

  static AppTool? byName(String name) {
    for (final tool in AppTool.values) {
      if (tool.name == name) return tool;
    }
    return null;
  }
}
