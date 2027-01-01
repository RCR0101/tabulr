import '../widgets/common/hover_nudge.dart';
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
import '../widgets/common/app_dropdown.dart';
import '../widgets/common/app_tappable.dart';
import '../utils/admin_guide_content.dart';
import 'guide_screen.dart';
import 'availability_workspace.dart';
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
import '../services/ui/secure_logger.dart';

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
    }).catchError(SecureLogger.ignored('ADMIN', 'Settings unavailable'));
  }

  late final Future<List<FreshnessRow>> _freshness = DataFreshnessService.load();

  late final Future<void> _config = ConfigService().reloadAppConfig();

  final _examCampus = ValueNotifier('hyderabad');
  final _profsCampus = ValueNotifier('hyderabad');

  @override
  void dispose() {
    _section.dispose();
    _examCampus.dispose();
    _profsCampus.dispose();
    super.dispose();
  }

  // Where a to-do or a freshness row scrolls to. Every section has a global key,
  // so a half-filled form survives the switch between the narrow and wide layout.
  final _overviewKey = GlobalKey();
  final _manageKey = GlobalKey();
  final _uploadsKey = GlobalKey();
  final _semesterKey = GlobalKey();
  final _featuresKey = GlobalKey();
  final _profsKey = GlobalKey();
  final _datesKey = GlobalKey();
  final _archiveKey = GlobalKey();
  final _aiKey = GlobalKey();
  final _linksKey = GlobalKey();

  final _section = ValueNotifier<int>(0);
  final _viewport = GlobalKey();
  late final _sections = [
    ('Overview', Icons.dashboard_outlined, _overviewKey),
    ('Manage data', Icons.dataset_outlined, _manageKey),
    ('Uploads', Icons.cloud_upload_outlined, _uploadsKey),
    ('Semester', Icons.calendar_today_outlined, _semesterKey),
    ('Features', Icons.toggle_on_outlined, _featuresKey),
  ];

  bool _trackSection(ScrollNotification event) {
    if (event.depth != 0 || event.metrics.axis != Axis.vertical) return false;
    final box = _viewport.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final threshold = box.localToGlobal(Offset.zero).dy + 40;
    var active = 0;
    for (final (i, item) in _sections.indexed) {
      final anchor = item.$3.currentContext?.findRenderObject() as RenderBox?;
      if (anchor != null && anchor.hasSize && anchor.localToGlobal(Offset.zero).dy <= threshold) {
        active = i;
      }
    }
    _section.value = event.metrics.extentAfter == 0 && event.metrics.pixels > 0
        ? _sections.length - 1
        : active;
    return false;
  }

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
            HoverNudge(child: Icon(Icons.chevron_right_rounded, size: 20, color: AppDesign.muted(context))),
          ],
        ),
      ),
    );
  }

  Widget _manageGroup(String title, List<Widget> rows, {Key? key}) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return TabulrSurface(
      key: key,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDesign.spacingMd,
              AppDesign.spacingSm + 4,
              AppDesign.spacingMd,
              AppDesign.spacingSm + 2,
            ),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 18,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: AppDesign.borderRadiusXxs,
                  ),
                ),
                const SizedBox(width: AppDesign.spacingSm + 2),
                Expanded(
                  child: Text(
                    title,
                    style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: scheme.onSurface.withValues(alpha: 0.06),
                    borderRadius: AppDesign.pillBorderRadius,
                  ),
                  child: Text(
                    '${rows.length}',
                    style: AppDesign.tabular(
                      text.labelSmall?.copyWith(
                            color: AppDesign.muted(context),
                            fontWeight: FontWeight.w600,
                          ) ??
                          const TextStyle(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: AppDesign.dividerColor(context)),
          Padding(
            padding: const EdgeInsets.all(AppDesign.spacingSm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, row) in rows.indexed) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 40,
                      endIndent: 8,
                      color: AppDesign.dividerColor(context),
                    ),
                  row,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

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
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ValueListenableBuilder<int>(
                valueListenable: _section,
                builder: (_, index, _) => _dashboardHeader(wide, index),
              ),
            ),
            Expanded(
              child: NotificationListener<ScrollNotification>(
                onNotification: _trackSection,
                child: SingleChildScrollView(
                  key: _viewport,
                  padding: padding,
                  child: _layout(wide),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Which term the app is on, plus quick-jump links to each dashboard module.
  Widget _dashboardHeader(bool wide, int index) {
    final config = ConfigService();
    final [years, half, ...] = [...config.currentTerm.split('_sem'), ''];
    final day = MaterialLocalizations.of(context).formatShortMonthDay;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (!wide || MediaQuery.textScalerOf(context).scale(14) > 17) {
      return AppDropdown<int>(
        value: index,
        height: 44,
        isExpanded: true,
        items: [
          for (final (i, item) in _sections.indexed)
            DropdownMenuItem(value: i, child: Text(item.$1)),
        ],
        onChanged: (i) {
          if (i != null) _scrollTo(_sections[i].$3);
        },
      );
    }
    final nav = Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final (i, item) in _sections.indexed)
          ChoiceChip(
            avatar: Icon(
              item.$2,
              size: 16,
              color: index == i ? Theme.of(context).colorScheme.onPrimary : null,
            ),
            label: Text(item.$1),
            showCheckmark: false,
            selected: index == i,
            visualDensity: VisualDensity.compact,
            onSelected: (_) => _scrollTo(item.$3),
          ),
      ],
    );

    final termInfo = half.isEmpty
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: AppDesign.innerBorderRadius(context),
                ),
                child: Icon(Icons.school_outlined, size: 19, color: scheme.primary),
              ),
              const SizedBox(width: AppDesign.spacingSm + 4),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Semester $half · $years',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${day(config.semesterStart)} – ${day(config.semesterEnd)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppDesign.muted(context),
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

    return TabulrSurface(
      level: TabulrSurfaceLevel.panel,
      padding: const EdgeInsets.symmetric(
        horizontal: AppDesign.spacingMd,
        vertical: AppDesign.spacingSm + 4,
      ),
      child: wide && termInfo != null
          ? Row(
              children: [
                Expanded(child: termInfo),
                const SizedBox(width: AppDesign.spacingMd),
                Flexible(
                  flex: 2,
                  child: Align(alignment: Alignment.centerRight, child: nav),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppDesign.spacingSm + 2,
              children: [if (termInfo != null) termInfo, nav],
            ),
    );
  }

  Widget _registrationSwitches() => ListenableBuilder(
    listenable: RegistrationAccess.instance,
    builder: (context, _) {
      final access = RegistrationAccess.instance;
      return Column(
        spacing: AppDesign.spacingMd,
        children: [
          SwitchSection(
            title: 'Registration mode',
            icon: Icons.fact_check_outlined,
            off: access.registrationOff,
            onText: 'Students can open Registration from the timetable editor.',
            offText: 'Only admins can open Registration. Updaters can still publish.',
            confirmTitle: 'Hide Registration from students?',
            confirmMessage:
                'This closes student checklists and hides shared availability. '
                'Saved marks and backups stay intact. Admins keep access.',
            subject: 'Registration mode is',
            setOff: ConfigService().setRegistrationOff,
          ),
        ],
      );
    },
  );

  Widget _studentFeatures() => AdminSection(
    key: _featuresKey,
    title: 'Student features',
    subtitle: 'Control which tools and queues are open to students',
    child: StudentFeatureSwitches(
      onAvailability: (campus) => Navigator.push(
        context,
        FadeSlidePageRoute<void>(page: AvailabilityWorkspace(initialCampus: campus)),
      ),
      coreAccess: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppDesign.spacingMd,
        children: [_registrationSwitches(), _calendarLinksSection(), _aiAccessSection()],
      ),
    ),
  );

  /// Clean, modular bands: overview & health, data managers, uploads,
  /// semester lifecycle, and student feature controls.
  Widget _layout(bool wide) {
    const gap = AppDesign.spacingMd;
    Widget stack(List<Widget> children) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: children,
        );
    Widget pair(int left, Widget a, int right, Widget b, {bool alignHeight = false}) {
      if (!wide) return stack([a, b]);
      final row = Row(
        crossAxisAlignment:
            alignHeight ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
        spacing: gap,
        children: [Expanded(flex: left, child: a), Expanded(flex: right, child: b)],
      );
      return alignHeight ? IntrinsicHeight(child: row) : row;
    }

    final groups = _manageGroups();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          key: _overviewKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const UpstreamNoticesPanel(),
            AdminTodoPanel(freshness: _freshness, onOpen: _openTodo),
            const SizedBox(height: gap),
            DataFreshnessPanel(rows: _freshness, onOpen: _open),
          ],
        ),
        AdminGroupTitle(
          'Manage data',
          key: _manageKey,
          icon: Icons.dataset_outlined,
          subtitle: 'Catalog, degree rules, term schedules, and student queues',
        ),
        stack([
          pair(1, groups[0], 1, groups[1], alignHeight: true),
          pair(1, groups[2], 1, groups[3], alignHeight: true),
        ]),
        AdminGroupTitle(
          'Uploads',
          key: _uploadsKey,
          icon: Icons.cloud_upload_outlined,
          subtitle: 'Parse and publish official PDFs and faculty rosters',
        ),
        pair(
          3,
          TimetableUploadSection(key: TutorialKeys.adminTimetableUpload),
          2,
          stack([
            ExamUploadSection(key: TutorialKeys.adminExamUpload, campus: _examCampus),
            ProfessorsSection(key: _profsKey, campus: _profsCampus),
          ]),
        ),
        AdminGroupTitle(
          'Semester & archive',
          key: _semesterKey,
          icon: Icons.calendar_today_outlined,
          subtitle: 'Set active term dates and roll over completed semesters',
        ),
        pair(
          1,
          SemesterDatesSection(key: _datesKey, config: _config),
          1,
          ArchiveSection(key: _archiveKey, config: _config),
        ),
        const SizedBox(height: gap),
        _studentFeatures(),
      ],
    );
  }
}
