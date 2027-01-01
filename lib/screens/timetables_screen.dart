import '../widgets/timetable/course_tags.dart';
import '../widgets/common/app_action_row.dart';
import '../widgets/common/app_sort_button.dart';
import '../widgets/shared_links.dart';
import '../widgets/timetables/library_menus.dart';
import '../widgets/read_week_dialog.dart';
import '../services/data/timetable_sharing_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../services/core/plan_journal.dart';
import 'plan_history_screen.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import '../services/ui/secure_logger.dart';
import '../models/timetable.dart';
import '../models/credit_mix.dart';
import '../models/timetable_stats.dart';
import '../utils/page_transitions.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/timetable_stats_panel.dart';
import '../widgets/announcement_banner_widget.dart';
import '../services/core/timetable_import.dart';
import '../services/core/timetable_service.dart';
import '../services/ui/export_service.dart';
import '../services/data/timetable_storage_service.dart';
import '../services/data/auth_service.dart';
import '../services/ui/toast_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/config_service.dart';
import '../services/data/course_data_service.dart';
import '../services/data/user_settings_service.dart';
import '../services/ui/responsive_service.dart';
import '../models/user_settings.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';
import '../widgets/campus_selector_widget.dart';
import '../utils/page_info_helper.dart';

import '../widgets/error_dialog.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/app_loading_overlay.dart';
import '../widgets/share_timetable_dialog.dart';
import '../widgets/command_palette.dart';
import '../widgets/app_destinations.dart';
import '../widgets/tutorial_service.dart';
import 'timetable_editor_screen.dart';
import 'archived_timetables_screen.dart';
import '../utils/app_routes.dart';
import '../widgets/app_tools.dart';
import '../widgets/connect_ai_dialog.dart';
import '../widgets/timetables/timetable_library_card.dart';
import '../widgets/common/sideways_row.dart';
import '../widgets/timetable/course_palette.dart';

/// [name], numbered if a timetable is already called that.
@visibleForTesting
String freeName(String name, Set<String> taken) {
  if (!taken.contains(name)) return name;
  var n = 2;
  while (taken.contains('$name ($n)')) {
    n++;
  }
  return '$name ($n)';
}

Future<void> showImportOmissions(
  BuildContext context, {
  required String name,
  required List<String> gone,
  required List<String> skipped,
}) async {
  await AppDialog.adaptive<void>(
    context: context,
    title: 'Imported with omissions',
    subtitle: 'Some sections could not be added to "$name".',
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (gone.isNotEmpty) CourseTags(gone, label: 'No longer offered'),
        if (gone.isNotEmpty && skipped.isNotEmpty) const SizedBox(height: 16),
        if (skipped.isNotEmpty) CourseTags(skipped, label: 'Skipped for clashes'),
      ],
    ),
    actions: [AppButton(label: 'Done', onTap: () => Navigator.pop(context))],
  );
}

class TimetablesScreen extends StatefulWidget {
  const TimetablesScreen({super.key});

  /// Stands in for the file picker.
  @visibleForTesting
  static Future<Timetable?> Function()? backupForTest;

  @override
  State<TimetablesScreen> createState() => _TimetablesScreenState();
}

class _TimetablesScreenState extends State<TimetablesScreen> {
  final TimetableService _timetableService = TimetableService();
  final AuthService _authService = AuthService();
  final UserSettingsService _userSettingsService = UserSettingsService();
  List<Timetable> _timetables = [];

  /// Timetables hidden because they belong to a past term; drives the pointer
  /// to Archived Timetables so they never look deleted.
  int _pastTermCount = 0;
  List<Timetable> _sortedTimetables = [];
  bool _isLoading = true;
  bool _loadFailed = false;
  List<ArchivedSemester> _archivedSemesters = [];
  bool _archivesFailed = false;
  bool _archivesExpanded = false;
  StreamSubscription<dynamic>? _authSub;

  @override
  void initState() {
    super.initState();
    _userSettingsService.addListener(_onSettingsChanged);
    // Kept so dispose can cancel it.
    _authSub = _authService.authStateChanges.listen((_) {
      if (mounted) {
        setState(() {}); // Rebuild to update drawer visibility
      }
    });
    _initializeAndLoadData();
    _registerPaletteActions();
    _consumePendingShareLink();
  }

  /// Opens the import flow when the app was launched on a `/s/<code>` link.
  /// Cleared on read so it is offered once.
  void _consumePendingShareLink() {
    final code = AppRoutes.pendingShareCode;
    if (code == null) return;
    AppRoutes.pendingShareCode = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _importFromShareCode(initialCode: code);
    });
  }

  Future<void> _initializeAndLoadData() async {
    await _loadTimetables();
    _loadArchivedSemesters();
    // Before the tour, so the two never stack.
    await _offerGuestImport();
    if (mounted) {
      // autoStart retries until sign-in and layout are ready.
      TutorialService().autoStart(
        context,
        DrawerScreen.timetables,
        isMounted: () => mounted,
      );
    }
  }

  void _registerPaletteActions() {
    CommandPaletteActions.register(
      DrawerScreen.timetables,
      () => [
        CommandPaletteEntry(
          label: 'New timetable',
          subtitle: 'Create a new timetable',
          icon: Icons.add,
          category: CommandCategory.context,
          onSelect: _createNewTimetable,
        ),
        CommandPaletteEntry(
          label: 'Import timetable from text or screenshot',
          icon: Icons.image_search,
          category: CommandCategory.context,
          onSelect: _fromText,
        ),
        CommandPaletteEntry(
          label: 'Import backup file',
          subtitle: 'Bring back a timetable you exported as .tt',
          icon: Icons.settings_backup_restore_rounded,
          category: CommandCategory.context,
          onSelect: _fromBackup,
        ),
        CommandPaletteEntry(
          label: 'Import from code',
          subtitle: 'Import a shared timetable',
          icon: Icons.download,
          category: CommandCategory.context,
          onSelect: _importFromShareCode,
        ),
        CommandPaletteEntry(
          label: 'Compare Timetables',
          subtitle: 'Side-by-side comparison',
          icon: Icons.compare,
          category: CommandCategory.context,
          onSelect:
              () => AppTools.of(
                AppTool.compareTimetables,
              ).pushOn(Navigator.of(context)),
        ),
        // Jump to Compare / New / Import for the active list; saved plans
        // are registered globally so `⌘K` can jump to them from any tab.
      ],
    );
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _userSettingsService.removeListener(_onSettingsChanged);
    CommandPaletteActions.unregister(DrawerScreen.timetables);
    super.dispose();
  }

  TimetableListSortOrder? _lastSortOrder;
  List<String>? _lastCustomOrder;

  void _onSettingsChanged() {
    if (!mounted) return;
    final currentSort = _userSettingsService.sortOrder;
    final currentCustom = _userSettingsService.customTimetableOrder;
    if (currentSort != _lastSortOrder || currentCustom != _lastCustomOrder) {
      _lastSortOrder = currentSort;
      _lastCustomOrder = currentCustom;
      _applySorting();
    }
  }

  /// Returning from the editor, clearing all and the first load each reload
  /// the list; an older read landing last showed the list from before an edit.
  int _loadSeq = 0;

  Future<void> _loadTimetables() async {
    final seq = ++_loadSeq;
    try {
      final timetables = await _timetableService.getAllTimetables();
      if (!mounted || seq != _loadSeq) return;
      // Past-term timetables are records; they appear under Archived
      // Timetables.
      final config = ConfigService();
      final live = timetables.where((t) => !config.isPastTerm(t.term)).toList();
      final archivedCount = timetables.length - live.length;
      setState(() {
        _timetables = live;
        _pastTermCount = archivedCount;
        _isLoading = false;
        _loadFailed = false;
      });
      CommandPaletteActions.setSavedTimetables([
        for (final tt in live)
          SavedTimetablePaletteItem(
            id: tt.id,
            timetable: tt,
            onRepair: (nav, target) => nav.push(
              TimetableEditorScreen.route(tt.id, initialRepair: target),
            ).then((_) => _loadTimetables()),
            onFreeHour: (nav, at) => nav.push(
              TimetableEditorScreen.route(tt.id, initialHour: at),
            ).then((_) => _loadTimetables()),
            name: tt.name.isNotEmpty ? tt.name : 'Untitled timetable',
            subtitle:
                '${tt.campus.displayName} · ${tt.selectedSections.map((s) => s.courseCode).toSet().length} courses',
            onOpen:
                (nav) => nav
                    .push(TimetableEditorScreen.route(tt.id))
                    .then((_) => _loadTimetables()),
          ),
      ]);
      _applySorting();
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _isLoading = false;
        _loadFailed = true;
      });
    }
  }

  /// Offers to copy guest timetables into the account. "Not now" is remembered;
  /// dismissing asks again next time.
  Future<void> _offerGuestImport() async {
    if (!mounted || !_authService.isAuthenticated) return;
    final config = ConfigService();
    final guest = (await _timetableService.guestTimetablesToImport())
        .where((t) => !config.isPastTerm(t.term))
        .toList();
    if (guest.isEmpty || !mounted) return;
    final n = guest.length;
    final add = await AppDialog.adaptive<bool>(
      context: context,
      title: 'Bring your timetables along?',
      icon: Icons.cloud_upload_outlined,
      content: Text(
        'You made $n ${n == 1 ? 'timetable' : 'timetables'} before signing '
        'in. Add ${n == 1 ? 'it' : 'them'} to your account?',
      ),
      actions: [
        AppButton(
          label: 'Not now',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.of(context).pop(false),
        ),
        AppButton(
          label: 'Add',
          onTap: () => Navigator.of(context).pop(true),
        ),
      ],
    );
    if (add == null) return;
    if (!add) {
      await _timetableService.declineGuestImport(guest);
      return;
    }
    try {
      final copied = await _timetableService.importGuestTimetables(guest);
      await _loadTimetables();
      if (copied < n) {
        ToastService.showWarning(
          'Added $copied of $n. The rest stay on this device; '
          "we'll offer again next time.",
        );
      } else {
        ToastService.showSuccess(
          'Added $n ${n == 1 ? 'timetable' : 'timetables'} to your account',
        );
      }
    } catch (e) {
      SecureLogger.warning('TIMETABLES', 'Guest import failed', {
        'error': e.toString(),
      });
      ToastService.showWarning(
        "Couldn't add them right now. We'll offer again next time.",
      );
    }
  }

  Future<void> _loadArchivedSemesters() async {
    if (!_authService.isAuthenticated) return;
    try {
      final semesters = await TimetableStorageService().getArchivedSemesters();
      if (mounted) {
        setState(() {
          _archivedSemesters = semesters;
          _archivesFailed = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _archivesFailed = true);
      SecureLogger.warning('TIMETABLES', 'Failed to load archived semesters', {
        'error': e.toString(),
      });
    }
  }

  Future<void> _createNewTimetable() async {
    final name = await _showCreateTimetableDialog();
    if (name != null && name.isNotEmpty) {
      try {
        final newTimetable = await _timetableService.createNewTimetable(name);
        setState(() {
          _timetables.add(newTimetable);
        });
        _applySorting();
        _openTimetable(newTimetable);
      } catch (e) {
        _showErrorDialog('Error creating timetable: $e');
      }
    }
  }

  Future<void> _importFromShareCode({String? initialCode}) async {
    final shared = await ImportTimetableDialog.show(
      context,
      initialCode: initialCode,
      problemWith:
          (s) => s.importProblem(
            CampusService.currentCampus,
            ConfigService().currentTerm,
          ),
    );
    await _importReviewed(shared);
  }

  Future<void> _fromText() async {
    await _importReviewed(await AppDialog.open<SharedTimetableData>(
      context: context, builder: (_) => const ReadWeekDialog()));
  }

  /// Adds the timetable in a `.tt` file beside the others, clashes and all.
  Future<void> _fromBackup() async {
    final Timetable? file;
    try {
      file = await (TimetablesScreen.backupForTest ??
          ExportService.importFromTTWithFilePicker)();
    } catch (e) {
      SecureLogger.warning('TIMETABLES', 'Backup not read', {'error': e.toString()});
      if (mounted) _showErrorDialog(notABackup, plain: true);
      return;
    }
    if (file == null || !mounted) return;
    try {
      final names = {for (final t in _timetables) t.name};
      final timetable = await readyImport(file, name: freeName(file.name, names));
      await _timetableService.saveTimetable(timetable);
      if (!mounted) return;
      setState(() => _timetables.add(timetable));
      _applySorting();
      ToastService.showInfo(
        'Added "${timetable.name}"',
        actionLabel: 'Open',
        onAction: () {
          if (mounted) _openTimetable(timetable);
        },
      );
    } catch (e) {
      if (mounted) _showErrorDialog('Error importing timetable: $e');
    }
  }

  Future<void> _importReviewed(SharedTimetableData? shared) async {
    if (shared == null || !mounted) return;
    final result = shared.named(
      freeName(shared.name, {for (final t in _timetables) t.name}),
    );
    try {
      final (:here, :gone) = result.splitBy(
        await CourseDataService().fetchCourses(),
      );
      if (here.isEmpty) {
        _showErrorDialog(
          'None of its classes are in the current timetable, so there is nothing to add.',
          plain: true,
        );
        return;
      }
      final newTimetable = await _timetableService.createNewTimetable(
        result.name,
        creditBasis: result.creditBasis,
      );
      // An import keeps exam clashes the sender accepted. Class clashes can't
      // be imported.
      final skipped = <String>[];
      for (final section in here) {
        final check = _timetableService.addSectionWithoutSaving(
          section.courseCode,
          section.sectionId,
          newTimetable,
          allowExamClash: true,
        );
        if (!check.isAllowed) {
          skipped.add('${section.courseCode}-${section.sectionId}');
        }
      }
      if (mounted) {
        CoursePalette.preserveOnEdit(context, const [], newTimetable.selectedSections);
      }
      await _timetableService.saveTimetable(newTimetable);
      if (!mounted) return;
      setState(() {
        _timetables.add(newTimetable);
      });
      _applySorting();
      if (gone.isEmpty && skipped.isEmpty) {
        ToastService.showSuccess('Imported "${result.name}" from ${result.ownerName}');
      } else {
        await showImportOmissions(context, name: result.name, gone: gone, skipped: skipped);
      }
    } catch (e) {
      if (mounted) _showErrorDialog('Error importing timetable: $e');
    }
  }

  Future<String?> _showCreateTimetableDialog() async {
    return AppDialog.input(
      context: context,
      title: 'Create new timetable',
      hint: 'Timetable Name',
      // Left empty, Create did nothing.
      initialValue: 'Timetable ${_timetables.length + 1}',
      confirmLabel: 'Create',
    );
  }

  Future<void> _renameTimetable(Timetable timetable) async {
    final newName = await AppDialog.input(
      context: context,
      title: 'Rename timetable',
      initialValue: timetable.name,
      hint: 'Timetable Name',
      confirmLabel: 'Rename',
    );

    if (newName != null && newName.isNotEmpty && newName != timetable.name) {
      try {
        await _timetableService.updateTimetableName(timetable.id, newName);
        setState(() {
          final index = _timetables.indexWhere((t) => t.id == timetable.id);
          if (index != -1) {
            _timetables[index] = timetable.copyWith(
              name: newName,
              updatedAt: DateTime.now(),
            );
          }
        });
        _applySorting();
      } catch (e) {
        _showErrorDialog('Error renaming timetable: $e');
      }
    }
  }

  Future<void> _duplicateTimetable(Timetable timetable) async {
    final names = _timetables.map((t) => t.name).toSet();
    var n = 1;
    var newName = '${timetable.name} (Copy)';
    while (names.contains(newName)) {
      newName = '${timetable.name} (Copy ${++n})';
    }
      try {
        final duplicatedTimetable = await _timetableService.duplicateTimetable(
          timetable,
          newName,
        );

        if (!mounted) return;
        setState(() {
          _timetables.add(duplicatedTimetable);
        });
        _applySorting();
        _openTimetable(duplicatedTimetable);
      } catch (e) {
        if (!mounted) return;
        _showErrorDialog('Error duplicating timetable: $e');
      }
  }

  Future<void> _deleteTimetable(Timetable timetable) async {
    if (_sortedTimetables.length <= 1) {
      ToastService.showWarning(
        'This is your only timetable. Create another before deleting it.',
      );
      return;
    }

    final confirmed = await AppDialog.confirm(
      context: context,
      title: 'Delete timetable',
      message:
          'Are you sure you want to delete "${timetable.name}"? A recovery copy stays on this device (last 10 deletions or conflicts).',
      confirmLabel: 'Delete',
      isDangerous: true,
    );

    if (confirmed) {
      try {
        if (!await PlanJournal.forWeek(timetable).keep(timetable, 'Deleted', kind:'trash')) {
          throw StateError('Could not create recovery copy. Free some device storage first.');
        }
        await _timetableService.deleteTimetable(timetable.id);
        setState(() {
          _timetables.removeWhere((t) => t.id == timetable.id);
        });
        await _userSettingsService.removeTimetableSettings(timetable.id);
        _applySorting();
      } catch (e) {
        _showErrorDialog('Error deleting timetable: $e');
      }
    }
  }

  void _onReorder(int oldIndex, int newIndex) {
    // Only allow reordering if custom sort is enabled
    if (_userSettingsService.sortOrder != TimetableListSortOrder.custom) {
      return;
    }

    setState(() {
      final item = _sortedTimetables.removeAt(oldIndex);
      _sortedTimetables.insert(newIndex, item);
    });

    final newOrder = _sortedTimetables.map((t) => t.id).toList();
    _userSettingsService.updateCustomTimetableOrder(newOrder);
  }

  Future<void> _toggleDefault(Timetable timetable) async {
    final on = _userSettingsService.defaultTimetableId != timetable.id;
    await _userSettingsService.setDefaultTimetable(on ? timetable.id : '');
    if (!mounted) return;
    setState(() {});
    ToastService.showSuccess(
      on
          ? 'Calendar, Exam Seating and Updates now use "${timetable.name}"'
          : 'Tabulr will use your most recent timetable',
    );
  }

  void _openTimetable(Timetable timetable) {
    Navigator.push(
      context,
      TimetableEditorScreen.route(timetable.id),
    ).then((_) => _loadTimetables());
  }

  /// [plain] when the message already says it in the student's words.
  void _showErrorDialog(String message, {bool plain = false}) {
    ErrorDialog.show(context, message, translate: !plain);
  }

  /// `Edited 16 Dec`, with the year only when it isn't this one: `16/12/2026`
  /// sat unlabelled at the end of the stats line and read as one of them.
  String _formatDate(DateTime date) {
    final year = date.year == DateTime.now().year ? '' : ' ${date.year}';
    return 'Edited ${formatDayMonth(date)}$year';
  }

  void _showClearAllDialog() async {
    final confirmed = await AppDialog.confirm(
      context: context,
      title: 'Clear all timetables',
      message:
          'Delete all ${_sortedTimetables.length} timetables? This device keeps only '
          'the last 10 deleted plans or conflicts for recovery.',
      confirmLabel: 'Clear All',
      isDangerous: true,
    );

    if (confirmed) {
      _clearAllTimetables();
    }
  }

  Future<void> _clearAllTimetables() async {
    try {
      if (mounted) {
        AppLoadingOverlay.show(context);
      }

      for (var timetable in _sortedTimetables) {
        if (!await PlanJournal.forWeek(timetable).keep(timetable, 'Deleted', kind:'trash')) {
          throw StateError('Could not create recovery copy. Free some device storage first.');
        }
        await _timetableService.deleteTimetable(timetable.id);
        // Also remove from user settings if using custom order
        await _userSettingsService.removeTimetableSettings(timetable.id);
      }

      if (mounted) {
        Navigator.of(context).pop();
      }

      // Reload timetables
      await _loadTimetables();

      if (mounted) {
        ToastService.showSuccess('All timetables have been cleared');
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop();
      }

      _showErrorDialog('Error clearing timetables: $e');
    }
  }

  void _applySorting() {
    final sortOrder = _userSettingsService.sortOrder;
    final customOrder = _userSettingsService.customTimetableOrder;
    List<Timetable> sorted = List.from(_timetables);

    switch (sortOrder) {
      case TimetableListSortOrder.dateCreatedAsc:
        sorted.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        break;
      case TimetableListSortOrder.dateCreatedDesc:
        sorted.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
      case TimetableListSortOrder.dateModifiedAsc:
        sorted.sort((a, b) => a.updatedAt.compareTo(b.updatedAt));
        break;
      case TimetableListSortOrder.dateModifiedDesc:
        sorted.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        break;
      case TimetableListSortOrder.alphabeticalAsc:
        sorted.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
        break;
      case TimetableListSortOrder.alphabeticalDesc:
        sorted.sort(
          (a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()),
        );
        break;
      case TimetableListSortOrder.custom:
        if (customOrder.isNotEmpty) {
          sorted.sort((a, b) {
            final indexA = customOrder.indexOf(a.id);
            final indexB = customOrder.indexOf(b.id);
            if (indexA == -1) return 1;
            if (indexB == -1) return -1;
            return indexA.compareTo(indexB);
          });
        }
        break;
    }

    setState(() {
      _sortedTimetables = sorted;
    });
  }

  Future<void> _changeSort(TimetableListSortOrder order) async {
    if (_userSettingsService.userSettings == null) {
      await _userSettingsService.initializeSettings();
    }
    if (mounted) await _userSettingsService.updateSortOrder(order);
  }

  String _getSortOrderName(TimetableListSortOrder sortOrder) {
    switch (sortOrder) {
      case TimetableListSortOrder.dateCreatedAsc:
        return 'Oldest first';
      case TimetableListSortOrder.dateCreatedDesc:
        return 'Newest first';
      case TimetableListSortOrder.dateModifiedAsc:
        return 'Edited longest ago';
      case TimetableListSortOrder.dateModifiedDesc:
        return 'Last edited';
      case TimetableListSortOrder.alphabeticalAsc:
        return 'Name (A-Z)';
      case TimetableListSortOrder.alphabeticalDesc:
        return 'Name (Z-A)';
      case TimetableListSortOrder.custom:
        return 'Custom Order';
    }
  }

  IconData _getSortIcon(TimetableListSortOrder sortOrder) {
    switch (sortOrder) {
      case TimetableListSortOrder.dateCreatedAsc:
      case TimetableListSortOrder.dateCreatedDesc:
        return Icons.schedule;
      case TimetableListSortOrder.dateModifiedAsc:
      case TimetableListSortOrder.dateModifiedDesc:
        return Icons.history;
      case TimetableListSortOrder.alphabeticalAsc:
      case TimetableListSortOrder.alphabeticalDesc:
        return Icons.sort_by_alpha;
      case TimetableListSortOrder.custom:
        return Icons.drag_handle;
    }
  }

  Widget _buildArchivedSection() {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 1),
        if (_pastTermCount > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              '$_pastTermCount timetable${_pastTermCount == 1 ? '' : 's'} from a '
              'previous semester ${_pastTermCount == 1 ? 'is' : 'are'} kept here.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
        AppActionRow(
          onTap: () => setState(() => _archivesExpanded = !_archivesExpanded),
          expanded: _archivesExpanded,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Row(
            children: [
              Icon(
                Icons.history,
                size: 18,
                color: scheme.onSurface.withValues(alpha: 0.6),
              ),
              const SizedBox(width: 8),
              Text(
                'Past Semesters',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
              const Spacer(),
              Icon(
                _archivesExpanded ? Icons.expand_less : Icons.expand_more,
                size: 20,
                color: scheme.onSurface.withValues(alpha: 0.4),
              ),
            ],
          ),
        ),
        if (_archivesExpanded)
          ..._archivedSemesters.map(
            (archive) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                elevation: 0,
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                shape: RoundedRectangleBorder(
                  borderRadius: AppDesign.borderRadiusMd,
                ),
                child: ListTile(
                  leading: Icon(Icons.folder_outlined, color: scheme.primary),
                  title: Text(archive.label),
                  subtitle: Text(
                    '${archive.timetableCount} timetable${archive.timetableCount != 1 ? 's' : ''}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap:
                      () => Navigator.push(
                        context,
                        FadeSlidePageRoute(
                          page: ArchivedTimetablesScreen(semester: archive),
                        ),
                      ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }

  Future<void> _openTimetableFromCard(Timetable timetable) async {
    await Navigator.push(
      context,
      TimetableEditorScreen.route(timetable.id, initialTimetable: timetable),
    );
    if (mounted) _loadTimetables();
  }

  void _onCampusChanged(Campus campus) {
    CourseDataService().clearCache();
    ToastService.showInfo(
      'Switched to ${CampusService.getCampusDisplayName(campus)} campus',
    );
  }

  Widget _buildLibraryHeader() {
    final scheme = Theme.of(context).colorScheme;
    final count = _sortedTimetables.length;
    final tools = <Widget>[
      TimetableImportMenu(
        key: TutorialKeys.importCodeBtn,
        fromCode: _importFromShareCode,
        fromText: _fromText,
        fromBackup: _fromBackup,
      ),
      if (count >= 2) TextButton.icon(
        key: TutorialKeys.compareBtn,
        onPressed:
            () => AppTools.of(
              AppTool.compareTimetables,
            ).pushOn(Navigator.of(context)),
        icon: const Icon(Icons.compare_arrows_rounded, size: 18),
        label: const Text('Compare'),
      ),
      const ConnectAiButton(),
    ];
    final create = FilledButton.icon(
      key: TutorialKeys.newTimetableBtn,
      onPressed: _createNewTimetable,
      icon: const Icon(Icons.add_rounded, size: 18),
      label: const Text('New timetable'),
    );

    return Center(
      child: ConstrainedBox(
        constraints: AppDesign.boardBounds,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppDesign.pageGutter,
            ResponsiveService.isMobile(context) ? 10 : 22,
            AppDesign.pageGutter,
            8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final heading = Text(
                        _loadFailed ? 'Your plans' : '$count saved ${count == 1 ? 'plan' : 'plans'}',
                        style: Theme.of(
                          context,
                        ).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.45,
                        ),
                      );
                  final title = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      heading,
                      const SizedBox(height: 3),
                      Text(
                        'Open a timetable to change its courses.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  );
                  // One line for the count and New, one for the rest: the
                  // timetables are what a phone's screen is for.
                  if (constraints.maxWidth < 640) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [heading, create],
                        ),
                        const SizedBox(height: 4),
                        SidewaysRow(
                          child: TextButtonTheme(
                            data: TextButtonThemeData(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                              ).merge(TextButtonTheme.of(context).style),
                            ),
                            child: Row(children: tools),
                          ),
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: title),
                      const SizedBox(width: 20),
                      Wrap(
                        spacing: 4,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [...tools, const SizedBox(width: 4), create],
                      ),
                    ],
                  );
                },
              ),
              SizedBox(height: ResponsiveService.isMobile(context) ? 6 : 18),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: AppDesign.cardColor(context),
                  borderRadius: AppDesign.cardBorderRadius(context),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final sort = AppSortButton<TimetableListSortOrder>(
                        title: 'Sort timetables',
                        value: _userSettingsService.sortOrder,
                        labels: {
                          for (final order in TimetableListSortOrder.values)
                            order: _getSortOrderName(order),
                        },
                        iconFor: _getSortIcon,
                        onChanged: _changeSort,
                      );
                      final more = TimetableLibraryMenu(
                        links: _authService.isAuthenticated ? () => showSharedLinks(context, _timetables) : null,
                        offline: kIsWeb ? () => chooseOfflineTimetable(context,
                            _timetables.where((t) => t.campus == CampusService.currentCampus).toList()) : null,
                        recover: () async {
                          await Navigator.push(context, MaterialPageRoute<void>(
                            builder: (_) => const PlanHistoryScreen()));
                          if (mounted) _loadTimetables();
                        },
                        clear: _loadFailed || _sortedTimetables.isEmpty ? null : () {
                          ResponsiveService.triggerHeavyFeedback(context);
                          _showClearAllDialog();
                        },
                      );
                      final orderHint =
                          _userSettingsService.sortOrder ==
                                  TimetableListSortOrder.custom
                              ? Text(
                                'Drag using the handles',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              )
                              : const SizedBox.shrink();
                      if (constraints.maxWidth < 620) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                CampusSelectorWidget(
                                  onCampusChanged: _onCampusChanged,
                                ),
                                Expanded(child: sort),
                                more,
                              ],
                            ),
                            if (_userSettingsService.sortOrder ==
                                TimetableListSortOrder.custom)
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 12,
                                  bottom: 2,
                                ),
                                child: orderHint,
                              ),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          CampusSelectorWidget(onCampusChanged: _onCampusChanged),
                          const Spacer(),
                          orderHint,
                          const SizedBox(width: 8),
                          sort,
                          more,
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTimetableCard(Timetable timetable, int index) {
    final courseCodes =
        timetable.selectedSections
            .map((section) => section.courseCode)
            .toSet()
            .toList()
          ..sort();
    final mix = CreditMix.of(
      timetable.selectedSections,
      timetable.availableCourses,
    );
    final basis = mix.basis ?? timetable.creditBasis;
    final totalCredits = mix.amountFor(basis) + timetable.projectCount * 3;
    final stats = TimetableStats.fromTimetable(timetable);
    final colors = AppDesign.timetableColors(context);
    // What startingTimetable gives the other pages. One plan needs no choosing.
    final inUse =
        chosenTimetable(_timetables, _userSettingsService.defaultTimetableId) ??
        defaultTimetable(_timetables);
    final canChoose = _timetables.length > 1;

    return TimetableLibraryCard(
      // ReorderableListView needs a key per item; without it the list throws.
      key: ValueKey(timetable.id),
      timetable: timetable,
      stats: stats,
      courseCodes: courseCodes,
      totalCredits: totalCredits,
      creditBasis: basis,
      accent: colors[index % colors.length],
      index: index,
      isCustomSort:
          _userSettingsService.sortOrder == TimetableListSortOrder.custom,
      canDelete: _sortedTimetables.length > 1,
      updatedLabel: _formatDate(timetable.updatedAt),
      onOpen: () => _openTimetableFromCard(timetable),
      onStats:
          () => showTimetableStats(
            context,
            timetable: () => timetable,
            canSwitch: !ConfigService().isPastTerm(timetable.term),
            onOpen: () => _openTimetable(timetable),
          ),
      isDefault: _userSettingsService.defaultTimetableId == timetable.id,
      isInUse: canChoose && inUse?.id == timetable.id,
      onToggleDefault:
          !canChoose || ConfigService().isPastTerm(timetable.term)
              ? null
              : () => _toggleDefault(timetable),
      onRename: () => _renameTimetable(timetable),
      onDuplicate: () => _duplicateTimetable(timetable),
      onDelete: () => _deleteTimetable(timetable),
    );
  }

  Widget _buildLibraryFooter() {
    return Center(
      child: ConstrainedBox(
        constraints: AppDesign.boardBounds,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppDesign.pageGutter, 12, AppDesign.pageGutter, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_loadFailed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 44),
                  child: EmptyStateWidget(
                    icon: Icons.cloud_off_outlined,
                    title: "Couldn't load your timetables",
                    subtitle:
                        'They are safe. Check your connection and try again.',
                    actionLabel: 'Try again',
                    actionIcon: Icons.refresh,
                    onAction: _loadTimetables,
                  ),
                )
              else if (_sortedTimetables.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 44),
                  child: EmptyStateWidget(
                    icon: Icons.calendar_view_week_rounded,
                    title: 'No timetables yet',
                    subtitle:
                        'Make a timetable, add your courses and see your week.',
                    actionLabel: 'New timetable',
                    actionIcon: Icons.add_rounded,
                    onAction: _createNewTimetable,
                  ),
                ),
              if (_archivedSemesters.isNotEmpty || _pastTermCount > 0) ...[
                const SizedBox(height: 8),
                _buildArchivedSection(),
              ],
              if (_archivesFailed)
                TextButton.icon(
                  onPressed: _loadArchivedSemesters,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text("Couldn't load past semesters. Try again"),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final Widget body =
        _isLoading
            ? const Scaffold(
              key: ValueKey('timetables-loading'),
              body: TimetableListSkeleton(),
            )
            : Scaffold(
              key: const ValueKey('timetables-loaded'),
              appBar: AppDesign.appBar(
                context,
                title: 'My timetables',
                actions: [
                  PageInfoHelper.infoButton(
                    context,
                    PageInfoHelper.timetableList,
                    key: TutorialKeys.infoTimetableList,
                  ),
                  const SizedBox(width: AppDesign.spacingSm),
                ],
              ),
              body: Material(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: ReorderableListView.builder(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.zero,
                  scrollCacheExtent: ScrollCacheExtent.pixels(900),
                  header: Column(
                    children: [
                      const TopAnnouncementWidget(),
                      _buildLibraryHeader(),
                    ],
                  ),
                  footer: _buildLibraryFooter(),
                  itemCount: _sortedTimetables.length,
                  onReorderItem: _onReorder,
                  buildDefaultDragHandles: false,
                  itemBuilder:
                      (context, index) =>
                          _buildTimetableCard(_sortedTimetables[index], index),
                ),
              ),
            );

    return AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : AppDesign.motionFast,
      switchInCurve: AppDesign.curveStandard,
      switchOutCurve: Curves.easeInCubic,
      child: body,
    );
  }
}
