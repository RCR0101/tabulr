import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/data/device_preferences.dart';
import '../constants/app_constants.dart';
import '../constants/course_nicknames.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../models/elective_pool.dart';
import '../services/core/week_options.dart';
import '../screens/timetable_comparison_screen.dart';
import '../screens/electives_screen.dart' deferred as electives;
import '../screens/minors_screen.dart' deferred as minors;
import '../screens/person_screen.dart';
import '../utils/datetime_utils.dart';
import '../utils/course_search.dart' show courseMatches;
import 'timetable_stats_panel.dart';
import 'week_print.dart';
import '../screens/course_screen.dart';
import '../services/data/auth_service.dart';
import '../services/data/courses_master_service.dart';
import '../services/data/course_data_service.dart';
import '../services/data/profile_service.dart';
import '../models/faq_content.dart';
import '../models/timetable_selection_link.dart';
import '../screens/faq_screen.dart' deferred as faq_screen;
import '../screens/guide_screen.dart';
import '../services/data/admin_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/config_service.dart';
import '../services/data/minor_service.dart';
import '../services/data/professor_service.dart';
import '../services/ui/theme_service.dart';
import '../services/ui/theme_preferences_controller.dart';
import '../models/user_settings.dart' as user_settings;
import '../utils/design_constants.dart';
import '../utils/platform_shortcuts.dart';
import '../utils/guide_content.dart';
import '../utils/page_transitions.dart';
import 'admin/admin_palette_entries.dart';
import 'app_destinations.dart';
import 'course_exam_actions.dart';
import 'app_shell.dart';
import 'app_tools.dart';
import 'app_workspaces.dart';
import 'common/app_menu_choice.dart';
import 'common/app_dialog.dart';
import 'common/deferred_screen.dart';
import 'common/tabulr_mark.dart';
import 'connect_ai_dialog.dart';
import 'take_lite.dart';
part 'palette_search.dart';
part 'palette_actions.dart';
part 'palette_planning.dart';
part 'palette_schedule.dart';
part 'palette_entries.dart';
part 'palette_results.dart';

class CommandPalette extends StatefulWidget {
  final void Function(DrawerScreen screen) onNavigate;
  final DrawerScreen? currentScreen;
  final List<CommandPaletteEntry> contextEntries;
  final VoidCallback? onToggleTheme;
  final VoidCallback? onSignOut;
  final VoidCallback? onReplayTour;

  /// Passed to the elective browsers so they can add straight to the timetable
  /// being edited. Null everywhere except the editor, where it's read-only.
  final TimetableSelectionLink? selectionLink;
  final Timetable? activePlan;
  final void Function(RepairTarget, String query)? onRepair;

  /// Opens what fits a free hour of [activePlan].
  final ValueChanged<WeekHour>? onFreeHour;
  final String initialQuery;

  const CommandPalette({
    super.key,
    required this.onNavigate,
    required this.currentScreen,
    this.contextEntries = const [],
    this.onToggleTheme,
    this.onSignOut,
    this.onReplayTour,
    this.selectionLink,
    this.activePlan,
    this.onRepair,
    this.onFreeHour,
    this.initialQuery = '',
  });

  static Future<void> show(
    BuildContext context, {
    required void Function(DrawerScreen screen) onNavigate,
    required DrawerScreen? currentScreen,
    List<CommandPaletteEntry> contextEntries = const [],
    VoidCallback? onToggleTheme,
    VoidCallback? onSignOut,
    VoidCallback? onReplayTour,
    TimetableSelectionLink? selectionLink,
    Timetable? activePlan,
    void Function(RepairTarget, String query)? onRepair,
    ValueChanged<WeekHour>? onFreeHour,
    String initialQuery = '',
  }) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close command palette',
      barrierColor: Colors.black.withValues(alpha: 0.48),
      transitionDuration:
          reduceMotion ? Duration.zero : AppDesign.animDurationNormal,
      pageBuilder:
          (_, __, ___) => RepaintBoundary(
            key: const ValueKey('command-palette-route-boundary'),
            child: CommandPalette(
              onNavigate: onNavigate,
              currentScreen: currentScreen,
              contextEntries: contextEntries,
              onToggleTheme: onToggleTheme,
              onSignOut: onSignOut,
              onReplayTour: onReplayTour,
              selectionLink: selectionLink,
              activePlan: activePlan,
              onRepair: onRepair,
              onFreeHour: onFreeHour,
              initialQuery: initialQuery,
            ),
          ),
      transitionBuilder: (_, animation, __, child) {
        final eased = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: eased,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, -0.025),
              end: Offset.zero,
            ).animate(eased),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.975, end: 1).animate(eased),
              alignment: Alignment.topCenter,
              child: child,
            ),
          ),
        );
      },
    );
  }

  @override
  State<CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<CommandPalette> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _scrollController = ScrollController();
  final _selectedIndexNotifier = ValueNotifier<int>(0);
  bool _selectionMoved = false;
  int get _selectedIndex => _selectedIndexNotifier.value;
  set _selectedIndex(int v) => _selectedIndexNotifier.value = v;
  PaletteScope _scope = PaletteScope.all;
  List<CommandPaletteEntry> _filtered = [];
  List<String> _viewedIds = const [], _recentIds = const [];
  late List<CommandPaletteEntry> _allEntries;

  @override
  void initState() {
    super.initState();
    final recents = CommandPaletteActions.restoreRecents();
    _allEntries = _buildEntries();
    _filtered = _allEntries;
    if (widget.initialQuery.isNotEmpty) {
      _controller.value = TextEditingValue(
        text: widget.initialQuery,
        selection: TextSelection.collapsed(offset: widget.initialQuery.length),
      );
    }
    _applyFilter(_controller.text);
    _focusNode.addListener(_onFocusChanged);
    recents.then((_) {
      if (!mounted) return;
      _allEntries = _buildEntries();
      final untouched =
          _controller.text.isEmpty &&
          _selectedIndex == 0 &&
          (!_scrollController.hasClients || _scrollController.offset == 0);
      if (untouched) {
        _applyFilter(_controller.text);
      } else {
        // Keep the user's active search query, selection, and scroll position.
        setState(() {});
      }
    });
    // Lazily warm courses_master so course search works even on first load
    // from Home/Degree Audit without visiting Catalog first.
    _warmCourseCatalog();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  final _requested = <String>{};
  final _loading = <String>{};
  final _failed = <String>{};

  void _warmCourseCatalog() {
    if (!CoursesMasterService().isLoaded) _loadIndex('courses');
  }

  Future<void> _loadIndex(String key) async {
    if (!_requested.add(key)) return;
    _loading.add(key);
    try {
      switch (key) {
        case 'courses':
          await CoursesMasterService().loadForCampus();
        case 'faculty':
          await ProfessorService().loadProfessors();
          if (ProfessorService().error != null) _failed.add(key);
        case 'minors':
          await MinorService().getMinors();
          if (!MinorService().isLoaded) _failed.add(key);
      }
    } catch (_) {
      _failed.add(key);
    } finally {
      _loading.remove(key);
      if (mounted) {
        _allEntries = _buildEntries();
        _applyFilter(_controller.text, preserve: true);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _scrollController.dispose();
    _selectedIndexNotifier.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  static String _firstSentence(String text) {
    final stop = text.indexOf('. ');
    return stop < 0 ? text : text.substring(0, stop + 1);
  }

  List<CommandPaletteEntry> _buildEntries() {
    final entries = <CommandPaletteEntry>[];
    final auth = widget.onSignOut == null ? null : AuthService();
    final nav = Navigator.of(context);

    // All non-recent entries first (we'll inject recents at the end)
    final nonRecentEntries = <CommandPaletteEntry>[];

    if (widget.activePlan case final plan?) {
      nonRecentEntries.add(
        CommandPaletteEntry(
          id: 'active/${plan.id}',
          label: plan.name.isEmpty ? 'Current timetable' : plan.name,
          subtitle: 'Current week · View timetable stats',
          icon: Icons.calendar_view_week,
          preview: plan.selectedSections,
          category: CommandCategory.plan,
          onSelect:
              () => showTimetableStats(
                nav.context,
                timetable: () => plan,
                canSwitch: false,
              ),
        ),
      );
    }
    // Context-specific actions for the active tool or screen (shown first).
    if (widget.contextEntries.isNotEmpty) {
      nonRecentEntries.addAll(widget.contextEntries);
    } else if (AppShell.currentTool != null &&
        CommandPaletteActions.entriesForTool(
          AppShell.currentTool!,
        ).isNotEmpty) {
      nonRecentEntries.addAll(
        CommandPaletteActions.entriesForTool(AppShell.currentTool!),
      );
    } else if (widget.currentScreen != null) {
      nonRecentEntries.addAll(
        CommandPaletteActions.entriesFor(widget.currentScreen!),
      );
    }

    // Every shell destination, from the registry. A tool that is also a
    // destination wins when a timetable is open, since pushing it keeps the
    // editor underneath.
    final linkedScreens =
        widget.selectionLink == null
            ? const <DrawerScreen>{}
            : {
              for (final info in AppTools.all)
                if (info.screen != null) info.screen!,
            };

    String purpose(String? workspace, String label, String detail) {
      if (workspace == null || workspace == label) return detail;
      return '$workspace · $detail';
    }

    nonRecentEntries.addAll([
      for (final destination in AppDestinations.visible)
        if (!linkedScreens.contains(destination.screen))
          CommandPaletteEntry(
            label: destination.label,
            subtitle: purpose(
              AppWorkspaces.forScreen(destination.screen).label,
              destination.label,
              switch (destination.screen) {
                DrawerScreen.timetables => 'Build and manage plans',
                DrawerScreen.calendar => 'Classes, exams and events',
                DrawerScreen.freeSlotFinder => 'Find shared free time',
                DrawerScreen.cgpaCalculator => 'Plan your CGPA',
                DrawerScreen.examSeating => 'Find exam rooms',
                DrawerScreen.acadDrives => 'Course materials',
                DrawerScreen.profChambers => 'Contacts and courses',
                DrawerScreen.announcements => 'Class updates',
                DrawerScreen.minors => 'Track minor progress',
                DrawerScreen.faq => 'Academic rules',
                DrawerScreen.bugReport => 'File and track reports',
                DrawerScreen.admin => 'Manage Tabulr',
              },
            ),
            keywords: [
              AppWorkspaces.contextForScreen(destination.screen),
              destination.description,
            ],
            icon: destination.icon,
            category: CommandCategory.navigation,
            onSelect: () => widget.onNavigate(destination.screen),
          ),
    ]);

    nonRecentEntries.addAll([
      for (final info in AppTools.all)
        if ((info.screen == null || widget.selectionLink != null) &&
            info.isReachable)
          CommandPaletteEntry(
            label: info.label,
            subtitle: purpose(
              AppWorkspaces.forTool(info.tool)?.label,
              info.label,
              switch (info.tool) {
                AppTool.semesterPlan => 'Plan credits and prerequisites',
                AppTool.serviceStatus => 'Check access and updates',
                AppTool.sampleTimetables => 'Browse sample plans',
                AppTool.trimTimetable => 'Choose courses to drop',
                AppTool.courseGuide => 'Courses by semester',
                AppTool.courseCatalog => 'Offerings and sections',
                AppTool.degreeAudit => 'Check remaining courses',
                AppTool.electives => 'Explore electives',
                AppTool.minors => 'Track minor progress',
                AppTool.profChambers => 'Contacts and courses',
                AppTool.compareTimetables => 'Compare plans',
                AppTool.credits => 'The team behind Tabulr',
                AppTool.guide => 'Help and shortcuts',
                AppTool.profile => 'ID, branch and semester',
              },
            ),
            keywords: [
              if (AppWorkspaces.contextForTool(info.tool) case final name?)
                name,
              info.description,
            ],
            icon: info.icon,
            category: CommandCategory.navigation,
            onSelect: () => info.pushOn(nav, widget.selectionLink),
          ),
    ]);

    // Global actions
    if (widget.onReplayTour != null) {
      nonRecentEntries.add(
        CommandPaletteEntry(
          label: 'Show me around',
          subtitle: 'Take the tour of this page again',
          icon: Icons.explore_outlined,
          category: CommandCategory.action,
          onSelect: widget.onReplayTour!,
        ),
      );
    }

    if (widget.onToggleTheme != null) {
      nonRecentEntries.add(
        CommandPaletteEntry(
          label: 'Change theme',
          subtitle: 'Open the theme picker',
          icon: Icons.brightness_6,
          category: CommandCategory.action,
          onSelect: widget.onToggleTheme!,
        ),
      );
    }

    // Direct theme + mode switches — type "drac", "light", etc. to apply
    // instantly without opening the picker dialog.
    final themeService = ThemeService();
    final themePreferences = ThemePreferencesController();
    for (final item in themeService.savedThemes) {
      nonRecentEntries.add(
        CommandPaletteEntry(
          id: 'custom-theme/${item.id}',
          label: 'Theme: ${item.name}',
          subtitle:
              themeService.activeCustom?.id == item.id
                  ? 'Current theme'
                  : 'Custom theme',
          icon: AppTheme.custom.icon,
          category: CommandCategory.action,
          onSelect: () => themePreferences.applyCustom(item),
        ),
      );
    }
    for (final theme in themeService.presets) {
      nonRecentEntries.add(
        CommandPaletteEntry(
          label: 'Theme: ${theme.displayName}',
          subtitle:
              theme == themeService.currentTheme
                  ? 'Current theme'
                  : 'Apply this theme',
          icon: theme.icon,
          category: CommandCategory.action,
          onSelect: () => themePreferences.setTheme(theme),
        ),
      );
    }
    nonRecentEntries.addAll([
      CommandPaletteEntry(
        label: 'Dark mode',
        subtitle: 'Always use the dark palette',
        icon: Icons.dark_mode,
        category: CommandCategory.action,
        onSelect:
            () =>
                themePreferences.setThemeMode(user_settings.AppThemeMode.dark),
      ),
      CommandPaletteEntry(
        label: 'Light mode',
        subtitle: 'Always use the light palette',
        icon: Icons.light_mode,
        category: CommandCategory.action,
        onSelect:
            () =>
                themePreferences.setThemeMode(user_settings.AppThemeMode.light),
      ),
      CommandPaletteEntry(
        label: 'System theme mode',
        subtitle: 'Match your device setting',
        icon: Icons.brightness_auto,
        category: CommandCategory.action,
        onSelect:
            () => themePreferences.setThemeMode(
              user_settings.AppThemeMode.system,
            ),
      ),
    ]);

    if (widget.onSignOut != null && (auth?.isAuthenticated ?? false)) {
      nonRecentEntries.add(
        CommandPaletteEntry(
          label: 'Sign out',
          icon: Icons.logout,
          category: CommandCategory.action,
          onSelect: widget.onSignOut!,
        ),
      );
    }

    // Instant campus switching right from the palette. Not over an open
    // timetable: that switch clears it, and only the editor's own campus menu
    // asks first.
    for (final campus
        in widget.contextEntries.isEmpty ? Campus.values : const <Campus>[]) {
      final current = CampusService.currentCampus == campus;
      nonRecentEntries.add(
        CommandPaletteEntry(
          label: 'Campus: ${campus.displayName}',
          subtitle: current ? 'Current campus' : 'Switch active campus',
          icon: Icons.location_city_outlined,
          category: CommandCategory.action,
          keywords: ['campus', campus.code, campus.displayName],
          onSelect: () {
            if (!current) CampusService.setCampus(campus);
          },
        ),
      );
    }

    // All 12 admin sub-screens (deferred-loaded, admin-only).
    try {
      if (AdminService().isAdmin) {
        nonRecentEntries.addAll(buildAdminPaletteEntries(nav));
      }
    } catch (_) {
      // Firebase/services unavailable in isolated widget tests.
    }

    // Session-cached professors (chamber lookup without leaving the page).
    try {
      if (AppDestinations.of(DrawerScreen.profChambers).isVisible) {
        for (final prof in ProfessorService().cachedProfessors) {
          final occupied = prof.isCurrentlyOccupied();
          final chamber =
              prof.chamber.isNotEmpty ? prof.chamber : 'Chamber unlisted';
          nonRecentEntries.add(
            CommandPaletteEntry(
              id: 'person/${prof.id}',
              label: prof.name,
              subtitle: '$chamber${occupied ? ' · In class now' : ''}',
              icon: Icons.person_search_outlined,
              category: CommandCategory.professor,
              keywords: [
                prof.name,
                chamber,
                if (prof.email != null) prof.email!,
                'prof',
                'chamber',
              ],
              onSelect:
                  () => nav.push(
                    FadeSlidePageRoute<void>(
                      page: PersonScreen(
                        name: prof.name,
                        selectionLink: widget.selectionLink,
                      ),
                    ),
                  ),
            ),
          );
        }
      }
    } catch (_) {
      // Firebase/services unavailable in isolated widget tests.
    }

    // Session-cached minor programmes.
    try {
      if (AppDestinations.of(DrawerScreen.minors).isVisible) {
        for (final minor in MinorService().cached) {
          final req = [
            if (minor.minCourses != null) '${minor.minCourses} courses',
            if (minor.minUnits != null) '${minor.minUnits} units',
          ].join(' · ');
          nonRecentEntries.add(
            CommandPaletteEntry(
              id: 'minor/${minor.id}',
              label: 'Minor: ${minor.name}',
              subtitle: req.isNotEmpty ? req : 'View minor curriculum',
              icon: Icons.workspace_premium_outlined,
              category: CommandCategory.minor,
              keywords: [
                'minor',
                minor.name,
                for (final g in minor.groups)
                  for (final c in g.courses) ...c.codes,
              ],
              onSelect:
                  () => nav.push(
                    FadeSlidePageRoute<void>(
                      page: DeferredScreen(
                        load: minors.loadLibrary,
                        builder:
                            () => minors.MinorsScreen(
                              initialMinorId: minor.id,
                              selectionLink: widget.selectionLink,
                            ),
                      ),
                    ),
                  ),
            ),
          );
        }
      }
    } catch (_) {
      // Firebase/services unavailable in isolated widget tests.
    }

    // Connect AI (MCP) when available for this account.
    try {
      if (ConnectAi.isFor(
        auth?.bitsDocId,
        off: ConfigService().mcpOff,
        admin: AdminService().isAdmin,
      )) {
        nonRecentEntries.add(
          CommandPaletteEntry(
            label: 'Connect AI Assistant',
            subtitle: 'Link Claude, ChatGPT, Gemini CLI, Cursor or VS Code',
            icon: Icons.smart_toy_outlined,
            category: CommandCategory.action,
            keywords: const [
              'ai',
              'mcp',
              'claude',
              'chatgpt',
              'gemini',
              'cursor',
            ],
            onSelect: () => ConnectAi.show(nav.context),
          ),
        );
      }
    } catch (_) {
      // Firebase/services unavailable in isolated widget tests.
    }

    nonRecentEntries.addAll([
      for (final plan in CommandPaletteActions.savedTimetables)
        CommandPaletteEntry(
          id: 'plan/${plan.id}',
          preview: plan.timetable?.selectedSections,
          label: 'Open ${plan.name}',
          subtitle: plan.subtitle,
          icon: Icons.view_week_outlined,
          category: CommandCategory.plan,
          keywords: [plan.name, 'timetable', 'plan', 'schedule'],
          onSelect: () => plan.onOpen(nav),
        ),
    ]);

    nonRecentEntries.addAll([
      for (final topic in guideTopics)
        CommandPaletteEntry(
          label: topic.title,
          subtitle: _firstSentence(topic.lead),
          icon: topic.icon,
          category: CommandCategory.guide,
          keywords: topic.keywords,
          onSelect:
              () => nav.push(
                FadeSlidePageRoute<void>(
                  page: GuideScreen(initialAnchor: topic.anchor),
                ),
              ),
        ),
    ]);

    // Index Academic FAQ entries under Guides so '?' searches both guides & FAQs.
    nonRecentEntries.addAll([
      for (final category in faqCategories)
        for (final faq in category.entries)
          CommandPaletteEntry(
            label: faq.question,
            subtitle: '${category.title}: ${_firstSentence(faq.answer)}',
            icon: Icons.quiz_outlined,
            category: CommandCategory.guide,
            keywords: ['faq', category.title, ...faq.keywords],
            onSelect:
                () => nav.push(
                  FadeSlidePageRoute<void>(
                    page: DeferredScreen(
                      load: faq_screen.loadLibrary,
                      builder:
                          () => faq_screen.FaqScreen(
                            initialCategory: category.title,
                            initialQuery: faq.question,
                          ),
                    ),
                  ),
                ),
          ),
    ]);

    final byId = {for (final e in nonRecentEntries) e.identity: e};
    final saved = CommandPaletteActions._saved;
    if (CoursesMasterService().isLoaded) {
      for (final id in saved.where((id) => id.startsWith('course/'))) {
        final parts = id.split('/');
        if (parts.length < 3) continue;
        final term = switch (parts.last) {
          'requirements' => ' prereq',
          'papers' => ' pyq',
          'notes' => ' notes',
          _ => '',
        };
        final matches = _matchingCourseEntries(
          "${parts.sublist(1, parts.length - 1).join('/')}$term",
          PaletteScope.all,
        );
        final entry = matches.where((e) => e.identity == id).firstOrNull;
        if (entry != null) byId[id] = entry;
      }
    }
    for (final id in saved) {
      final entry = byId.remove(id);
      if (entry != null) entries.add(entry);
    }
    entries.addAll(nonRecentEntries.where((e) => byId.containsKey(e.identity)));
    return entries;
  }

  CommandCategory _group(CommandPaletteEntry entry) {
    if (_controller.text.trim().isNotEmpty || _scope != PaletteScope.all) {
      return entry.category;
    }
    if (CommandPaletteActions._pins.contains(entry.identity)) {
      return CommandCategory.pinned;
    }
    if (_viewedIds.contains(entry.identity)) return CommandCategory.viewed;
    if (_recentIds.contains(entry.identity)) return CommandCategory.recent;
    return entry.category;
  }

  void _filter(String query) {
    final text = query.trim().toLowerCase();
    if (isSignedIn()) {
      final named =
          text.startsWith('@') ||
          _effectiveScope == PaletteScope.plansAndCourses;
      if ((named || RegExp(r'^(prof |faculty |chamber )').hasMatch(text)) &&
          AppDestinations.of(DrawerScreen.profChambers).isVisible) {
        _loadIndex('faculty');
      }
      if ((named || text.startsWith('minor ')) &&
          AppDestinations.of(DrawerScreen.minors).isVisible) {
        _loadIndex('minors');
      }
    }
    _applyFilter(query);
    // A teacher's name, perhaps: nothing else has it.
    if (_filtered.isEmpty &&
        isSignedIn() &&
        _effectiveScope == PaletteScope.all &&
        RegExp(r'^[a-z. ]{4,}$').hasMatch(text) &&
        AppDestinations.of(DrawerScreen.profChambers).isVisible) {
      _loadIndex('faculty');
    }
  }

  PaletteScope get _effectiveScope {
    final q = _controller.text.trimLeft();
    for (final s in PaletteScope.values) {
      if (s.prefix != null && q.startsWith(s.prefix!)) return s;
    }
    return _scope;
  }

  void _setScope(PaletteScope scope) {
    _scope = scope;
    final clean = _controller.text.replaceFirst(RegExp(r'^\s*[>@?]\s*'), '');
    _controller.value = TextEditingValue(
      text: clean,
      selection: TextSelection.collapsed(offset: clean.length),
    );
    _filter(clean);
    _focusNode.requestFocus();
  }

  void _applyFilter(String rawQuery, {bool preserve = false}) {
    // New results read from the top, wherever the last ones were scrolled to.
    if (!preserve) _selectionMoved = false;
    final selected =
        preserve && _selectionMoved && _filtered.isNotEmpty
            ? _filtered[_selectedIndex].identity
            : null;
    if (!preserve && _scrollController.hasClients) _scrollController.jumpTo(0);
    final effectiveScope = _effectiveScope;
    final query = rawQuery.trim().replaceFirst(RegExp(r'^[>@?]\s*'), '');

    if (effectiveScope == PaletteScope.all &&
        const {'/', 'examples', 'commands'}.contains(query.toLowerCase())) {
      setState(() {
        _filtered = _examples();
        _selectedIndex = 0;
      });
      return;
    }

    final scopedEntries =
        _allEntries.where((e) => _matchesScope(e, effectiveScope)).toList();

    final saved = CommandPaletteActions._saved;
    _viewedIds = CommandPaletteActions.recentCourses;
    _recentIds = CommandPaletteActions.recentIds;

    final courseEntries = _matchingCourseEntries(query, effectiveScope);
    final dynamicIds = courseEntries.map((e) => e.identity).toSet();
    final combinedCandidates = [
      for (final entry in scopedEntries)
        if (!dynamicIds.contains(entry.identity) &&
            (entry.category != CommandCategory.course || query.isEmpty) &&
            (query.isNotEmpty ||
                effectiveScope != PaletteScope.all ||
                saved.contains(entry.identity) ||
                const {
                  CommandCategory.context,
                  CommandCategory.navigation,
                  CommandCategory.plan,
                }.contains(entry.category)))
          entry,
      ...courseEntries,
      if (query.isNotEmpty && effectiveScope != PaletteScope.guides)
        ..._planningEntries(query.toLowerCase(), Navigator.of(context), widget),
    ];

    if (query.isEmpty) {
      setState(() {
        _filtered = combinedCandidates;
        _selectedIndex = math.max(
          0,
          _filtered.indexWhere((e) => e.identity == selected),
        );
      });
      return;
    }

    final q = query.toLowerCase();
    final scored = <(CommandPaletteEntry, double)>[];

    for (final entry in combinedCandidates) {
      final score = entry.score ?? _fuzzyScore(entry, q);
      if (score > 0) scored.add((entry, score));
    }

    scored.sort((a, b) {
      final rank = b.$2.compareTo(a.$2);
      return rank != 0 ? rank : a.$1.identity.compareTo(b.$1.identity);
    });

    setState(() {
      _filtered = scored.map((e) => e.$1).toList();
      _selectedIndex = math.max(
        0,
        _filtered.indexWhere((e) => e.identity == selected),
      );
    });
  }

  void _selectCurrent() {
    if (_filtered.isEmpty) return;
    final entry = _filtered[_selectedIndex];
    if (entry.category == CommandCategory.example) {
      entry.onSelect();
      return;
    }
    // Ephemeral answers and repair actions depend on the current revision.
    if (entry.identity.startsWith('course/') ||
        _allEntries.any((e) => e.identity == entry.identity)) {
      CommandPaletteActions.recordUsage(entry);
    }
    Navigator.of(context).pop();
    entry.onSelect();
  }

  /// [animate] is off while a key is held: each repeat would restart the glide
  /// before it finished.
  void _moveSelection(int delta, {required bool animate}) {
    if (_filtered.isEmpty) return;
    final next = (_selectedIndex + delta).clamp(0, _filtered.length - 1);
    if (next == _selectedIndex) return;
    _selectionMoved = true;
    _selectedIndex = next;
    _ensureVisible(animate: animate);
  }

  /// Whether row [index] opens a category. Read off the list, so heights don't
  /// depend on scroll direction.
  bool _startsCategory(int index) =>
      _controller.text.trim().isEmpty &&
      _scope == PaletteScope.all &&
      (index == 0 || _group(_filtered[index - 1]) != _group(_filtered[index]));

  static const double _listPadding = 4;

  double _headerExtent(int index) =>
      !_startsCategory(index)
          ? 0
          : (index == 0 ? 14 : 24) + MediaQuery.textScalerOf(context).scale(18);

  /// Known up front, so the scroll position and the scrollbar are exact instead
  /// of estimated from whichever rows happen to be built.
  bool _wrapPreview(CommandPaletteEntry entry) =>
      entry.preview != null &&
      MediaQuery.sizeOf(context).width <
          (entry.identity.startsWith('schedule/') ? 600 : 380) *
              MediaQuery.textScalerOf(context).scale(1);

  bool _wrapNavigation(CommandPaletteEntry entry) =>
      entry.category == CommandCategory.navigation &&
      MediaQuery.sizeOf(context).width <
          620 * MediaQuery.textScalerOf(context).scale(1);

  double _rowExtent(int index) =>
      _headerExtent(index) +
      24 +
      (_wrapPreview(_filtered[index])
          ? MediaQuery.textScalerOf(context).scale(40)
          : _wrapNavigation(_filtered[index])
          ? MediaQuery.textScalerOf(context).scale(18)
          : 0) +
      math.max(38, MediaQuery.textScalerOf(context).scale(38));

  void _ensureVisible({required bool animate}) {
    if (!_scrollController.hasClients) return;
    var top = _listPadding;
    for (var i = 0; i < _selectedIndex; i++) {
      top += _rowExtent(i);
    }
    final bottom = top + _rowExtent(_selectedIndex);
    final position = _scrollController.position;
    final target =
        top < position.pixels + _listPadding
            ? (_selectedIndex == 0 ? 0.0 : top - _listPadding)
            : bottom >
                position.pixels + position.viewportDimension - _listPadding
            ? bottom + _listPadding - position.viewportDimension
            : null;
    if (target == null) return;
    final to = target.clamp(0.0, position.maxScrollExtent);
    if (animate && !MediaQuery.disableAnimationsOf(context)) {
      _scrollController.animateTo(
        to,
        duration: AppDesign.animDurationFast,
        curve: AppDesign.animCurve,
      );
    } else {
      _scrollController.jumpTo(to);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final screenSize = MediaQuery.sizeOf(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
    final compact = screenSize.width < 600;
    final maxHeight = math.min(
      screenSize.height * (compact ? 0.86 : 0.74),
      compact ? 720.0 : 620.0,
    );
    final radius = BorderRadius.circular(compact ? 20 : 26);

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
          _moveSelection(1, animate: event is KeyDownEvent);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
          _moveSelection(-1, animate: event is KeyDownEvent);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.enter) {
          _selectCurrent();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.tab) {
          final values = PaletteScope.values;
          final shift = HardwareKeyboard.instance.isShiftPressed;
          final nextIdx =
              (values.indexOf(_effectiveScope) +
                  (shift ? -1 : 1) +
                  values.length) %
              values.length;
          _setScope(values[nextIdx]);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.escape) {
          Navigator.of(context).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: AnimatedPadding(
        duration:
            disableAnimations ? Duration.zero : AppDesign.animDurationNormal,
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.fromLTRB(
          compact ? 12 : 24,
          math.max(
            compact ? 16 : 24,
            (screenSize.height - viewInsetsBottom - maxHeight) / 2,
          ),
          compact ? 12 : 24,
          math.max(compact ? 16 : 24, viewInsetsBottom + 12),
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: Material(
            color: Colors.transparent,
            child: ClipRRect(
              borderRadius: radius,
              child: Container(
                key: const ValueKey('command-palette-surface'),
                width: math.min(700, screenSize.width - (compact ? 24 : 48)),
                constraints: BoxConstraints(maxHeight: maxHeight),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.025),
                    scheme.surface,
                  ),
                  borderRadius: radius,
                  border: Border.all(
                    color: scheme.primary.withValues(alpha: 0.16),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.22),
                      blurRadius: 24,
                      spreadRadius: -2,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildHeader(scheme, compact),
                    _buildSearchField(scheme),
                    if (!compact) _buildScopeChips(scheme),
                    const SizedBox(height: 6),
                    // Anchor the query while the list shrinks to a single answer.
                    Flexible(child: _buildResults(scheme)),
                    if (!compact) _buildFooter(scheme),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ColorScheme scheme, bool compact) => Padding(
    padding: EdgeInsets.fromLTRB(18, compact ? 4 : 16, 14, compact ? 2 : 10),
    child: Row(
      children: [
        const TabulrMark(height: 21),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            widget.activePlan?.name ?? 'Search Tabulr',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        if (!compact)
          IconButton(
            tooltip: 'Keyboard shortcuts',
            icon: const Icon(Icons.keyboard_outlined),
            onPressed: () => CommandPaletteActions.shortcuts(context),
          ),
        if (compact)
          PopupMenuButton<PaletteScope>(
            clipBehavior: Clip.antiAlias,
            tooltip: 'Search scope',
            borderRadius: AppDesign.buttonBorderRadius(context),
            position: PopupMenuPosition.under,
            menuPadding: const EdgeInsets.symmetric(vertical: 4),
            onSelected: _setScope,
            itemBuilder:
                (_) => [
                  for (final scope in PaletteScope.values)
                    AppMenuChoice(
                      value: scope,
                      label: scope.label,
                      selected: scope == _effectiveScope,
                    ),
                ],
            child: SizedBox(
              height: 46,
              child: Row(
                children: [
                  Text(
                    _effectiveScope == PaletteScope.plansAndCourses
                        ? 'Lookup'
                        : _effectiveScope.label,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const Icon(Icons.expand_more, size: 18),
                ],
              ),
            ),
          ),
        if (compact)
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.maybePop(context),
          )
        else
          _keycap(scheme, _paletteShortcut),
      ],
    ),
  );

  String get _paletteShortcut => PlatformShortcuts.commandPalette(context);
  Widget _buildSearchField(ColorScheme scheme) {
    final focused = _focusNode.hasFocus;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: AnimatedContainer(
        duration:
            MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : AppDesign.animDurationFast,
        curve: Curves.easeOutCubic,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: AppDesign.cardBorderRadius(context),
          border: Border.all(
            color:
                focused
                    ? scheme.primary.withValues(alpha: 0.72)
                    : scheme.outline.withValues(alpha: 0.16),
            width: focused ? 1.5 : 1,
          ),
          boxShadow:
              focused
                  ? [
                    BoxShadow(
                      color: scheme.primary.withValues(alpha: 0.08),
                      blurRadius: 14,
                    ),
                  ]
                  : const [],
        ),
        child: TextField(
          controller: _controller,
          focusNode: _focusNode,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500),
          decoration: InputDecoration(
            filled: false,
            fillColor: Colors.transparent,
            hoverColor: Colors.transparent,
            hintText:
                widget.activePlan == null
                    ? 'Find a course or action'
                    : MediaQuery.sizeOf(context).width <
                        320 * MediaQuery.textScalerOf(context).scale(1)
                    ? 'free thu 2pm'
                    : 'Try “free thu 2pm”',
            hintStyle: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: scheme.onSurfaceVariant.withValues(alpha: 0.62),
              fontWeight: FontWeight.w400,
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              color: focused ? scheme.primary : scheme.onSurfaceVariant,
            ),
            suffixIcon:
                _controller.text.isEmpty
                    ? null
                    : IconButton(
                      onPressed: () {
                        _controller.clear();
                        _filter('');
                        _focusNode.requestFocus();
                      },
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close_rounded, size: 19),
                    ),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 15,
            ),
          ),
          onChanged: _filter,
          onSubmitted: (_) => _selectCurrent(),
        ),
      ),
    );
  }

  Widget _buildScopeChips(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final scope in PaletteScope.values) ...[
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(
                    scope.prefix == null
                        ? scope.label
                        : '${scope.label} ${scope.prefix}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  selected: _effectiveScope == scope,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => _setScope(scope),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _retryIndex(String index) {
    setState(() {
      _requested.remove(index);
      _failed.remove(index);
    });
    _loadIndex(index);
  }

  Widget _buildFooter(ColorScheme scheme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow.withValues(alpha: 0.72),
            border: Border(
              top: BorderSide(color: scheme.outline.withValues(alpha: 0.1)),
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact =
                  constraints.maxWidth <
                  MediaQuery.textScalerOf(context).scale(530);
              return Row(
                children: [
                  Text(
                    '${_filtered.length} result${_filtered.length == 1 ? '' : 's'}',
                    style: AppDesign.tabular(
                      Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ) ??
                          const TextStyle(),
                    ),
                  ),
                  const Spacer(),
                  if (!compact) ...[
                    _footerHint(scheme, PlatformShortcuts.arrows, 'navigate'),
                    const SizedBox(width: 12),
                    _footerHint(scheme, 'Tab', 'scope'),
                    const SizedBox(width: 12),
                  ],
                  _footerHint(
                    scheme,
                    PlatformShortcuts.enter,
                    compact ? null : 'open',
                  ),
                  const SizedBox(width: 12),
                  _footerHint(
                    scheme,
                    PlatformShortcuts.escape,
                    compact ? null : 'close',
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _footerHint(ColorScheme scheme, String key, String? label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _keycap(scheme, key),
        if (label != null) ...[
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }

  Widget _keycap(ColorScheme scheme, String key) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.72),
        borderRadius: AppDesign.innerBorderRadius(context),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.14)),
      ),
      child: Text(
        key,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.15,
        ),
      ),
    );
  }
}
