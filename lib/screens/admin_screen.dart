import 'package:flutter/material.dart';
import '../services/data/data_freshness_service.dart';
import '../services/data/config_service.dart';
import '../services/ui/responsive_service.dart';
import '../widgets/app_destinations.dart';
import '../constants/app_constants.dart';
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
    Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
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

  Widget _managementCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
    Key? key,
    Widget? badge,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final phone = MediaQuery.sizeOf(context).width < 800;
    return TabulrSurface(
      key: key,
      onTap: onTap,
          level: TabulrSurfaceLevel.panel,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 19, color: color),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: phone ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    if (!phone) const SizedBox(height: 2),
                    if (!phone) Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurface.withValues(
                          alpha: AppDesign.opacityMedium,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (badge != null) badge,
              if (!phone) Icon(
                Icons.chevron_right_rounded,
                color: scheme.onSurface.withValues(alpha: AppDesign.opacityLow),
              ),
            ],
          ),
        );
  }

  List<Widget> _managementCards() {
    final accent = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;
    final tertiary = Theme.of(context).colorScheme.tertiary;
    return [
      _managementCard(
        key: TutorialKeys.adminManagement,
        icon: Icons.menu_book_rounded,
        title: 'Course Management',
        subtitle: 'Courses, sections & exams',
        color: accent,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(page: const CourseManagementScreen()),
            ),
      ),
      _managementCard(
        icon: Icons.inventory_2_outlined,
        title: 'Courses Master',
        subtitle: 'The whole catalogue, offered or not',
        color: accent,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const CoursesMasterManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.workspace_premium_outlined,
        title: 'Minor Programmes',
        subtitle: 'Minor catalogue & course groups',
        color: accent,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(page: const MinorManagementScreen()),
            ),
      ),
      _managementCard(
        icon: Icons.event_seat_rounded,
        title: 'Exam Seating',
        subtitle: 'Rooms & allocations',
        color: secondary,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const ExamSeatingManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.person_rounded,
        title: 'Professor Chambers',
        subtitle: 'Chamber & contact info',
        color: tertiary,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const ProfessorManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.auto_stories_rounded,
        title: 'Curriculum',
        subtitle: 'Compulsory courses per branch',
        color: accent,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const CourseGuideManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.workspaces_rounded,
        title: 'Branch Groups',
        subtitle: 'First-year course groups',
        color: secondary,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const BranchGroupManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.account_tree_rounded,
        title: 'Prerequisites',
        subtitle: 'Prereqs & co-requisites',
        color: tertiary,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const PrerequisitesManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.content_copy_rounded,
        title: 'Duplicate Courses',
        subtitle: 'Equivalence groups',
        color: secondary,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const DuplicateCoursesManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.event_note_rounded,
        title: 'Academic Calendar',
        subtitle: 'Holidays, deadlines & exams',
        color: tertiary,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const AcademicCalendarManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.add_link_rounded,
        title: 'Drive Submissions',
        subtitle: 'Approve new Acad Drive links',
        color: secondary,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(page: const DriveSubmissionsScreen()),
            ),
      ),
      _managementCard(
        icon: Icons.bug_report_rounded,
        title: 'Bug Tracker',
        subtitle: 'User reports & status',
        color: accent,
        badge: const BugAttentionBadge(),
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(page: const BugTrackerScreen()),
            ),
      ),
    ];
  }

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
    final wide = MediaQuery.sizeOf(context).width >= 800;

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
          child: wide ? _wideLayout() : _narrowLayout(),
        ),
      ),
    );
  }

  /// What needs doing comes first, then the pages, then uploads and settings.
  List<Widget> _top() => [
        AdminTodoPanel(freshness: _freshness, onOpen: _openTodo),
        const SizedBox(height: AppDesign.spacingMd),
        const UpstreamNoticesPanel(),
        _managementGrid(),
        const SizedBox(height: AppDesign.spacingMd),
        DataFreshnessPanel(rows: _freshness, onOpen: _open),
        const SizedBox(height: AppDesign.spacingMd),
      ];

  Widget _narrowLayout() {
    return Column(
      children: [
        ..._top(),
        Column(
          spacing: AppDesign.spacingMd,
          children: [
            TimetableUploadSection(key: TutorialKeys.adminTimetableUpload),
            ArchiveSection(key: _archiveKey, config: _config),
            ExamUploadSection(key: TutorialKeys.adminExamUpload, campus: _examCampus),
            ProfessorsSection(key: _profsKey, campus: _profsCampus),
            SemesterDatesSection(key: _datesKey),
            _calendarLinksSection(),
            _aiAccessSection(),
          ],
        ),
      ],
    );
  }

  /// Cards of one width, so partial rows stay symmetric.
  Widget _managementGrid() {
    final phone = MediaQuery.sizeOf(context).width < 800;
    final perRow = phone ? 2 : 3;
    final gap = phone ? AppDesign.spacingSm : AppDesign.spacingMd;
    final cards = _managementCards();
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = (constraints.maxWidth - gap * (perRow - 1)) / perRow;
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards) SizedBox(width: cardWidth, child: card),
          ],
        );
      },
    );
  }

  Widget _statusPill(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
        ),
      );

  Widget _wideLayout() {
    return Column(
      children: [
        AdminToolbar(
          leading: const Text(
            'Operations',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          children: [
            _statusPill(
              '${CampusConstants.ids.length} campuses',
              Theme.of(context).colorScheme.primary,
            ),
            _statusPill(
              ConfigService().mcpOff ? 'Connect AI off' : 'Connect AI on',
              ConfigService().mcpOff
                  ? AppDesign.warning(context)
                  : AppDesign.success(context),
            ),
            _statusPill(
              ConfigService().calendarFeedsOff
                  ? 'Calendar links off'
                  : 'Calendar links on',
              ConfigService().calendarFeedsOff
                  ? AppDesign.warning(context)
                  : AppDesign.success(context),
            ),
          ],
        ),
        const SizedBox(height: AppDesign.spacingMd),
        ..._top(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                spacing: AppDesign.spacingMd,
                children: [TimetableUploadSection(key: TutorialKeys.adminTimetableUpload), ArchiveSection(key: _archiveKey, config: _config)],
              ),
            ),
            const SizedBox(width: AppDesign.spacingMd),
            Expanded(
              flex: 2,
              child: Column(
                spacing: AppDesign.spacingMd,
                children: [
                  ExamUploadSection(key: TutorialKeys.adminExamUpload, campus: _examCampus),
                  ProfessorsSection(key: _profsKey, campus: _profsCampus),
                  SemesterDatesSection(key: _datesKey),
                  _calendarLinksSection(),
                  _aiAccessSection(),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
