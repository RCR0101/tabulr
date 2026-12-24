import 'package:flutter/material.dart';
import '../services/data/admin_service.dart';
import '../services/data/auth_service.dart';
import '../services/data/course_announcement_service.dart';

/// The screens the shell can show. Declaration order is navigation order.
enum DrawerScreen {
  timetables,
  calendar,
  freeSlotFinder,
  cgpaCalculator,
  examSeating,
  acadDrives,
  profChambers,
  announcements,
  minors,
  faq,
  bugReport,
  admin,
}

/// `AuthService().isAuthenticated`, or false before Firebase is up.
bool isSignedIn() {
  try {
    return AuthService().isAuthenticated;
  } catch (_) {
    return false;
  }
}

/// Who a destination is for. [bits] excludes personal Google accounts, which
/// the rules keep out of those collections.
enum DestinationAccess { everyone, signedIn, bits, announcements, admin }

/// One navigable screen, described once.
@immutable
class AppDestination {
  const AppDestination({
    required this.screen,
    required this.icon,
    required this.label,
    required this.slug,
    required this.description,
    this.access = DestinationAccess.signedIn,
  });

  final DrawerScreen screen;
  final IconData icon;

  /// The screen's URL path segment, e.g. `cgpa`. Permanent once shipped: it is
  /// a public URL.
  final String slug;

  /// Shown in the sidebar and as the command palette's title. One name per
  /// thing — the two used to disagree ("CGPA" vs "CGPA Calculator").
  final String label;

  /// The palette's subtitle. Also searched, so it carries the wording someone
  /// might type that isn't in [label].
  final String description;

  final DestinationAccess access;

  bool get isVisible {
    if (access == DestinationAccess.everyone) return true;
    if (!isSignedIn()) return false;
    try {
      return switch (access) {
        DestinationAccess.everyone || DestinationAccess.signedIn => true,
        DestinationAccess.bits => AuthService().isBitsAccount,
        DestinationAccess.announcements =>
          CourseAnnouncementService().canUseAnnouncements(),
        DestinationAccess.admin => AdminService().isAdmin,
      };
    } catch (_) {
      // Same Firebase-not-up hazard as [isSignedIn]: fail closed rather than
      // letting the whole sidebar fall over.
      return false;
    }
  }
}

/// The app's navigation entries, used by both the sidebar and the command
/// palette.
abstract final class AppDestinations {
  /// Exhaustive, so a new [DrawerScreen] doesn't compile until it is described
  /// here.
  static AppDestination of(DrawerScreen screen) => switch (screen) {
    DrawerScreen.timetables => const AppDestination(
      screen: DrawerScreen.timetables,
      slug: 'timetables',
      icon: Icons.schedule,
      label: 'My timetables',
      description: 'Build and manage your timetables',
      access: DestinationAccess.everyone,
    ),
    DrawerScreen.calendar => const AppDestination(
      screen: DrawerScreen.calendar,
      slug: 'calendar',
      icon: Icons.calendar_month,
      label: 'Calendar',
      description: 'Your week, exams and announcements in one view',
    ),
    DrawerScreen.freeSlotFinder => const AppDestination(
      screen: DrawerScreen.freeSlotFinder,
      slug: 'free-slots',
      icon: Icons.group,
      label: 'Free Time',
      description: 'Find common free slots with friends',
    ),
    DrawerScreen.cgpaCalculator => const AppDestination(
      screen: DrawerScreen.cgpaCalculator,
      slug: 'cgpa',
      icon: Icons.calculate,
      label: 'CGPA Calculator',
      description: 'Calculate, plan and project your CGPA',
    ),
    DrawerScreen.examSeating => const AppDestination(
      screen: DrawerScreen.examSeating,
      slug: 'exam-seating',
      icon: Icons.event_seat,
      label: 'Exam Seating',
      description: 'Find your exam room from your student ID',
      access: DestinationAccess.signedIn,
    ),
    DrawerScreen.acadDrives => const AppDestination(
      screen: DrawerScreen.acadDrives,
      slug: 'acad-drives',
      icon: Icons.folder_shared,
      label: 'Acad Drives',
      description: 'Course materials and resources',
    ),
    DrawerScreen.profChambers => const AppDestination(
      screen: DrawerScreen.profChambers,
      slug: 'professors',
      icon: Icons.person,
      label: 'Faculty',
      description: 'Faculty chambers, contacts and courses taught',
    ),
    DrawerScreen.announcements => const AppDestination(
      screen: DrawerScreen.announcements,
      slug: 'announcements',
      icon: Icons.campaign,
      label: 'Updates',
      description: 'Course announcements from your classmates',
      access: DestinationAccess.announcements,
    ),
    DrawerScreen.minors => const AppDestination(
      screen: DrawerScreen.minors,
      slug: 'minors',
      icon: Icons.workspace_premium_outlined,
      label: 'Minors',
      description: 'Browse minor programmes and track your progress',
      access: DestinationAccess.signedIn,
    ),
    DrawerScreen.faq => const AppDestination(
      screen: DrawerScreen.faq,
      slug: 'faq',
      icon: Icons.help_outline,
      label: 'Academic Rules',
      description: 'FAQ: rules on grades, attendance, registration and more',
      access: DestinationAccess.signedIn,
    ),
    DrawerScreen.bugReport => const AppDestination(
      screen: DrawerScreen.bugReport,
      slug: 'bug-report',
      icon: Icons.bug_report_outlined,
      label: 'Report a Problem',
      description: 'File and track bug reports',
      access: DestinationAccess.bits,
    ),
    DrawerScreen.admin => const AppDestination(
      screen: DrawerScreen.admin,
      slug: 'admin',
      icon: Icons.admin_panel_settings,
      label: 'Admin',
      description: 'Admin panel',
      access: DestinationAccess.admin,
    ),
  };

  /// Every destination, in navigation order.
  static List<AppDestination> get all => [
    for (final screen in DrawerScreen.values) of(screen),
  ];

  /// Those the current user can reach.
  static List<AppDestination> get visible => [
    for (final destination in all)
      if (destination.isVisible) destination,
  ];
}
