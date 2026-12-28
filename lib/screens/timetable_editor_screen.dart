import 'package:flutter/material.dart';
import '../models/timetable.dart';
import '../services/core/timetable_service.dart';
import '../services/ui/toast_service.dart';
import '../services/ui/secure_logger.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/timetable_changes_dialog.dart';
import 'home_screen.dart';

@visibleForTesting
bool canApplyBackgroundTimetableRefresh({
  required Timetable? currentTimetable,
  required Timetable? timetableAtRequestStart,
  required bool hasUnsavedChanges,
}) {
  return !hasUnsavedChanges &&
      identical(currentTimetable, timetableAtRequestStart);
}

class TimetableEditorScreen extends StatefulWidget {
  final String timetableId;
  final Timetable? initialTimetable;

  final ({String code, String id})? initialRepair;

  const TimetableEditorScreen({
    super.key,
    this.initialRepair,
    required this.timetableId,
    this.initialTimetable,
  });

  @override
  State<TimetableEditorScreen> createState() => _TimetableEditorScreenState();
}

class _TimetableEditorScreenState extends State<TimetableEditorScreen> {
  final TimetableService _timetableService = TimetableService();
  final _editorKey = GlobalKey<HomeScreenState>();
  Timetable? _timetable;
  bool _isLoading = true;
  bool _hasUnsavedChanges = false;

  /// Counts edits. They mutate [_timetable] in place, so without this a
  /// background refresh could replace an edited, saved timetable with an older
  /// copy.
  int _edits = 0;

  /// The official changes arrived while there were edits, so they wait for the
  /// save.
  bool _refreshAfterSave = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialTimetable;
    if (initial != null) {
      // Edited in place, and the library's list holds the original: without
      // its own lists, discarded edits would stay on the card.
      _timetable = initial.copyWith(
        selectedSections: List.of(initial.selectedSections),
        clashWarnings: List.of(initial.clashWarnings),
      );
      _isLoading = false;
      _refreshCoursesInBackground();
    } else {
      _loadTimetable();
    }
  }

  Future<void> _refreshCoursesInBackground() async {
    final timetableAtRequestStart = _timetable;
    final editsAtRequestStart = _edits;
    try {
      final fresh = await _timetableService.getTimetableById(
        widget.timetableId,
      );
      if (fresh != null &&
          mounted &&
          canApplyBackgroundTimetableRefresh(
            currentTimetable: _timetable,
            timetableAtRequestStart: timetableAtRequestStart,
            hasUnsavedChanges:
                _hasUnsavedChanges || _edits != editsAtRequestStart,
          )) {
        setState(() => _timetable = fresh);
        TimetableChangesNotice.notify(context, fresh.reconciliation);
      } else if (fresh != null && mounted) {
        if (_hasUnsavedChanges) {
          _refreshAfterSave = true;
        } else {
          _refreshCoursesInBackground();
        }
        SecureLogger.info(
          'TIMETABLES',
          'Put off the background refresh because the timetable was edited',
        );
      }
    } catch (e) {
      SecureLogger.warning('TIMETABLES', 'Background course refresh failed', {
        'error': e.toString(),
      });
    }
  }

  Future<void> _loadTimetable() async {
    try {
      final timetable = await _timetableService.getTimetableById(
        widget.timetableId,
      );
      if (!mounted) return;
      if (timetable != null) {
        setState(() {
          _timetable = timetable;
          _isLoading = false;
        });
        TimetableChangesNotice.notify(context, timetable.reconciliation);
      } else {
        if (mounted) {
          Navigator.pop(context);
          ToastService.showError('Timetable not found');
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        SecureLogger.error('UI', 'Error loading timetable', e);
        ToastService.showError(
          'Couldn\'t open that timetable. Check your connection and try again.',
        );
      }
    }
  }

  void _onUnsavedChangesChanged(bool hasChanges) {
    if (hasChanges) _edits++;
    setState(() {
      _hasUnsavedChanges = hasChanges;
    });
    if (!hasChanges && _refreshAfterSave) {
      _refreshAfterSave = false;
      _refreshCoursesInBackground();
    }
  }

  Future<bool> _showUnsavedChangesDialog() async {
    return AppDialog.confirmLeave(
      context: context,
      message: 'This timetable has changes you haven\'t saved.',
      onDiscard: () => _editorKey.currentState?.editor.discardDraft(),
      save: () async {
        final editor = _editorKey.currentState;
        return editor != null && await editor.saveTimetable();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: TimetableListSkeleton());
    }

    if (_timetable == null) {
      return Scaffold(
        body: EmptyStateWidget(
          icon: Icons.search_off,
          title: 'Timetable not found',
          subtitle: 'It may have been deleted or moved.',
          actionLabel: 'Go Back',
          actionIcon: Icons.arrow_back,
          onAction: () => Navigator.of(context).pop(),
        ),
      );
    }

    return PopScope(
      canPop: !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;

        // Only show dialog if there are actual unsaved changes
        if (_hasUnsavedChanges) {
          final navigator = Navigator.of(context);
          final shouldPop = await _showUnsavedChangesDialog();
          if (shouldPop && navigator.canPop()) {
            navigator.pop();
          }
        }
      },
      child: HomeScreen(
        key: _editorKey,
        timetable: _timetable!,
        initialRepair: widget.initialRepair,
        onUnsavedChangesChanged: _onUnsavedChangesChanged,
      ),
    );
  }
}
