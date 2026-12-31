part of 'command_palette.dart';

/// Screens register their context-specific actions here.
/// Keyed by screen identity so only the active screen's actions show.
class CommandPaletteActions {
  CommandPaletteActions._();

  static final Map<DrawerScreen, List<CommandPaletteEntry> Function()>
  _providers = {};
  static final Map<AppTool, List<CommandPaletteEntry> Function()>
  _toolProviders = {};
  static final List<String> _recentIds = [];
  static final List<String> _courses = [];
  static final Set<String> _pins = {};
  static bool _slash = false;
  // Asking who is signed in is slow on web, so callers read these lists once.
  static Set<String> get _saved {
    final courses = recentCourses;
    return {
      ..._pins,
      ...recentIds.where((id) => !courses.contains(id)),
      ...courses,
    };
  }
  static bool canPin(CommandPaletteEntry e) =>
      e.category == CommandCategory.navigation ||
      e.category == CommandCategory.guide ||
      e.identity.startsWith('plan/') ||
      e.identity.startsWith('course/');

  static Future<void> pin(String id) async {
    final key = _storageKey;
    if (key != _loadedKey) return;
    if (!_pins.remove(id)) _pins.add(id);
    final pins = _pins.toList();
    try {
      await (await PalettePreferences.open(key)).savePins(pins);
    } catch (_) {
      // Keep pins in memory when browser storage is disabled.
    }
  }

  static Future<void> openedCourse(String code) async {
    final key = _storageKey;
    await restoreRecents();
    if (_loadedKey != key || key != _storageKey) return;
    final id = 'course/$code/overview';
    _courses
      ..remove(id)
      ..insert(0, id);
    if (_courses.length > _maxRecent) _courses.removeLast();
    final snapshot = List.of(_courses);
    PalettePreferences.open(
      key,
    ).then((prefs) => prefs.saveCourses(snapshot)).ignore();
  }

  // A pushed editor, dialog or registration route owns its own keyboard focus.
  static bool handleKey(
    BuildContext context,
    KeyEvent event,
    VoidCallback open,
  ) {
    if (event is! KeyDownEvent || ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    final keys = HardwareKeyboard.instance;
    if (event.logicalKey == LogicalKeyboardKey.keyK &&
        (keys.isMetaPressed || keys.isControlPressed)) {
      open();
      return true;
    }
    if (event.logicalKey != LogicalKeyboardKey.slash ||
        keys.isMetaPressed ||
        keys.isControlPressed ||
        keys.isAltPressed ||
        FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<EditableText>() !=
            null) {
      return false;
    }
    if (keys.isShiftPressed) {
      shortcuts(context);
    } else if (_slash && _loadedKey == _storageKey) {
      open();
    } else {
      return false;
    }
    return true;
  }

  static void shortcuts(BuildContext context) {
    final edit = PlatformShortcuts.isApple(context) ? '⌘' : 'Ctrl+';
    AppDialog.open<void>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (_, update) => AppDialogFrame(
                  title: 'Keyboard shortcuts',
                  icon: Icons.keyboard_outlined,
                  content: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final pair in [
                        ('${edit}K', 'Open command palette'),
                        ('?', 'Show shortcuts'),
                        ('@', 'Plans and courses'),
                        ('>', 'Actions'),
                        ('?', 'Guides in the palette'),
                        ('/', 'Try examples inside the palette'),
                        ('Tab', 'Cycle search scopes'),
                        ('↑ ↓', 'Move through results'),
                        ('Enter', 'Run selection'),
                        ('Esc', 'Close palette'),
                        (PlatformShortcuts.undo(context), 'Undo in editor'),
                        (PlatformShortcuts.redo(context), 'Redo in editor'),
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 90,
                                child: Text(
                                  pair.$1,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              Expanded(child: Text(pair.$2)),
                            ],
                          ),
                        ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _slash,
                        title: const Text(
                          'Also open with / outside text fields',
                        ),
                        onChanged: (v) async {
                          final key = _storageKey;
                          update(() => _slash = v);
                          PalettePreferences.open(
                            key,
                          ).then((prefs) => prefs.saveSlash(v)).ignore();
                        },
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Done'),
                    ),
                  ],
                ),
          ),
    );
  }

  static PaletteOwner? _loadedKey;
  static PaletteOwner get _storageKey {
    String? uid;
    try {
      uid = AuthService().currentUser?.uid;
    } catch (_) {
      // Widget tests may have no Firebase app.
    }
    return (campus: CampusService.campusId, uid: uid);
  }

  static const int _maxRecent = 5;
  static PaletteOwner? _savedOwner;
  static List<SavedTimetablePaletteItem> _savedTimetables = const [];

  static void setSavedTimetables(List<SavedTimetablePaletteItem> items) {
    _savedOwner = _storageKey;
    _savedTimetables = List.unmodifiable(items);
  }

  static List<SavedTimetablePaletteItem> get savedTimetables =>
      _savedOwner == _storageKey ? _savedTimetables : const [];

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
    final key = _storageKey;
    if (_loadedKey == key) return;
    _loadedKey = key;
    _recentIds.clear();
    _courses.clear();
    _pins.clear();
    _slash = false;
    try {
      final prefs = await PalettePreferences.open(key);
      if (_loadedKey != key) return;
      if (_courses.isEmpty) {
        _courses.addAll(prefs.courses.take(_maxRecent));
      }
      _pins.addAll(prefs.pins);
      _slash = prefs.slash;
      final stored = prefs.recent;
      if (_loadedKey == key && _recentIds.isEmpty) {
        _recentIds.addAll(stored.take(_maxRecent));
      }
    } catch (_) {
      // Storage is optional.
    }
  }

  static void recordUsage(CommandPaletteEntry entry) =>
      _remember(entry.identity);
  static void _remember(String id) {
    final key = _storageKey;
    if (_loadedKey != key) return;
    _recentIds.remove(id);
    _recentIds.insert(0, id);
    if (_recentIds.length > _maxRecent) _recentIds.removeLast();
    final snapshot = List<String>.of(_recentIds);
    PalettePreferences.open(
      key,
    ).then((prefs) => prefs.saveRecent(snapshot)).ignore();
  }

  @visibleForTesting
  static void resetForTest() {
    _toolProviders.clear();
    _recentIds.clear();
    _courses.clear();
    _pins.clear();
    _slash = false;
    _loadedKey = null;
    _savedTimetables = const [];
  }

  static List<String> get recentCourses =>
      _loadedKey == _storageKey ? List.unmodifiable(_courses) : const [];

  static List<String> get recentIds =>
      _loadedKey == _storageKey ? List.unmodifiable(_recentIds) : const [];
}
