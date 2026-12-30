import 'package:flutter/material.dart';
import '../services/data/data_freshness_service.dart';
import '../services/data/config_service.dart';
import '../services/data/registration_access.dart';
import '../services/ui/responsive_service.dart';
import '../widgets/app_destinations.dart';
import '../utils/design_constants.dart';
import '../utils/page_transitions.dart';
import 'admin/academic_calendar_management_screen.dart';
import 'admin/branch_group_management_screen.dart';
import 'admin/course_guide_management_screen.dart';
import 'admin/prerequisites_management_screen.dart';
import 'admin/duplicate_courses_management_screen.dart';
import 'admin/course_management_screen.dart';
import 'admin/courses_master_management_screen.dart';
import 'admin/minor_management_screen.dart';
import 'admin/exam_seating_management_screen.dart';
import 'admin/professor_management_screen.dart';
import 'admin/bug_tracker_screen.dart';
import 'admin/drive_submissions_screen.dart';
import '../widgets/admin/admin_todo_panel.dart';
import '../widgets/admin/data_freshness_panel.dart' hide FreshnessRow;
import '../widgets/admin/upstream_notices_panel.dart';
import '../widgets/admin/bug_attention_badge.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_tappable.dart';
import '../utils/admin_guide_content.dart';
import 'guide_screen.dart';
import '../models/admin_todo.dart';
import '../models/data_freshness.dart';
import '../widgets/tutorial_service.dart';
import '../widgets/admin/admin_workspace.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/admin/timetable_upload_section.dart';
import '../widgets/admin/exam_upload_section.dart';
import '../widgets/admin/professors_section.dart';
import '../widgets/admin/archive_section.dart';
import '../widgets/admin/semester_dates_section.dart';
import '../widgets/admin/switch_section.dart';
import '../widgets/admin/student_feature_switches.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  @override
  void initState() {
    super.initState();
    TutorialService().autoStart(
      context,
      DrawerScreen.admin,
      isMounted: () => mounted,
    );
    _config.then((_) {
      if (mounted) setState(() {}); // the state pills
    }).catchError((_) {});
  }

  late final Future<List<FreshnessRow>> _freshness = DataFreshnessService.load();

  late final Future<void> _config = ConfigService().reloadAppConfig();

  final _examCampus = ValueNotifier('hyderabad');
  final _profsCampus = ValueNotifier('hyderabad');

  @override
  void dispose() {
    _examCampus.dispose();
    _profsCampus.dispose();
    super.dispose();
  }

  // Where a to-do or a freshness row scrolls to. Every section has a global key,
  // so a half-filled form survives the switch between the narrow and wide layout.
  final _profsKey = GlobalKey();
  final _datesKey = GlobalKey();
  final _archiveKey = GlobalKey();
  final _aiKey = GlobalKey();
  final _linksKey = GlobalKey();

  void _scrollTo(GlobalKey key) {
    final target = key.currentContext;
    if (target == null) return;
    AdminSection.reveal(target);
    // Once it has opened, so the scroll knows how tall it is.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!target.mounted) return;
      Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    });
  }

  void _open(AdminPage page, [String? campus]) {
    void push(Widget screen) => Navigator.push(context, FadeSlidePageRoute<void>(page: screen));
    switch (page) {
      case AdminPage.timetable:
        _scrollTo(TutorialKeys.adminTimetableUpload);
      case AdminPage.seating:
        if (campus != null) _examCampus.value = campus;
        _scrollTo(TutorialKeys.adminExamUpload);
      case AdminPage.professors:
        if (campus != null) _profsCampus.value = campus;
        _scrollTo(_profsKey);
      case AdminPage.semesterDates:
        _scrollTo(_datesKey);
      case AdminPage.archive:
        _scrollTo(_archiveKey);
      case AdminPage.aiAccess:
        _scrollTo(_aiKey);
      case AdminPage.calendar:
        push(const AcademicCalendarManagementScreen());
      case AdminPage.chambers:
        push(ProfessorManagementScreen(campusId: campus));
      case AdminPage.prerequisites:
        push(const PrerequisitesManagementScreen());
      case AdminPage.courses:
        push(CourseManagementScreen(campusId: campus));
      case AdminPage.curriculum:
        push(const CourseGuideManagementScreen());
      case AdminPage.bugs:
        push(const BugTrackerScreen());
      case AdminPage.drives:
        push(const DriveSubmissionsScreen());
    }
  }

  /// A to-do about particular courses lists them first, so the admin knows
  /// which to look for.
  Future<void> _openTodo(AdminTodo todo) async {
    final page = todo.page!;
    if (todo.codes.isEmpty) return _open(page, todo.campus);
    final editable = page == AdminPage.courses;
    await AppDialog.adaptive<void>(
      context: context,
      title: todo.title,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(editable ? '${todo.detail} Tap a course to edit it.' : todo.detail),
          const SizedBox(height: AppDesign.spacingSm + 4),
          Wrap(
            spacing: AppDesign.spacingSm,
            runSpacing: AppDesign.spacingSm,
            children: [
              for (final code in todo.codes)
                if (editable)
                  ActionChip(
                    label: Text(code),
                    onPressed: () => Navigator.push(
                      context,
                      FadeSlidePageRoute<void>(
                        page: CourseManagementScreen(campusId: todo.campus, search: code),
                      ),
                    ),
                  )
                else
                  Chip(label: Text(code)),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        if (!editable)
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              _open(page, todo.campus);
            },
            child: const Text('Open Curriculum'),
          ),
      ],
    );
  }

  Widget _manageRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget Function() page,
    Widget? badge,
  }) {
    final text = Theme.of(context).textTheme;
    return AppTappable(
      borderRadius: AppDesign.innerBorderRadius(context),
      onTap: () => Navigator.push(context, FadeSlidePageRoute<void>(page: page())),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDesign.spacingSm, vertical: AppDesign.spacingSm),
        child: Row(
          children: [
            Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: AppDesign.spacingSm + 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                  Text(subtitle, style: text.bodySmall?.copyWith(color: AppDesign.muted(context))),
                ],
              ),
            ),
            if (badge != null) badge,
            Icon(Icons.chevron_right_rounded, size: 20, color: AppDesign.muted(context)),
          ],
        ),
      ),
    );
  }

  Widget _manageGroup(String title, List<Widget> rows, {Key? key}) => TabulrSurface(
        key: key,
        level: TabulrSurfaceLevel.panel,
        padding: const EdgeInsets.all(AppDesign.spacingSm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppDesign.spacingSm, AppDesign.spacingSm, AppDesign.spacingSm, AppDesign.spacingXs),
              child: Text(
                title,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(color: AppDesign.muted(context)),
              ),
            ),
            ...rows,
          ],
        ),
      );

  List<Widget> _manageGroups() => [
        _manageGroup('Courses', key: TutorialKeys.adminManagement, [
          _manageRow(
            icon: Icons.menu_book_rounded,
            title: 'Course Management',
            subtitle: 'Courses, sections and exams',
            page: () => const CourseManagementScreen(),
          ),
          _manageRow(
            icon: Icons.inventory_2_outlined,
            title: 'Courses Master',
            subtitle: 'The whole catalogue, offered or not',
            page: () => const CoursesMasterManagementScreen(),
          ),
          _manageRow(
            icon: Icons.account_tree_rounded,
            title: 'Prerequisites',
            subtitle: 'What must be done before or alongside',
            page: () => const PrerequisitesManagementScreen(),
          ),
          _manageRow(
            icon: Icons.content_copy_rounded,
            title: 'Duplicate Courses',
            subtitle: 'Courses that count as the same',
            page: () => const DuplicateCoursesManagementScreen(),
          ),
        ]),
        _manageGroup('Degrees', [
          _manageRow(
            icon: Icons.auto_stories_rounded,
            title: 'Curriculum',
            subtitle: 'Compulsory courses per branch',
            page: () => const CourseGuideManagementScreen(),
          ),
          _manageRow(
            icon: Icons.workspaces_rounded,
            title: 'Branch Groups',
            subtitle: 'First-year course groups',
            page: () => const BranchGroupManagementScreen(),
          ),
          _manageRow(
            icon: Icons.workspace_premium_outlined,
            title: 'Minor Programmes',
            subtitle: 'Minors and their course groups',
            page: () => const MinorManagementScreen(),
          ),
        ]),
        _manageGroup('This term', [
          _manageRow(
            icon: Icons.event_note_rounded,
            title: 'Academic Calendar',
            subtitle: 'Holidays, deadlines and exams',
            page: () => const AcademicCalendarManagementScreen(),
          ),
          _manageRow(
            icon: Icons.event_seat_rounded,
            title: 'Exam Seating',
            subtitle: 'Rooms for each exam',
            page: () => const ExamSeatingManagementScreen(),
          ),
          _manageRow(
            icon: Icons.person_rounded,
            title: 'Professor Chambers',
            subtitle: 'Chambers and contacts',
            page: () => const ProfessorManagementScreen(),
          ),
        ]),
        _manageGroup('From students', [
          _manageRow(
            icon: Icons.bug_report_rounded,
            title: 'Bug Tracker',
            subtitle: 'Reports and replies',
            badge: const BugAttentionBadge(),
            page: () => const BugTrackerScreen(),
          ),
          _manageRow(
            icon: Icons.add_link_rounded,
            title: 'Drive Submissions',
            subtitle: 'New Acad Drive links to approve',
            page: () => const DriveSubmissionsScreen(),
          ),
        ]),
      ];

  /// Switches every live calendar link off at once. Feeds then serve an empty
  /// calendar, which clears subscribers' events.
  Widget _calendarLinksSection() => SwitchSection(
        key: _linksKey,
        title: 'Live Calendar Links',
        icon: Icons.event_repeat_rounded,
        off: ConfigService().calendarFeedsOff,
        onText: 'On: students can subscribe to their timetable from their calendar app.',
        offText: 'Off: every link serves an empty calendar and the app hides the option.',
        confirmTitle: 'Turn off all calendar links?',
        confirmMessage: 'Every subscribed calendar empties at its next refresh. '
            'Turning them back on restores them; nobody needs to resubscribe.',
        subject: 'Calendar links are',
        setOff: ConfigService().setCalendarFeedsOff,
        onChanged: () {
          if (mounted) setState(() {});
        },
      );

  /// Switches the MCP server (workers/tabulr-mcp) off for students, e.g. if it
  /// eats into the Cloudflare account's shared daily requests.
  Widget _aiAccessSection() => SwitchSection(
        key: _aiKey,
        title: 'Connect AI',
        icon: Icons.smart_toy_outlined,
        off: ConfigService().mcpOff,
        onText: 'On: students can connect an AI assistant from the My timetables page.',
        offText: 'Off for students: their assistants are refused and the app hides '
            'the button. Admin accounts still work.',
        confirmTitle: 'Turn off AI access for students?',
        confirmMessage: 'Their assistants stop getting answers from Tabulr within about a minute. '
            'Admin accounts keep working. Turning it back on restores '
            'everyone; nobody needs to reconnect.',
        subject: 'AI access is',
        setOff: ConfigService().setMcpOff,
        onChanged: () {
          if (mounted) setState(() {});
        },
      );

  @override
  Widget build(BuildContext context) {
    final padding = ResponsiveService.getAdaptivePadding(
      context,
      const EdgeInsets.all(AppDesign.spacingMd),
    );
    // The sidebar takes some of the window on a computer.
    final wide = MediaQuery.sizeOf(context).width >= 1000;

    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: 'Admin',
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.menu_book_outlined, size: 18),
            label: const Text('Handbook'),
            onPressed: () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: GuideScreen(
                  sections: adminGuideSections,
                  title: 'Admin handbook',
                  subtitle: 'What each part does, and the semester routine',
                  linkable: false,
                ),
              ),
            ),
          ),
        ],
      ),
      body: AdminWorkspace(
        padding: EdgeInsets.zero,
        child: SingleChildScrollView(
          padding: padding,
          child: _layout(wide),
        ),
      ),
    );
  }

  /// Which term the app is on. Every upload and archive depends on it.
  Widget _termLine() {
    final config = ConfigService();
    final [years, half, ...] = [...config.currentTerm.split('_sem'), ''];
    if (half.isEmpty) return const SizedBox.shrink();
    final day = MaterialLocalizations.of(context).formatShortMonthDay;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, AppDesign.spacingSm + 4),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          'Tabulr is on Semester $half of $years, ${day(config.semesterStart)} to ${day(config.semesterEnd)}.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppDesign.muted(context)),
        ),
      ),
    );
  }

  Widget _registrationSwitches() => ListenableBuilder(
        listenable: RegistrationAccess.instance,
        builder: (context, _) {
          final access = RegistrationAccess.instance;
          return Column(spacing: AppDesign.spacingMd, children: [
            SwitchSection(
              title: 'Registration mode',
              icon: Icons.fact_check_outlined,
              off: access.registrationOff,
              onText: 'Students can open Registration from the timetable editor.',
              offText: 'Only admins can open Registration and connect to ERP.',
              confirmTitle: 'Hide Registration from students?',
              confirmMessage: 'This closes student checklists and stops ERP checks. '
                  'Saved marks and backups stay intact. Admins keep access.',
              subject: 'Registration mode is',
              setOff: ConfigService().setRegistrationOff,
            ),
            SwitchSection(
              title: 'Connect to ERP',
              icon: Icons.link,
              off: !access.erpEnabled,
              onText: access.registrationOff
                  ? 'Students will see Connect to ERP when Registration mode is back on.'
                  : 'Students can connect the ERP reader on desktop web.',
              offText: 'Only admins see Connect to ERP on desktop web.',
              confirmTitle: 'Turn off ERP checks for students?',
              confirmMessage: 'Student checks stop and the button disappears. '
                  'This leaves the Registration mode setting unchanged. Admins can still connect.',
              subject: 'Student ERP access is',
              setOff: ConfigService().setErpOff,
            ),
          ]);
        },
      );

  Widget _studentFeatures() => AdminSection(
        title: 'Student features',
        subtitle: 'Choose which features students can use',
        child: Column(
          spacing: AppDesign.spacingMd,
          children: [
            _registrationSwitches(),
            _calendarLinksSection(),
            _aiAccessSection(),
            const StudentFeatureSwitches(),
          ],
        ),
      );

  /// What needs doing comes first, with the state of the data; then the pages,
  /// the uploads and the settings.
  Widget _layout(bool wide) {
    const gap = AppDesign.spacingMd;
    Widget stack(List<Widget> children) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: children,
        );
    Widget pair(int left, Widget a, int right, Widget b) => wide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: gap,
            children: [Expanded(flex: left, child: a), Expanded(flex: right, child: b)],
          )
        : stack([a, b]);

    final groups = _manageGroups();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _termLine(),
        pair(
          3,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const UpstreamNoticesPanel(),
              AdminTodoPanel(freshness: _freshness, onOpen: _openTodo),
              const AdminGroupTitle('Manage data'),
              pair(1, stack([groups[0], groups[3]]), 1, stack([groups[1], groups[2]])),
            ],
          ),
          2,
          DataFreshnessPanel(rows: _freshness, onOpen: _open),
        ),
        const AdminGroupTitle('Uploads'),
        pair(
          3,
          TimetableUploadSection(key: TutorialKeys.adminTimetableUpload),
          2,
          stack([
            ExamUploadSection(key: TutorialKeys.adminExamUpload, campus: _examCampus),
            ProfessorsSection(key: _profsKey, campus: _profsCampus),
          ]),
        ),
        const AdminGroupTitle('This semester'),
        pair(
          1,
          SemesterDatesSection(key: _datesKey, config: _config),
          1,
          stack([
            ArchiveSection(key: _archiveKey, config: _config),
            _studentFeatures(),
          ]),
        ),
      ],
    );
  }
}
