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
import '../widgets/timetable_insights_sheet.dart';
import '../widgets/announcement_banner_widget.dart';
import '../services/core/timetable_service.dart';
import '../services/data/timetable_storage_service.dart';
import '../services/data/auth_service.dart';
import '../services/ui/toast_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/config_service.dart';
import '../services/data/course_data_service.dart';
import '../services/data/user_settings_service.dart';
import '../services/ui/responsive_service.dart';
import '../models/user_settings.dart';
import '../constants/app_constants.dart';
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
import '../services/ui/tutorial_service.dart';
import 'timetable_editor_screen.dart';
import 'archived_timetables_screen.dart';
import '../utils/app_routes.dart';
import '../widgets/app_tools.dart';
import '../widgets/connect_ai_dialog.dart';
import '../widgets/timetables/timetable_library_card.dart';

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

class TimetablesScreen extends StatefulWidget {
  const TimetablesScreen({super.key});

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
  bool _archivesExpanded = false;
  StreamSubscription<dynamic>? _authSub;

  @override
  void initState() {
    super.initState();
    _userSettingsService.addListener(_onSettingsChanged);
    // Captured so it is cancelled in dispose — an uncancelled subscription
    // keeps calling setState on a dead State (and leaks) each time this screen
    // is torn down and rebuilt.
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
  ///
  /// Consumed here rather than in the shell because this screen already owns
  /// the whole import path — creating the timetable, replaying the sections,
  /// reporting what clashed. Cleared on read so a later rebuild of this screen
  /// (a campus switch, a sign-out and back in) doesn't re-offer the same
  /// import.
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
      // Auto-start the onboarding tour as soon as it's eligible and laid out.
      // autoStart retries through the cold-start auth/layout race so the tour
      // appears immediately on load instead of only after a later navigation.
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
          label: 'New Timetable',
          subtitle: 'Create a new timetable',
          icon: Icons.add,
          category: CommandCategory.context,
          onSelect: _createNewTimetable,
        ),
        CommandPaletteEntry(
          label: 'Import from Code',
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
      // Timetables from a past term are historical records — the student is
      // taking different courses now, so they are not editable alongside the
      // live ones. The server-side copies made at rollover surface them under
      // Archived Timetables instead.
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
            name: tt.name.isNotEmpty ? tt.name : 'Untitled timetable',
            subtitle:
                '${tt.campus.displayName} · ${tt.selectedSections.map((s) => s.courseCode).toSet().length} courses',
            onOpen:
                (nav) => nav
                    .push(
                      FadeSlidePageRoute(
                        page: TimetableEditorScreen(timetableId: tt.id),
                      ),
                    )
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

  /// A guest who signs in keeps their guest timetables on this device only;
  /// without this offer they looked lost. Asked once: "Not now" is remembered,
  /// and copied ones leave guest storage. Dismissing without an answer asks
  /// again next time.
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
      if (mounted) setState(() => _archivedSemesters = semesters);
    } catch (e) {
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
    );
    if (shared == null || !mounted) return;
    final result = shared.named(
      freeName(shared.name, {for (final t in _timetables) t.name}),
    );
    try {
      final newTimetable = await _timetableService.createNewTimetable(
        result.name,
        creditBasis: result.creditBasis,
      );
      // An import reproduces someone else's timetable rather than building a new
      // one, so an exam clash they accepted must survive the round trip instead
      // of being dropped without explanation. Class clashes still cannot be
      // imported — two sections cannot share a cell in the grid.
      final skipped = <String>[];
      for (final section in result.sections) {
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
      await _timetableService.saveTimetable(newTimetable);
      setState(() {
        _timetables.add(newTimetable);
      });
      _applySorting();
      if (mounted) {
        if (skipped.isEmpty) {
          ToastService.showSuccess(
            'Imported "${result.name}" from ${result.ownerName}',
          );
        } else {
          ToastService.showWarning(
            'Imported "${result.name}" but skipped ${skipped.length} '
            'clashing ${skipped.length == 1 ? 'section' : 'sections'}: ${skipped.join(', ')}',
          );
        }
      }
    } catch (e) {
      if (mounted) _showErrorDialog('Error importing timetable: $e');
    }
  }

  Future<String?> _showCreateTimetableDialog() async {
    return AppDialog.input(
      context: context,
      title: 'Create New Timetable',
      hint: 'Enter a name for your timetable',
      confirmLabel: 'Create',
    );
  }

  Future<void> _renameTimetable(Timetable timetable) async {
    final newName = await AppDialog.input(
      context: context,
      title: 'Rename Timetable',
      initialValue: timetable.name,
      hint: 'Timetable Name',
      confirmLabel: 'Rename',
    );

    if (newName != null && newName.isNotEmpty && newName != timetable.name) {
      try {
        await _timetableService.updateTimetableName(timetable.id, newName);
        // Update local state instead of reloading from Firestore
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
    final newName = await AppDialog.input(
      context: context,
      title: 'Duplicate Timetable',
      initialValue: '${timetable.name} (Copy)',
      hint: 'New Timetable Name',
      confirmLabel: 'Duplicate',
    );

    if (newName != null && newName.isNotEmpty) {
      try {
        final duplicatedTimetable = await _timetableService.duplicateTimetable(
          timetable,
          newName,
        );

        setState(() {
          _timetables.add(duplicatedTimetable);
        });
        _applySorting();
      } catch (e) {
        _showErrorDialog('Error duplicating timetable: $e');
      }
    }
  }

  Future<void> _deleteTimetable(Timetable timetable) async {
    if (_sortedTimetables.length <= 1) {
      ToastService.showWarning(
        'This is your only timetable — create another before deleting it.',
      );
      return;
    }

    final confirmed = await AppDialog.confirm(
      context: context,
      title: 'Delete Timetable',
      message:
          'Are you sure you want to delete "${timetable.name}"? This action cannot be undone.',
      confirmLabel: 'Delete',
      isDangerous: true,
    );

    if (confirmed) {
      try {
        await _timetableService.deleteTimetable(timetable.id);
        setState(() {
          _timetables.removeWhere((t) => t.id == timetable.id);
        });
        // Remove from user settings as well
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

    // Update custom sort order in settings
    final newOrder = _sortedTimetables.map((t) => t.id).toList();
    _userSettingsService.updateCustomTimetableOrder(newOrder);
  }

  void _openTimetable(Timetable timetable) {
    Navigator.push(
      context,
      FadeSlidePageRoute(
        page: TimetableEditorScreen(timetableId: timetable.id),
      ),
    ).then((_) => _loadTimetables());
  }

  void _showErrorDialog(String message) {
    ErrorDialog.show(context, message);
  }

  /// `Edited 16 Dec`, with the year only when it isn't this one: `16/12/2026`
  /// sat unlabelled at the end of the stats line and read as one of them.
  String _formatDate(DateTime date) {
    final year = date.year == DateTime.now().year ? '' : ' ${date.year}';
    return 'Edited ${date.day} ${DayConstants.monthNames[date.month]}$year';
  }

  void _showClearAllDialog() async {
    final confirmed = await AppDialog.confirm(
      context: context,
      title: 'Clear All Timetables',
      message:
          'Are you sure you want to delete all ${_sortedTimetables.length} timetables? This action cannot be undone.',
      confirmLabel: 'Clear All',
      isDangerous: true,
    );

    if (confirmed) {
      _clearAllTimetables();
    }
  }

  Future<void> _clearAllTimetables() async {
    try {
      // Show loading indicator
      if (mounted) {
        AppLoadingOverlay.show(context);
      }

      // Delete all timetables
      for (var timetable in _sortedTimetables) {
        await _timetableService.deleteTimetable(timetable.id);
        // Also remove from user settings if using custom order
        await _userSettingsService.removeTimetableSettings(timetable.id);
      }

      // Close loading dialog
      if (mounted) {
        Navigator.of(context).pop();
      }

      // Reload timetables
      await _loadTimetables();

      // Show success message
      if (mounted) {
        ToastService.showSuccess('All timetables have been cleared');
      }
    } catch (e) {
      // Close loading dialog if still open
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
            // If item not in custom order, put it at the end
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

  Future<void> _showSortDialog() async {
    // Ensure user settings are initialized
    if (_userSettingsService.userSettings == null) {
      await _userSettingsService.initializeSettings();
    }

    final currentSort = _userSettingsService.sortOrder;

    if (!mounted) return;

    final scheme = Theme.of(context).colorScheme;
    AppDialog.adaptive(
      context: context,
      title: 'Sort Timetables',
      icon: Icons.sort,
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children:
              TimetableListSortOrder.values.map((sortOrder) {
                final isSelected = currentSort == sortOrder;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Material(
                    color:
                        isSelected
                            ? scheme.primaryContainer.withValues(alpha: 0.5)
                            : Colors.transparent,
                    borderRadius: AppDesign.buttonBorderRadius(context),
                    child: InkWell(
                      borderRadius: AppDesign.buttonBorderRadius(context),
                      onTap: () async {
                        final navigator = Navigator.of(context);
                        await _userSettingsService.updateSortOrder(sortOrder);
                        navigator.pop();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _getSortIcon(sortOrder),
                              size: 20,
                              color:
                                  isSelected
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _getSortOrderName(sortOrder),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight:
                                      isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                  color:
                                      isSelected
                                          ? scheme.primary
                                          : scheme.onSurface,
                                ),
                              ),
                            ),
                            if (isSelected)
                              Icon(
                                Icons.check_rounded,
                                size: 20,
                                color: scheme.primary,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
        ),
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }

  String _getSortOrderName(TimetableListSortOrder sortOrder) {
    switch (sortOrder) {
      case TimetableListSortOrder.dateCreatedAsc:
        return 'Date Created (Oldest First)';
      case TimetableListSortOrder.dateCreatedDesc:
        return 'Date Created (Newest First)';
      case TimetableListSortOrder.dateModifiedAsc:
        return 'Date Modified (Oldest First)';
      case TimetableListSortOrder.dateModifiedDesc:
        return 'Date Modified (Newest First)';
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
        InkWell(
          onTap: () => setState(() => _archivesExpanded = !_archivesExpanded),
          borderRadius: AppDesign.borderRadiusSm,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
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
                      color: scheme.onSurface.withValues(alpha: 0.5),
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

  Future<void> _openTimetableFromCard(
    Timetable timetable,
    BuildContext cardContext,
  ) async {
    final box = cardContext.findRenderObject() as RenderBox?;
    final rect =
        box != null
            ? box.localToGlobal(Offset.zero) & box.size
            : Offset.zero & MediaQuery.sizeOf(context);
    final scheme = Theme.of(context).colorScheme;
    await Navigator.push<bool>(
      context,
      ExpandPageRoute(
        page: TimetableEditorScreen(
          timetableId: timetable.id,
          initialTimetable: timetable,
        ),
        sourceRect: rect,
        sourceColor: scheme.surface,
        sourceBorderRadius: AppDesign.borderRadiusXl,
      ),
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
    final actions = Wrap(
      spacing: 4,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton.icon(
          key: TutorialKeys.importCodeBtn,
          onPressed: _importFromShareCode,
          icon: const Icon(Icons.download_outlined, size: 18),
          label: const Text('Import'),
        ),
        TextButton.icon(
          key: TutorialKeys.compareBtn,
          onPressed:
              () => AppTools.of(
                AppTool.compareTimetables,
              ).pushOn(Navigator.of(context)),
          icon: const Icon(Icons.compare_arrows_rounded, size: 18),
          label: const Text('Compare'),
        ),
        const ConnectAiButton(),
        const SizedBox(width: 4),
        FilledButton.icon(
          key: TutorialKeys.newTimetableBtn,
          onPressed: _createNewTimetable,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('New timetable'),
        ),
      ],
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final title = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$count saved ${count == 1 ? 'plan' : 'plans'}',
                        style: Theme.of(
                          context,
                        ).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.45,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Open a plan to edit its courses and weekly schedule.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  );
                  if (constraints.maxWidth < 640) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [title, const SizedBox(height: 14), actions],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: title),
                      const SizedBox(width: 20),
                      actions,
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: AppDesign.cardBorderRadius(context),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: .75),
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final sort = TextButton.icon(
                      onPressed: _showSortDialog,
                      icon: Icon(
                        _getSortIcon(_userSettingsService.sortOrder),
                        size: 17,
                      ),
                      label: Text(
                        _getSortOrderName(_userSettingsService.sortOrder),
                      ),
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
                          CampusSelectorWidget(
                            onCampusChanged: _onCampusChanged,
                          ),
                          const SizedBox(height: 4),
                          sort,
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
                      ],
                    );
                  },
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
      onOpen: (cardContext) => _openTimetableFromCard(timetable, cardContext),
      onInsights: () => TimetableInsightsSheet.show(context, timetable),
      onRename: () => _renameTimetable(timetable),
      onDuplicate: () => _duplicateTimetable(timetable),
      onDelete: () => _deleteTimetable(timetable),
    );
  }

  Widget _buildLibraryFooter() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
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
                        'Create a plan, add courses, and shape your first week.',
                    actionLabel: 'New timetable',
                    actionIcon: Icons.add_rounded,
                    onAction: _createNewTimetable,
                  ),
                )
              else
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () {
                      ResponsiveService.triggerHeavyFeedback(context);
                      _showClearAllDialog();
                    },
                    icon: Icon(
                      Icons.delete_sweep_outlined,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    label: Text(
                      'Clear all plans',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
              if (_archivedSemesters.isNotEmpty || _pastTermCount > 0) ...[
                const SizedBox(height: 8),
                _buildArchivedSection(),
              ],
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
              body: ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerLowest,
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
