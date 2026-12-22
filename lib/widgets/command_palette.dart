import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/data/auth_service.dart';
import '../services/data/courses_master_service.dart';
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
import 'app_shell.dart';
import 'app_tools.dart';
import 'app_workspaces.dart';
import 'common/deferred_screen.dart';
import 'connect_ai_dialog.dart';

class CommandPaletteEntry {
  final String label;
  final String? subtitle;
  final IconData icon;
  final CommandCategory category;
  final VoidCallback onSelect;
  final String? shortcut;
  final List<String> keywords;

  const CommandPaletteEntry({
    required this.label,
    this.subtitle,
    required this.icon,
    required this.category,
    required this.onSelect,
    this.shortcut,
    this.keywords = const [],
  });
}

enum CommandCategory {
  recent('Recent', Icons.history),
  context('This Page', Icons.push_pin_outlined),
  plan('Saved Plans', Icons.view_week_outlined),
  course('Courses', Icons.menu_book_outlined),
  professor('Professors', Icons.person_search_outlined),
  minor('Minors', Icons.workspace_premium_outlined),
  navigation('Navigate', Icons.navigation),
  action('Actions', Icons.bolt),
  guide('Guide & FAQ', Icons.auto_stories_outlined);

  final String label;
  final IconData icon;
  const CommandCategory(this.label, this.icon);
}

enum PaletteScope {
  all('All', null),
  actions('Actions', '>'),
  guides('Guides', '?'),
  plansAndCourses('Plans & Courses', '@');

  final String label;
  final String? prefix;
  const PaletteScope(this.label, this.prefix);
}

class SavedTimetablePaletteItem {
  final String id;
  final String name;
  final String subtitle;
  final void Function(NavigatorState navigator) onOpen;

  const SavedTimetablePaletteItem({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.onOpen,
  });
}

/// Screens register their context-specific actions here.
/// Keyed by screen identity so only the active screen's actions show.
class CommandPaletteActions {
  CommandPaletteActions._();

  static final Map<DrawerScreen, List<CommandPaletteEntry> Function()>
  _providers = {};
  static final Map<AppTool, List<CommandPaletteEntry> Function()>
  _toolProviders = {};
  static final List<String> _recentLabels = [];
  static const int _maxRecent = 5;
  static const String _recentStorageKey = 'command_palette_recent_v1';
  static bool _recentsLoaded = false;

  static List<SavedTimetablePaletteItem> _savedTimetables = const [];

  /// Pending search string handed from `⌘K` when opening [AppTool.courseCatalog].
  static String? pendingCourseQuery;

  static String? takePendingCourseQuery() {
    final q = pendingCourseQuery;
    pendingCourseQuery = null;
    return q;
  }

  static void setSavedTimetables(List<SavedTimetablePaletteItem> items) {
    _savedTimetables = List.unmodifiable(items);
  }

  static List<SavedTimetablePaletteItem> get savedTimetables => _savedTimetables;

  static void register(
    DrawerScreen screen,
    List<CommandPaletteEntry> Function() provider,
  ) {
    _providers[screen] = provider;
  }

  static void unregister(DrawerScreen screen) {
    _providers.remove(screen);
  }

  static List<CommandPaletteEntry> entriesFor(DrawerScreen screen) {
    return _providers[screen]?.call() ?? [];
  }

  static void registerTool(
    AppTool tool,
    List<CommandPaletteEntry> Function() provider,
  ) {
    _toolProviders[tool] = provider;
  }

  static void unregisterTool(AppTool tool) {
    _toolProviders.remove(tool);
  }

  static List<CommandPaletteEntry> entriesForTool(AppTool tool) {
    return _toolProviders[tool]?.call() ?? [];
  }

  static Future<void> restoreRecents() async {
    if (_recentsLoaded) return;
    _recentsLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList(_recentStorageKey);
      if (stored != null && _recentLabels.isEmpty) {
        _recentLabels.addAll(stored.take(_maxRecent));
      }
    } catch (_) {
      // Missing plugin or disabled storage in tests: keep in-memory recents.
    }
  }

  static void recordUsage(String label) {
    _recentLabels.remove(label);
    _recentLabels.insert(0, label);
    if (_recentLabels.length > _maxRecent) {
      _recentLabels.removeLast();
    }
    _persistRecents();
  }

  static void _persistRecents() {
    final snapshot = List<String>.of(_recentLabels);
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setStringList(_recentStorageKey, snapshot),
      onError: (_) {},
    );
  }

  @visibleForTesting
  static void resetForTest() {
    _toolProviders.clear();
    _recentLabels.clear();
    _recentsLoaded = false;
    _savedTimetables = const [];
    pendingCourseQuery = null;
  }

  static List<String> get recentLabels => List.unmodifiable(_recentLabels);
}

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

  const CommandPalette({
    super.key,
    required this.onNavigate,
    required this.currentScreen,
    this.contextEntries = const [],
    this.onToggleTheme,
    this.onSignOut,
    this.onReplayTour,
    this.selectionLink,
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
  int get _selectedIndex => _selectedIndexNotifier.value;
  set _selectedIndex(int v) => _selectedIndexNotifier.value = v;
  PaletteScope _scope = PaletteScope.all;
  List<CommandPaletteEntry> _filtered = [];
  late List<CommandPaletteEntry> _allEntries;

  @override
  void initState() {
    super.initState();
    _allEntries = _buildEntries();
    _filtered = _allEntries;
    _focusNode.addListener(_onFocusChanged);
    CommandPaletteActions.restoreRecents().then((_) {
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

  void _warmCourseCatalog() {
    try {
      final master = CoursesMasterService();
      if (master.isLoaded) return;
      master
          .loadForCampus()
          .then((_) {
            if (!mounted) return;
            if (_controller.text.trim().isNotEmpty) {
              _applyFilter(_controller.text);
            }
          })
          .catchError((_) {});
    } catch (_) {
      // Firebase/services unavailable in isolated widget tests.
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

    // Context-specific actions for the active tool or screen (shown first).
    if (widget.contextEntries.isNotEmpty) {
      nonRecentEntries.addAll(widget.contextEntries);
    } else if (AppShell.currentTool != null &&
        CommandPaletteActions.entriesForTool(AppShell.currentTool!).isNotEmpty) {
      nonRecentEntries.addAll(
        CommandPaletteActions.entriesForTool(AppShell.currentTool!),
      );
    } else if (widget.currentScreen != null) {
      nonRecentEntries.addAll(
        CommandPaletteActions.entriesFor(widget.currentScreen!),
      );
    }

    // Every shell destination, straight from the registry. Hand-listing these
    // is what let Minors and Academic FAQ ship to the sidebar and never appear
    // here; now a new DrawerScreen shows up in both or compiles in neither.
    // A tool that is also a shell destination wins when there's a timetable to
    // add to — pushing it keeps the editor underneath, navigating would not.
    final linkedScreens =
        widget.selectionLink == null
            ? const <DrawerScreen>{}
            : {
              for (final info in AppTools.all)
                if (info.screen != null) info.screen!,
            };

    nonRecentEntries.addAll([
      for (final destination in AppDestinations.visible)
        if (!linkedScreens.contains(destination.screen))
          CommandPaletteEntry(
            label: destination.label,
            subtitle:
                '${AppWorkspaces.contextForScreen(destination.screen)}: ${destination.description}',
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
            subtitle: [
              AppWorkspaces.contextForTool(info.tool),
              info.description,
            ].whereType<String>().join(': '),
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
          subtitle: 'Replay the guided tour for this page',
          icon: Icons.explore_outlined,
          category: CommandCategory.action,
          onSelect: widget.onReplayTour!,
        ),
      );
    }

    if (widget.onToggleTheme != null) {
      nonRecentEntries.add(
        CommandPaletteEntry(
          label: 'Change Theme',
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
    for (final theme in AppTheme.values) {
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
        label: 'Dark Mode',
        subtitle: 'Always use the dark palette',
        icon: Icons.dark_mode,
        category: CommandCategory.action,
        onSelect:
            () =>
                themePreferences.setThemeMode(user_settings.AppThemeMode.dark),
      ),
      CommandPaletteEntry(
        label: 'Light Mode',
        subtitle: 'Always use the light palette',
        icon: Icons.light_mode,
        category: CommandCategory.action,
        onSelect:
            () =>
                themePreferences.setThemeMode(user_settings.AppThemeMode.light),
      ),
      CommandPaletteEntry(
        label: 'System Theme Mode',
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
          label: 'Sign Out',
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
      for (final prof in ProfessorService().cachedProfessors) {
        final occupied = prof.isCurrentlyOccupied();
        final chamber = prof.chamber.isNotEmpty ? prof.chamber : 'Chamber unlisted';
        nonRecentEntries.add(
          CommandPaletteEntry(
            label: prof.name,
            subtitle: '$chamber${occupied ? ' · In class now' : ''}',
            icon: Icons.person_search_outlined,
            category: CommandCategory.professor,
            keywords: [prof.name, chamber, if (prof.email != null) prof.email!, 'prof', 'chamber'],
            onSelect: () => widget.onNavigate(DrawerScreen.profChambers),
          ),
        );
      }
    } catch (_) {
      // Firebase/services unavailable in isolated widget tests.
    }

    // Session-cached minor programmes.
    try {
      for (final minor in MinorService().cached) {
        final req = [
          if (minor.minCourses != null) '${minor.minCourses} courses',
          if (minor.minUnits != null) '${minor.minUnits} units',
        ].join(' · ');
        nonRecentEntries.add(
          CommandPaletteEntry(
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
            onSelect: () => widget.onNavigate(DrawerScreen.minors),
          ),
        );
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
            keywords: const ['ai', 'mcp', 'claude', 'chatgpt', 'gemini', 'cursor'],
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

    // Promote recent commands instead of showing each command twice.
    final promotedLabels = <String>{};
    for (final label in CommandPaletteActions.recentLabels) {
      final match =
          nonRecentEntries.where((entry) => entry.label == label).firstOrNull;
      if (match == null || !promotedLabels.add(match.label)) continue;
      entries.add(
        CommandPaletteEntry(
          label: match.label,
          subtitle: match.subtitle,
          icon: match.icon,
          category: CommandCategory.recent,
          keywords: match.keywords,
          onSelect: match.onSelect,
          shortcut: match.shortcut,
        ),
      );
    }

    entries.addAll(
      nonRecentEntries.where((entry) => !promotedLabels.contains(entry.label)),
    );
    return entries;
  }

  void _filter(String query) {
    _applyFilter(query);
  }

  void _applyFilter(String rawQuery) {
    // New results read from the top, wherever the last ones were scrolled to.
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    final trimmed = rawQuery.trim();
    var effectiveScope = _scope;
    var query = trimmed;
    if (query.startsWith('>')) {
      effectiveScope = PaletteScope.actions;
      query = query.substring(1).trim();
    } else if (query.startsWith('?')) {
      effectiveScope = PaletteScope.guides;
      query = query.substring(1).trim();
    } else if (query.startsWith('@')) {
      effectiveScope = PaletteScope.plansAndCourses;
      query = query.substring(1).trim();
    }

    final scopedEntries =
        _allEntries.where((e) => _matchesScope(e, effectiveScope)).toList();

    final courseEntries = _matchingCourseEntries(query, effectiveScope);
    final combinedCandidates = [...scopedEntries, ...courseEntries];

    if (query.isEmpty) {
      setState(() {
        _filtered = combinedCandidates;
        _selectedIndex = 0;
      });
      return;
    }

    final q = query.toLowerCase();
    final scored = <(CommandPaletteEntry, double)>[];

    for (final entry in combinedCandidates) {
      final score = _fuzzyScore(entry, q);
      if (score > 0) scored.add((entry, score));
    }

    scored.sort((a, b) => b.$2.compareTo(a.$2));

    setState(() {
      _filtered = scored.map((e) => e.$1).toList();
      _selectedIndex = 0;
    });
  }

  bool _matchesScope(CommandPaletteEntry entry, PaletteScope scope) =>
      switch (scope) {
        PaletteScope.all => true,
        PaletteScope.actions =>
          entry.category == CommandCategory.action ||
              entry.category == CommandCategory.context,
        PaletteScope.guides => entry.category == CommandCategory.guide,
        PaletteScope.plansAndCourses =>
          entry.category == CommandCategory.plan ||
              entry.category == CommandCategory.course ||
              entry.category == CommandCategory.professor ||
              entry.category == CommandCategory.minor,
      };

  List<CommandPaletteEntry> _matchingCourseEntries(
    String query,
    PaletteScope scope,
  ) {
    if (scope != PaletteScope.all && scope != PaletteScope.plansAndCourses) {
      return const [];
    }
    final master = CoursesMasterService();
    if (!master.isLoaded) return const [];
    final q = query.trim().toLowerCase();
    // Show cached courses lazily once the user types 2+ characters (or opens '@').
    if (q.length < 2 && scope != PaletteScope.plansAndCourses) {
      return const [];
    }
    const aliases = <String, String>{
      'dsa': 'data structures',
      'oop': 'object oriented',
      'oops': 'object oriented',
      'dbms': 'database systems',
      'os': 'operating systems',
      'cn': 'computer networks',
      'toc': 'theory of computation',
      'disco': 'discrete structures',
      'm3': 'mathematics iii',
      'prob': 'probability and statistics',
      'laca': 'linear algebra',
      'thermo': 'thermodynamics',
      'trw': 'technical report writing',
      'evs': 'environmental studies',
      'poe': 'principles of economics',
      'pom': 'principles of management',
      'es': 'electrical sciences',
      'cp': 'computer programming',
      'dd': 'digital design',
      'mpi': 'microprocessors',
      'arch': 'computer architecture',
      'ppl': 'principles of programming languages',
      'ml': 'machine learning',
      'ai': 'artificial intelligence',
      'nlp': 'natural language',
      'cv': 'computer vision',
    };
    final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final expandedQ = aliases[q] ?? (words.isNotEmpty ? aliases[words.first] : null);
    final compactQ = q.replaceAll(' ', '');
    final nav = Navigator.of(context);
    final matches = <(CourseMasterEntry, double)>[];

    for (final c in master.allCourses) {
      if (q.isEmpty) {
        matches.add((c, 10));
        if (matches.length >= 8) break;
        continue;
      }
      final code = c.courseCode.toLowerCase();
      final compactCode = code.replaceAll(' ', '');
      final title = c.title.toLowerCase();
      double score = 0;
      if (compactCode == compactQ) {
        score = 96;
      } else if (compactCode.startsWith(compactQ)) {
        score = 86;
      } else if (expandedQ != null && title.contains(expandedQ)) {
        score = 82;
      } else if (title.startsWith(q)) {
        score = 78;
      } else if (code.contains(q) || compactCode.contains(compactQ)) {
        score = 70;
      } else if (title.contains(q)) {
        score = 58;
      } else if (words.length >= 2 &&
          (compactCode.contains(words.first.toLowerCase()) ||
              (aliases[words.first] != null &&
                  title.contains(aliases[words.first]!)))) {
        // Multi-word intent query like "dsa prereq" or "dbms pyq".
        score = 68;
      }
      if (score > 0) matches.add((c, score));
    }

    matches.sort((a, b) => b.$2.compareTo(a.$2));
    final top = matches.take(8).toList();
    final out = <CommandPaletteEntry>[
      for (final (c, _) in top)
        CommandPaletteEntry(
          label: '${c.courseCode} — ${c.title}',
          subtitle: 'View in Full Catalog (${c.effectiveCredits.toStringAsFixed(0)} cr)',
          icon: Icons.menu_book_outlined,
          category: CommandCategory.course,
          keywords: [
            c.courseCode,
            c.courseCode.replaceAll(' ', ''),
            c.title,
            if (expandedQ != null) q,
          ],
          onSelect: () {
            CommandPaletteActions.pendingCourseQuery = c.courseCode;
            AppTools.of(AppTool.courseCatalog).pushOn(nav, widget.selectionLink);
          },
        ),
    ];
    // For a specific course query, add direct Prerequisites & History jumps.
    if (q.isNotEmpty && top.isNotEmpty) {
      final first = top.first.$1;
      if (AppTools.of(AppTool.prerequisites).isReachable) {
        out.add(
          CommandPaletteEntry(
            label: 'Prerequisites: ${first.courseCode}',
            subtitle: 'Open prereq chain for ${first.title}',
            icon: Icons.account_tree_outlined,
            category: CommandCategory.course,
            keywords: [first.courseCode, 'prereq', 'prerequisites', if (expandedQ != null) q],
            onSelect: () {
              CommandPaletteActions.pendingCourseQuery = first.courseCode;
              AppTools.of(AppTool.prerequisites).pushOn(nav, widget.selectionLink);
            },
          ),
        );
      }
      if (AppTools.of(AppTool.courseHistory).isReachable) {
        out.add(
          CommandPaletteEntry(
            label: 'Course History: ${first.courseCode}',
            subtitle: 'Past offerings and instructors for ${first.title}',
            icon: Icons.history_toggle_off_rounded,
            category: CommandCategory.course,
            keywords: [first.courseCode, 'history', 'past', 'profs', if (expandedQ != null) q],
            onSelect: () {
              CommandPaletteActions.pendingCourseQuery = first.courseCode;
              AppTools.of(AppTool.courseHistory).pushOn(nav, widget.selectionLink);
            },
          ),
        );
      }
      out.add(
        CommandPaletteEntry(
          label: 'Past papers: ${first.courseCode}',
          subtitle: 'Open Acad Drives resources for ${first.title}',
          icon: Icons.folder_outlined,
          category: CommandCategory.course,
          keywords: [
            first.courseCode,
            'pyq',
            'papers',
            'drive',
            'notes',
            'solutions',
            if (expandedQ != null) q,
            if (words.isNotEmpty) words.first,
          ],
          onSelect: () => AppShell.openAcadDrives(first.courseCode),
        ),
      );
    }
    return out;
  }

  double _fuzzyScore(CommandPaletteEntry entry, String query) {
    final label = entry.label.toLowerCase();
    final compactLabel = label.replaceAll(' ', '');
    final compactQuery = query.replaceAll(' ', '');
    final subtitle = (entry.subtitle ?? '').toLowerCase();
    final keywords = entry.keywords.map((k) => k.toLowerCase()).toList();
    final combined = '$label $subtitle ${keywords.join(' ')}';

    // Exact match
    if (label == query) return 100;

    // Prefix match
    if (label.startsWith(query) ||
        (compactQuery.length >= 3 && compactLabel.startsWith(compactQuery))) {
      return 90;
    }

    // Word-start match (e.g. "gen" matches "TT Generator")
    final words = label.split(RegExp(r'[\s/]+'));
    if (words.any((w) => w.startsWith(query))) return 80;

    // Acronym match (e.g. "ttg" matches "TT Generator", "fsl" matches "Free Slot Finder")
    if (words.length >= 2) {
      final acronym = words.map((w) => w.isNotEmpty ? w[0] : '').join();
      if (acronym.startsWith(query)) return 75;
    }

    // Exact or prefix match in guide/plan keywords
    if (keywords.any((k) => k == query)) return 72;

    // Contains in label
    if (label.contains(query)) return 65;

    if (keywords.any((k) => k.startsWith(query))) return 62;

    // Multi-word: all query words appear across label, subtitle, and keywords
    final queryWords = query.split(RegExp(r'\s+'));
    if (queryWords.length > 1 &&
        queryWords.every((qw) => combined.contains(qw))) {
      return 60;
    }

    // Subtitle & keyword contains
    if (subtitle.startsWith(query)) return 50;
    if (keywords.any((k) => k.contains(query))) return 45;
    if (subtitle.contains(query)) return 40;
    if (queryWords.length > 1 &&
        queryWords.every((qw) => subtitle.contains(qw))) {
      return 35;
    }

    // Subsequence match
    int qi = 0;
    for (int i = 0; i < combined.length && qi < query.length; i++) {
      if (combined[i] == query[qi]) qi++;
    }
    if (qi == query.length) return 20;

    return 0;
  }

  void _selectCurrent() {
    if (_filtered.isEmpty) return;
    final entry = _filtered[_selectedIndex];
    CommandPaletteActions.recordUsage(entry.label);
    Navigator.of(context).pop();
    entry.onSelect();
  }

  /// [animate] is off while a key is held: each repeat would restart the glide
  /// before it finished.
  void _moveSelection(int delta, {required bool animate}) {
    if (_filtered.isEmpty) return;
    final next = (_selectedIndex + delta).clamp(0, _filtered.length - 1);
    if (next == _selectedIndex) return;
    _selectedIndex = next;
    _ensureVisible(animate: animate);
  }

  /// Whether row [index] opens a category. Read off the list itself: deciding it
  /// by build order gave rows a different height depending on which way the list
  /// was scrolled, and every row after them jumped.
  bool _startsCategory(int index) =>
      _controller.text.trim().isEmpty &&
      _scope == PaletteScope.all &&
      (index == 0 ||
          _filtered[index - 1].category != _filtered[index].category);

  static const double _listPadding = 4;

  double _headerExtent(int index) =>
      !_startsCategory(index)
          ? 0
          : (index == 0 ? 14 : 24) + MediaQuery.textScalerOf(context).scale(18);

  /// Known up front, so the scroll position and the scrollbar are exact instead
  /// of estimated from whichever rows happen to be built.
  double _rowExtent(int index) =>
      _headerExtent(index) +
      24 +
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
            : bottom > position.pixels + position.viewportDimension - _listPadding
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
              (values.indexOf(_scope) + (shift ? -1 : 1) + values.length) %
              values.length;
          _scope = values[nextIdx];
          _applyFilter(_controller.text);
          _focusNode.requestFocus();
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
            disableAnimations
                ? Duration.zero
                : AppDesign.animDurationNormal,
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.fromLTRB(
          compact ? 12 : 24,
          compact ? 16 : 24,
          compact ? 12 : 24,
          math.max(compact ? 16 : 24, viewInsetsBottom + 12),
        ),
        child: Align(
          alignment: compact ? const Alignment(0, -0.1) : Alignment.center,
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
                    _buildScopeChips(scheme),
                    const SizedBox(height: 6),
                    // Fills the box whatever the number of results, so it does not
                    // resize and shift under the cursor on every keystroke.
                    Expanded(child: _buildResults(scheme)),
                    _buildFooter(scheme),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ColorScheme scheme, bool compact) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 18 : 22,
        compact ? 16 : 20,
        compact ? 14 : 18,
        12,
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: AppDesign.cardBorderRadius(context),
              boxShadow: [
                BoxShadow(
                  color: scheme.primary.withValues(alpha: 0.22),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Icon(Icons.bolt_rounded, size: 21, color: scheme.onPrimary),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Search Tabulr',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                if (!compact)
                  Text(
                    'Navigate, run an action, or open a guide.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          _keycap(scheme, _paletteShortcut),
        ],
      ),
    );
  }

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
            hintText: 'Search pages, plans, courses, or > actions / ? guides',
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
                  selected: _scope == scope,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) {
                    _scope = scope;
                    _applyFilter(_controller.text);
                    _focusNode.requestFocus();
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildResults(ColorScheme scheme) {
    if (_filtered.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.search_off_rounded,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Nothing matches "${_controller.text}"',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                'Try a page name, action, course tool, or guide topic.',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      );
    }

    final entries = _filtered;
    final categoryCounts = <CommandCategory, int>{};
    for (final e in entries) {
      categoryCounts[e.category] = (categoryCounts[e.category] ?? 0) + 1;
    }
    final extents = List<double>.generate(entries.length, _rowExtent);
    var totalExtent = _listPadding * 2;
    for (final h in extents) {
      totalExtent += h;
    }
    return Scrollbar(
      controller: _scrollController,
      child: ListView.custom(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: _listPadding,
        ),
        itemExtentBuilder:
            (index, _) => index < extents.length ? extents[index] : null,
        childrenDelegate: _PaletteRows(
          childCount: entries.length,
          totalExtent: totalExtent,
          (context, index) {
            final entry = entries[index];
            final headerExtent = _headerExtent(index);

            return Column(
              key: ValueKey('palette-row-${entry.category.name}-${entry.label}-$index'),
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (headerExtent > 0)
                  Container(
                    height: headerExtent,
                    alignment: Alignment.bottomLeft,
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                    child: Row(
                      children: [
                        Icon(
                          entry.category.icon,
                          size: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '${entry.category.label.toUpperCase()} · ${categoryCounts[entry.category] ?? 0}',
                          style: AppDesign.tabular(
                            Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.05,
                                ) ??
                                const TextStyle(),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: ValueListenableBuilder<int>(
                    valueListenable: _selectedIndexNotifier,
                    builder: (context, selectedIdx, _) {
                      final isSelected = index == selectedIdx;
                      return Semantics(
                        selected: isSelected,
                        button: true,
                        // Only a pointer that moves selects, and never mid-scroll.
                        child: MouseRegion(
                          onHover: (_) {
                            if (_scrollController.hasClients &&
                                _scrollController
                                    .position
                                    .isScrollingNotifier
                                    .value) {
                              return;
                            }
                            if (_selectedIndex != index) {
                              _selectedIndex = index;
                            }
                          },
                          child: InkWell(
                            onTap: () {
                              _selectedIndex = index;
                              _selectCurrent();
                            },
                            hoverColor: Colors.transparent,
                            borderRadius: AppDesign.cardBorderRadius(context),
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 2),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    isSelected
                                        ? scheme.primary.withValues(alpha: 0.095)
                                        : Colors.transparent,
                                borderRadius: AppDesign.cardBorderRadius(context),
                                border: Border.all(
                                  color:
                                      isSelected
                                          ? scheme.primary.withValues(alpha: 0.16)
                                          : Colors.transparent,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color:
                                          isSelected
                                              ? scheme.primary
                                              : scheme.surfaceContainerHighest,
                                      borderRadius:
                                          AppDesign.cardBorderRadius(context),
                                    ),
                                    child: Icon(
                                      entry.icon,
                                      size: 18,
                                      color:
                                          isSelected
                                              ? scheme.onPrimary
                                              : scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          entry.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleSmall?.copyWith(
                                            fontFamily: 'SpaceGrotesk',
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (entry.subtitle != null) ...[
                                          const SizedBox(height: 1),
                                          Text(
                                            entry.subtitle!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color:
                                                      scheme.onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (entry.shortcut != null) ...[
                                    const SizedBox(width: 10),
                                    _keycap(scheme, entry.shortcut!),
                                  ],
                                  // Always takes its space, so selecting a row never
                                  // reflows the text beside it.
                                  const SizedBox(width: 10),
                                  Icon(
                                    Icons.keyboard_return_rounded,
                                    size: 16,
                                    color:
                                        isSelected
                                            ? scheme.primary
                                            : Colors.transparent,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildPreviewStrip(ColorScheme scheme) {
    if (_filtered.isEmpty) return const SizedBox.shrink();
    final safeIdx = _selectedIndex.clamp(0, _filtered.length - 1);
    final entry = _filtered[safeIdx];
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          scheme.primary.withValues(alpha: 0.04),
          scheme.surfaceContainerLow,
        ),
        border: Border(
          top: BorderSide(color: scheme.outline.withValues(alpha: 0.08)),
        ),
      ),
      child: Row(
        children: [
          Icon(entry.icon, size: 16, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              entry.subtitle != null && entry.subtitle!.isNotEmpty
                  ? '${entry.label} — ${entry.subtitle}'
                  : entry.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.labelSmall?.copyWith(color: scheme.onSurface),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              entry.category.label,
              style: text.labelSmall?.copyWith(
                fontSize: 10,
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(ColorScheme scheme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder<int>(
          valueListenable: _selectedIndexNotifier,
          builder: (_, _, _) => _buildPreviewStrip(scheme),
        ),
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
              final compact = constraints.maxWidth < 440;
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

/// Reports the list's real length. Flutter otherwise guesses it from the rows
/// on screen, so the scrollbar changed size as section headers came and went.
class _PaletteRows extends SliverChildBuilderDelegate {
  const _PaletteRows(
    super.builder, {
    required super.childCount,
    required this.totalExtent,
  });

  final double totalExtent;

  @override
  double? estimateMaxScrollOffset(
    int firstIndex,
    int lastIndex,
    double leadingScrollOffset,
    double trailingScrollOffset,
  ) => totalExtent;
}
