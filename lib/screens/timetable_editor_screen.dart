import 'dart:async';

import 'package:flutter/material.dart';
import '../models/course.dart' show WeekHour;
import '../models/timetable.dart';
import '../services/core/timetable_service.dart';
import '../services/ui/toast_service.dart';
import '../services/ui/secure_logger.dart';
import '../utils/app_routes.dart';
import '../utils/page_transitions.dart';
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
  required bool pageOpenOver,
}) {
  return !hasUnsavedChanges &&
      !pageOpenOver &&
      identical(currentTimetable, timetableAtRequestStart);
}

class TimetableEditorScreen extends StatefulWidget {
  final String timetableId;
  final Timetable? initialTimetable;

  final ({String code, String id})? initialRepair;
  final WeekHour? initialHour;

  /// Goes on to Registration once the timetable is here.
  final bool openRegistration;

  static Route<void> route(
    String id, {
    Timetable? initialTimetable,
    ({String code, String id})? initialRepair,
    WeekHour? initialHour,
    bool openRegistration = false,
  }) {
    final page = TimetableEditorScreen(
      timetableId: id,
      initialTimetable: initialTimetable,
      initialRepair: initialRepair,
      initialHour: initialHour,
      openRegistration: openRegistration,
    );
    final settings = RouteSettings(name: AppRoutes.timetablePath(id));
    // From its card it grows out of it.
    return initialTimetable == null
        ? FadeSlidePageRoute<void>(page: page, settings: settings)
        : ExpandPageRoute<void>(page: page, settings: settings);
  }

  const TimetableEditorScreen({
    super.key,
    this.openRegistration = false,
    this.initialRepair,
    this.initialHour,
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

  /// The official changes arrived while there were edits, or while a page such
  /// as Registration was open over this one, holding the timetable. They wait
  /// for the save, or for the student to come back.
  bool _refreshLater = false;

  Timer? _askAgain;
  int _asked = 0;

  // Asks the route itself: isCurrentOf only catches up on the next frame.
  bool get _pageOpenOver => ModalRoute.of(context)?.isCurrent == false;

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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_pageOpenOver) _refreshIfWaiting();
  }

  void _refreshIfWaiting() {
    if (!_refreshLater || _hasUnsavedChanges || _pageOpenOver) return;
    _refreshLater = false;
    _refreshCoursesInBackground();
  }

  @override
  void dispose() {
    _askAgain?.cancel();
    super.dispose();
  }

  /// Without its course list a timetable has no units and no backups. A busy
  /// server may refuse once and answer a moment later.
  void _askAgainIfEmpty() {
    if (!mounted || _timetable?.availableCourses.isEmpty != true || _asked >= 20) return;
    _askAgain?.cancel();
    _asked++;
    _askAgain = Timer(const Duration(seconds: 5), _refreshCoursesInBackground);
  }

  Future<void> _refreshCoursesInBackground() async {
    final timetableAtRequestStart = _timetable;
    final editsAtRequestStart = _edits;
    try {
      final fresh = await _timetableService.getTimetableById(
        widget.timetableId,
      );
      // An imported timetable has taken this one's place in the editor.
      final shown = _editorKey.currentState?.editor.currentTimetable;
      if (shown != null && shown.id != widget.timetableId) return;
      if (fresh != null &&
          mounted &&
          canApplyBackgroundTimetableRefresh(
            currentTimetable: _timetable,
            timetableAtRequestStart: timetableAtRequestStart,
            hasUnsavedChanges:
                _hasUnsavedChanges || _edits != editsAtRequestStart,
            pageOpenOver: _pageOpenOver,
          )) {
        // Now, not when this rebuilds: a page opened in between would hold the
        // old one.
        _editorKey.currentState?.editor.currentTimetable = fresh;
        setState(() => _timetable = fresh);
        TimetableChangesNotice.notify(context, fresh.reconciliation);
      } else if (fresh != null && mounted) {
        final open = _timetable;
        if (open != null &&
            fresh.replacedRevision != null &&
            open.cloudRevision == fresh.replacedRevision) {
          open.cloudRevision = fresh.cloudRevision;
        }
        _editorKey.currentState?.editor.addCourses(fresh.availableCourses);
        if (_hasUnsavedChanges || _pageOpenOver) {
          _refreshLater = true;
          // Worth knowing now, not only on the way back.
          if (_pageOpenOver) {
            TimetableChangesNotice.notify(context, fresh.reconciliation);
          }
        } else {
          _refreshCoursesInBackground();
        }
        SecureLogger.info(
          'TIMETABLES',
          'Put off the background refresh because the timetable was in use',
        );
      }
    } catch (e) {
      SecureLogger.warning('TIMETABLES', 'Background course refresh failed', {
        'error': e.toString(),
      });
    }
    _askAgainIfEmpty();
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
          ToastService.showError(
            'That timetable did not open. It may have been deleted, or the connection dropped.',
          );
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
    _refreshIfWaiting();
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
        initialHour: widget.initialHour,
        openRegistration: widget.openRegistration,
        onUnsavedChangesChanged: _onUnsavedChangesChanged,
      ),
    );
  }
}
