import 'package:flutter/material.dart';

import '../../screens/admin/academic_calendar_management_screen.dart'
    deferred as admin_calendar;
import '../../screens/admin/branch_group_management_screen.dart'
    deferred as admin_branch_groups;
import '../../screens/admin/bug_tracker_screen.dart' deferred as admin_bugs;
import '../../screens/admin/course_guide_management_screen.dart'
    deferred as admin_course_guide;
import '../../screens/admin/course_management_screen.dart'
    deferred as admin_courses;
import '../../screens/admin/courses_master_management_screen.dart'
    deferred as admin_courses_master;
import '../../screens/admin/drive_submissions_screen.dart'
    deferred as admin_drive_submissions;
import '../../screens/admin/duplicate_courses_management_screen.dart'
    deferred as admin_duplicates;
import '../../screens/admin/exam_seating_management_screen.dart'
    deferred as admin_exam_seating;
import '../../screens/admin/minor_management_screen.dart'
    deferred as admin_minors;
import '../../screens/admin/prerequisites_management_screen.dart'
    deferred as admin_prereqs;
import '../../screens/admin/professor_management_screen.dart'
    deferred as admin_professors;
import '../../utils/page_transitions.dart';
import '../command_palette.dart';
import '../common/deferred_screen.dart';

/// Deferred command-palette launchers for every admin sub-screen.
/// Kept in its own file so the main bundle never eagerly loads admin screens.
List<CommandPaletteEntry> buildAdminPaletteEntries(NavigatorState nav) {
  void open(Future<void> Function() load, Widget Function() build) {
    nav.push(
      FadeSlidePageRoute<void>(
        page: DeferredScreen(load: load, builder: build),
      ),
    );
  }

  return [
    CommandPaletteEntry(
      label: 'Admin: Bug Tracker',
      subtitle: 'Review and reply to student bug reports',
      icon: Icons.bug_report_outlined,
      category: CommandCategory.navigation,
      keywords: const ['admin', 'bugs', 'issues', 'reports', 'tracker'],
      onSelect: () => open(admin_bugs.loadLibrary, () => admin_bugs.BugTrackerScreen()),
    ),
    CommandPaletteEntry(
      label: 'Admin: Drive Submissions',
      subtitle: 'Approve drive links and resolve broken-file reports',
      icon: Icons.folder_shared_outlined,
      category: CommandCategory.navigation,
      keywords: const ['admin', 'drives', 'acad', 'submissions', 'approve', 'reports'],
      onSelect: () => open(
        admin_drive_submissions.loadLibrary,
        () => admin_drive_submissions.DriveSubmissionsScreen(),
      ),
    ),
    CommandPaletteEntry(
      label: 'Admin: Course Management',
      subtitle: 'Edit timetable courses, sections, and exam dates',
      icon: Icons.edit_calendar_outlined,
      category: CommandCategory.navigation,
      keywords: const ['admin', 'courses', 'sections', 'timetable', 'edit'],
      onSelect: () => open(admin_courses.loadLibrary, () => admin_courses.CourseManagementScreen()),
    ),
    CommandPaletteEntry(
      label: 'Admin: Courses Master',
      subtitle: 'Manage the canonical course catalog and credits',
      icon: Icons.library_books_outlined,
      category: CommandCategory.navigation,
      keywords: const ['admin', 'master', 'catalog', 'credits'],
      onSelect: () => open(
        admin_courses_master.loadLibrary,
        () => admin_courses_master.CoursesMasterManagementScreen(),
      ),
    ),
    CommandPaletteEntry(
      label: 'Admin: Duplicate Courses',
      subtitle: 'Merge and reconcile duplicate course entries',
      icon: Icons.merge_type_rounded,
      category: CommandCategory.navigation,
      keywords: const ['admin', 'duplicates', 'merge', 'cleanup'],
      onSelect: () => open(
        admin_duplicates.loadLibrary,
        () => admin_duplicates.DuplicateCoursesManagementScreen(),
      ),
    ),
    CommandPaletteEntry(
      label: 'Admin: Curriculum',
      subtitle: 'Compulsory courses and elective lists by branch',
      icon: Icons.menu_book_outlined,
      category: CommandCategory.navigation,
      keywords: const ['admin', 'curriculum', 'guide', 'cdc', 'branches', 'electives'],
      onSelect: () => open(
        admin_course_guide.loadLibrary,
        () => admin_course_guide.CourseGuideManagementScreen(),
      ),
    ),
    CommandPaletteEntry(
      label: 'Admin: Branch Groups',
      subtitle: 'Manage elective branch group mappings',
      icon: Icons.account_tree_outlined,
      category: CommandCategory.navigation,
      keywords: const ['admin', 'branch', 'groups', 'electives'],
      onSelect: () => open(
        admin_branch_groups.loadLibrary,
        () => admin_branch_groups.BranchGroupManagementScreen(),
      ),
    ),
    CommandPaletteEntry(
      label: 'Admin: Prerequisites',
      subtitle: 'Edit prerequisite chains and rules',
      icon: Icons.schema_outlined,
      category: CommandCategory.navigation,
      keywords: const ['admin', 'prereq', 'prerequisites', 'rules'],
      onSelect: () => open(
        admin_prereqs.loadLibrary,
        () => admin_prereqs.PrerequisitesManagementScreen(),
      ),
    ),
    CommandPaletteEntry(
      label: 'Admin: Minor Programmes',
      subtitle: 'Manage minor curricula and verification status',
      icon: Icons.workspace_premium_outlined,
      category: CommandCategory.navigation,
      keywords: const ['admin', 'minors', 'programmes'],
      onSelect: () => open(admin_minors.loadLibrary, () => admin_minors.MinorManagementScreen()),
    ),
    CommandPaletteEntry(
      label: 'Admin: Professor Chambers',
      subtitle: 'Edit faculty chambers, schedules, and suggestions',
      icon: Icons.person_search_outlined,
      category: CommandCategory.navigation,
      keywords: const ['admin', 'professors', 'faculty', 'chambers'],
      onSelect: () => open(
        admin_professors.loadLibrary,
        () => admin_professors.ProfessorManagementScreen(),
      ),
    ),
    CommandPaletteEntry(
      label: 'Admin: Exam Seating',
      subtitle: 'Manage room assignments and seating data',
      icon: Icons.event_seat_outlined,
      category: CommandCategory.navigation,
      keywords: const ['admin', 'exam', 'seating', 'rooms'],
      onSelect: () => open(
        admin_exam_seating.loadLibrary,
        () => admin_exam_seating.ExamSeatingManagementScreen(),
      ),
    ),
    CommandPaletteEntry(
      label: 'Admin: Academic Calendar',
      subtitle: 'Edit campus calendar events and exam windows',
      icon: Icons.calendar_month_outlined,
      category: CommandCategory.navigation,
      keywords: const ['admin', 'calendar', 'dates', 'holidays'],
      onSelect: () => open(
        admin_calendar.loadLibrary,
        () => admin_calendar.AcademicCalendarManagementScreen(),
      ),
    ),
  ];
}
