import 'package:flutter/material.dart';
import 'app_destinations.dart';
import 'app_tools.dart';

enum AppWorkspace { timetables, degree, calendar, papers, courses, help, admin }

/// Presentation groups only: access and permanent URLs still belong to each
/// feature. A public catalogue must not inherit a private neighbour's gate.
@immutable
class WorkspaceEntry {
  const WorkspaceEntry.screen(this.screen) : tool = null;
  const WorkspaceEntry.tool(this.tool) : screen = null;

  final DrawerScreen? screen;
  final AppTool? tool;

  /// The page's one name, wherever it is listed.
  String get label =>
      screen != null
          ? AppDestinations.of(screen!).label
          : AppTools.of(tool!).label;

  String get id => screen?.name ?? tool!.name;
  bool get isVisible =>
      screen != null
          ? AppDestinations.of(screen!).isVisible
          : AppTools.of(tool!).isReachable;
  IconData get icon =>
      screen != null
          ? AppDestinations.of(screen!).icon
          : AppTools.of(tool!).icon;
}

@immutable
class WorkspaceInfo {
  const WorkspaceInfo(
    this.workspace,
    this.label,
    this.icon,
    this.entries, {
    this.dockLabel,
  });

  /// A shorter name for a phone's bottom bar, where [label] would be tiny.
  final String? dockLabel;
  final AppWorkspace workspace;
  final String label;
  final IconData icon;
  final List<WorkspaceEntry> entries;
  List<WorkspaceEntry> get visibleEntries =>
      entries.where((entry) => entry.isVisible).toList();
}

abstract final class AppWorkspaces {
  static const primary = [
    AppWorkspace.timetables,
    AppWorkspace.degree,
    AppWorkspace.calendar,
    AppWorkspace.papers,
    AppWorkspace.courses,
  ];

  static const all = [
    WorkspaceInfo(
      AppWorkspace.timetables,
      'Timetables',
      Icons.view_week_outlined,
      [
        WorkspaceEntry.screen(DrawerScreen.timetables),
        WorkspaceEntry.tool(AppTool.sampleTimetables),
      ],
    ),
    WorkspaceInfo(AppWorkspace.degree, 'Degree', Icons.school_outlined, [
      WorkspaceEntry.screen(DrawerScreen.cgpaCalculator),
      WorkspaceEntry.tool(AppTool.courseGuide),
      WorkspaceEntry.tool(AppTool.electives),
      WorkspaceEntry.screen(DrawerScreen.minors),
      WorkspaceEntry.tool(AppTool.semesterPlan),
      WorkspaceEntry.tool(AppTool.degreeAudit),
    ]),
    WorkspaceInfo(
      AppWorkspace.calendar,
      'Week & Exams',
      Icons.calendar_today_outlined,
      [
        WorkspaceEntry.screen(DrawerScreen.examSeating),
        WorkspaceEntry.screen(DrawerScreen.calendar),
        WorkspaceEntry.screen(DrawerScreen.freeSlotFinder),
        WorkspaceEntry.screen(DrawerScreen.announcements),
      ],
    ),
    WorkspaceInfo(
      AppWorkspace.papers,
      'Past papers',
      Icons.folder_copy_outlined,
      [WorkspaceEntry.screen(DrawerScreen.acadDrives)],
    ),
    WorkspaceInfo(
      AppWorkspace.courses,
      'Courses & faculty',
      Icons.menu_book_outlined,
      [
        WorkspaceEntry.tool(AppTool.courseCatalog),
        WorkspaceEntry.screen(DrawerScreen.profChambers),
      ],
    ),
    WorkspaceInfo(
      AppWorkspace.help,
      'Help & support',
      Icons.help_outline_rounded,
      [
        WorkspaceEntry.tool(AppTool.guide),
        WorkspaceEntry.tool(AppTool.serviceStatus),
        WorkspaceEntry.screen(DrawerScreen.faq),
        WorkspaceEntry.screen(DrawerScreen.bugReport),
        WorkspaceEntry.tool(AppTool.credits),
      ],
    ),
    WorkspaceInfo(
      AppWorkspace.admin,
      'Admin',
      Icons.admin_panel_settings_outlined,
      [WorkspaceEntry.screen(DrawerScreen.admin)],
    ),
  ];

  /// A phone's bar holds four areas and More, so these two share one there.
  static const _together = {AppWorkspace.papers, AppWorkspace.courses};

  static final _papersAndCourses = WorkspaceInfo(
    AppWorkspace.papers,
    'Courses, faculty and papers',
    of(AppWorkspace.papers).icon,
    [for (final w in _together) ...of(w).entries],
    dockLabel: 'Explore',
  );

  static WorkspaceInfo onPhone(WorkspaceInfo info) =>
      _together.contains(info.workspace) ? _papersAndCourses : info;

  static WorkspaceInfo of(AppWorkspace workspace) =>
      all.firstWhere((info) => info.workspace == workspace);

  static WorkspaceInfo forScreen(DrawerScreen screen) => all.firstWhere(
    (info) => info.entries.any((entry) => entry.screen == screen),
  );

  static WorkspaceInfo? forTool(AppTool tool) {
    final screen = AppTools.of(tool).screen;
    if (screen != null) return forScreen(screen);
    for (final info in all) {
      if (info.entries.any((entry) => entry.tool == tool)) return info;
    }
    return null;
  }

  static String contextForScreen(DrawerScreen screen) {
    final info = forScreen(screen);
    final entry = info.entries.firstWhere((entry) => entry.screen == screen);
    return {info.label, entry.label}.join(' / ');
  }

  static String? contextForTool(AppTool tool) {
    final screen = AppTools.of(tool).screen;
    if (screen != null) return contextForScreen(screen);
    final info = forTool(tool);
    if (info == null) return null;
    final entry = info.entries.firstWhere((entry) => entry.tool == tool);
    return {info.label, entry.label}.join(' / ');
  }

  static List<WorkspaceInfo> get visible =>
      all.where((info) => info.visibleEntries.isNotEmpty).toList();
}
