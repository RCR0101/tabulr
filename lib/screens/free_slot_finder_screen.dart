import '../models/admin_todo.dart' show countOf;
import '../services/data/student_features.dart';
import '../services/data/student_plan_sync.dart';
import '../widgets/plan_sync_status.dart';
import 'dart:convert';
import '../utils/app_routes.dart';
import '../services/ui/native_share.dart';
import '../services/core/plan_journal.dart';
import '../services/data/timetable_sharing_service.dart';
import '../services/data/availability.dart';
import 'package:flutter/material.dart';
import '../models/timetable.dart';
import '../models/course.dart';
import '../models/calendar_event.dart';
import '../services/data/auth_service.dart';
import '../services/data/calendar_prefs_service.dart';
import '../services/data/config_service.dart';
import '../services/core/timetable_service.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/toast_service.dart';
import '../constants/app_constants.dart';
import '../utils/design_constants.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/timetable/weekly_event_dialog.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/share_timetable_dialog.dart';
import '../widgets/shared_week_grid.dart';
import '../widgets/command_palette.dart';
import '../widgets/app_destinations.dart';
import '../widgets/tutorial_service.dart';
import '../utils/page_info_helper.dart';

part 'study_groups.dart';

/// Up to three times when nobody in [busy] has a class. Each set holds the
/// hours one person is busy, as `<day index>-<hour>`. A gap between classes comes
/// first, as everyone is on campus then; days with no classes are left out.
List<({int day, int from, int to})> bestSharedTimes(
  List<Set<String>> busy, {
  required int days,
  required List<int> hours,
}) {
  final found = <({int day, int from, int to, bool gap})>[];
  for (var day = 0; day < days; day++) {
    final taken = [
      for (final h in hours)
        if (busy.any((b) => b.contains('$day-$h'))) h,
    ];
    if (taken.isEmpty) continue;
    int? from;
    for (final h in [...hours, hours.last + 1]) {
      final free = h <= hours.last && !taken.contains(h);
      if (free) {
        from ??= h;
      } else if (from != null) {
        found.add((
          day: day,
          from: from,
          to: h - 1,
          gap: from > taken.first && h - 1 < taken.last,
        ));
        from = null;
      }
    }
  }
  found.sort((a, b) {
    if (a.gap != b.gap) return a.gap ? -1 : 1;
    final longer = (b.to - b.from).compareTo(a.to - a.from);
    return longer != 0 ? longer : a.day.compareTo(b.day);
  });
  return [for (final f in found.take(3)) (day: f.day, from: f.from, to: f.to)];
}

class FreeSlotFinderScreen extends StatefulWidget {
  const FreeSlotFinderScreen({super.key});

  @override
  State<FreeSlotFinderScreen> createState() => _FreeSlotFinderScreenState();
}

class _FreeSlotFinderScreenState extends State<FreeSlotFinderScreen> with WatchStudentFeatures {
  final TimetableService _timetableService = TimetableService();
  final AuthService _authService = AuthService();
  final CalendarPrefsService _calendarPrefsService = CalendarPrefsService();
  List<Timetable> _myTimetables = [];
  final List<_SlotSource> _sources = [];
  bool _isLoading = true;
  bool _loadFailed = false;

  // Selection state
  int? _selDayIdx;
  int? _selStartHour;
  int? _selEndHour;

  static const _days = [
    DayOfWeek.M, DayOfWeek.T, DayOfWeek.W,
    DayOfWeek.Th, DayOfWeek.F, DayOfWeek.S,
  ];
  static const _dayLabels = DayConstants.shortLabels;
  List<int> get _hours => SharedWeekGrid.hoursFor(_sources.map((s) => s.busySlots));

  @override
  void initState() {
    super.initState();
    _loadTimetables().then((_) {
      if (!mounted) return;
      final code = AppRoutes.pendingAvailability;
      AppRoutes.pendingAvailability = null;
      if (code != null) _addAvailability(code);
    });
    _registerPaletteActions();
  }

  @override
  void dispose() {
    CommandPaletteActions.unregister(DrawerScreen.freeSlotFinder);
    super.dispose();
  }

  @override
  void featuresChanged() {
    if (!StudentFeature.links.enabled && _sources.any((s) => s.hosted)) {
      _sources.removeWhere((s) => s.hosted);
      _clearSelection();
    }
    super.featuresChanged();
  }

  void _registerPaletteActions() {
    CommandPaletteActions.register(DrawerScreen.freeSlotFinder, () => [
      if (StudentFeature.links.enabled) CommandPaletteEntry(
        label: 'Add from code',
        subtitle: "Add a friend's timetable using their code",
        icon: Icons.download,
        category: CommandCategory.context,
        onSelect: _addFromCode,
      ),
      if (_selDayIdx != null)
        CommandPaletteEntry(
          label: 'Create event',
          subtitle: 'Save this slot to your calendar',
          icon: Icons.event,
          category: CommandCategory.context,
          onSelect: _createEventFromSelection,
        ),
      if (_selDayIdx != null)
        CommandPaletteEntry(
          label: 'Clear selection',
          subtitle: 'Deselect all slots',
          icon: Icons.clear,
          category: CommandCategory.context,
          onSelect: _clearSelection,
        ),
    ]);
  }

  Future<void> _loadTimetables() async {
    try {
      final timetables = await _timetableService.getAllTimetables();
      final mine = await startingTimetable(timetables);
      if (!mounted) return;
      setState(() {
        _myTimetables = timetables;
        _isLoading = false;
        _loadFailed = false;
      });
      if (mine != null && mine.selectedSections.isNotEmpty) _addMyTimetable(mine);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadFailed = true;
      });
    }
  }

  void _addMyTimetable(Timetable tt) {
    if (_sources.any((s) => s.id == tt.id)) return;
    // A picked slot may not be free for the new person.
    _clearSelection();
    setState(() {
      _sources.add(_SlotSource(
        id: tt.id, kind: "mine",
        name: tt.name,
        busySlots: _extractBusySlots(tt.selectedSections),
        color: _nextColor(),
      ));
    });
  }

  Future<void> _addFromCode() async {
    final result = await ImportTimetableDialog.show(
      context,
      problemWith: (s) => s.importProblem(null, ConfigService().currentTerm),
    );
    if (result == null || !mounted) return;
    final label = '${result.name} (${result.ownerName})';
    if (_sources.any((s) => s.id == result.code)) return;
    // A picked slot may not be free for the new person.
    _clearSelection();
    setState(() {
      _sources.add(_SlotSource(
        id: result.code,
        name: label,
        busySlots: _extractBusySlots(result.sections),
        color: _nextColor(),
      ));
    });
  }

  Set<String> _extractBusySlots(List<SelectedSection> sections) {
    final busy = <String>{};
    for (final sel in sections) {
      for (final entry in sel.section.schedule) {
        for (final day in entry.days) {
          for (final hour in entry.hours) {
            busy.add('${day.index}-$hour');
          }
        }
      }
    }
    return busy;
  }

  /// The first colour nobody has, so removing someone never doubles one up.
  Color _nextColor() {
    final palette = AppDesign.timetableColors(context);
    final used = {for (final s in _sources) s.color};
    return palette.firstWhere(
      (c) => !used.contains(c),
      orElse: () => palette[_sources.length % palette.length],
    );
  }

  Map<String, List<_SlotSource>> _computeBusyMap() {
    final allBusy = <String, List<_SlotSource>>{};
    for (final source in _sources) {
      for (final slot in source.busySlots) {
        allBusy.putIfAbsent(slot, () => []).add(source);
      }
    }
    return allBusy;
  }

  bool _isSlotFree(Map<String, List<_SlotSource>> busyMap, int dayIdx, int hour) {
    final key = '${_days[dayIdx].index}-$hour';
    return (busyMap[key] ?? []).isEmpty;
  }

  bool _isInSelection(int dayIdx, int hour) {
    if (_selDayIdx == null || _selDayIdx != dayIdx) return false;
    if (_selEndHour != null) {
      final lo = _selStartHour! < _selEndHour! ? _selStartHour! : _selEndHour!;
      final hi = _selStartHour! > _selEndHour! ? _selStartHour! : _selEndHour!;
      return hour >= lo && hour <= hi;
    }
    return hour == _selStartHour;
  }

  void _onSlotTap(int dayIdx, int hour, Map<String, List<_SlotSource>> busyMap) {
    if (!_isSlotFree(busyMap, dayIdx, hour)) return;

    setState(() {
      if (_selDayIdx == null || _selStartHour == null) {
        // First tap — start selection
        _selDayIdx = dayIdx;
        _selStartHour = hour;
        _selEndHour = null;
      } else if (_selDayIdx == dayIdx && _selEndHour == null) {
        if (hour == _selStartHour) {
          // Tapped same slot again — confirm single slot
          _selEndHour = hour;
          return;
        }
        // Second tap on same day — check all slots in range are free
        final lo = _selStartHour! < hour ? _selStartHour! : hour;
        final hi = _selStartHour! > hour ? _selStartHour! : hour;
        for (int h = lo; h <= hi; h++) {
          if (!_isSlotFree(busyMap, dayIdx, h)) {
            ToastService.showWarning('Someone is busy in between. Pick a different end time.');
            return;
          }
        }
        _selEndHour = hour;
      } else {
        // Different day or already have a range — restart
        _selDayIdx = dayIdx;
        _selStartHour = hour;
        _selEndHour = null;
      }
    });
  }

  void _appendGroup(List<_SlotSource> group, {bool replace = false}) {
    if (!StudentFeature.links.enabled && group.any((s) => s.hosted)) return;
    _clearSelection();
    setState(() {
      if (replace) _sources.clear();
      for (final s in group) {
        if (_sources.any((p) => p.id == s.id)) continue;
        _sources.add(_SlotSource(id: s.id, name: s.name, busySlots: s.busySlots,
            color: _nextColor(), kind: s.kind));
      }
    });
  }

  void _clearSelection() {
    setState(() {
      _selDayIdx = null;
      _selStartHour = null;
      _selEndHour = null;
    });
  }

  int get _rangeStart {
    if (_selStartHour == null) return 0;
    if (_selEndHour == null) return _selStartHour!;
    return _selStartHour! < _selEndHour! ? _selStartHour! : _selEndHour!;
  }

  int get _rangeEnd {
    if (_selStartHour == null) return 0;
    if (_selEndHour == null) return _selStartHour!;
    return _selStartHour! > _selEndHour! ? _selStartHour! : _selEndHour!;
  }

  String get _selectionLabel {
    if (_selDayIdx == null || _selStartHour == null) return '';
    final day = _dayLabels[_selDayIdx!];
    if (_selEndHour == null) {
      final time = FreeSlotRange(_selStartHour!, _selStartHour!).start;
      return '$day ${CalendarEvent.formatTime(time)}. Tap another slot to extend';
    }
    final range = FreeSlotRange(_rangeStart, _rangeEnd);
    return '$day ${range.label} (${range.duration} ${range.duration == 1 ? 'hour' : 'hours'})';
  }

  Future<void> _createEventFromSelection() async {
    if (_selDayIdx == null || _selStartHour == null) return;

    final lo = _rangeStart;
    final hi = _rangeEnd;
    final day = _days[_selDayIdx!];
    final dayLabel = _dayLabels[_selDayIdx!];
    final range = FreeSlotRange(lo, hi);
    final owner = _authService.userDocId;
    final title = await showWeeklyEventDialog(context, dayLabel: dayLabel, range: range);
    if (owner != _authService.userDocId) return;
    if (title == null || title.isEmpty || !mounted) return;

    final event = CalendarEvent(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: title,
      type: 'custom',
      day: day,
      hour: lo,
      durationHours: range.duration,
      startTime: range.start,
      endTime: range.end,
    );

    try {
      await _saveEventToCalendar(event);
      if (mounted) {
        ToastService.showSuccess('Added "$title" to calendar');
        _clearSelection();
      }
    } catch (e) {
      if (mounted) ToastService.showError('Couldn\'t add event');
    }
  }

  Future<void> _saveEventToCalendar(CalendarEvent event) async {
    final uid = _authService.userDocId;
    if (uid == null) throw Exception('Not authenticated');

    await _calendarPrefsService.addEvent(uid, event);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isMobile = ResponsiveService.isMobile(context);

    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: 'Free Time',
        actions: [PageInfoHelper.infoButton(context, PageInfoHelper.freeSlotFinder, key: TutorialKeys.infoFreeSlot)],
      ),
      body: _isLoading
          ? const CalendarSkeleton()
          : SingleChildScrollView(
              padding: EdgeInsets.all(isMobile ? 12 : 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!StudentFeature.links.enabled)
                        const Text('Shared links are paused. You can still compare your own timetables.'),
                      _buildSourceSelector(),
                      const SizedBox(height: 16),
                      if (_sources.isNotEmpty) ...[
                        if (_sources.length > 1) ...[
                          _buildBestTimes(scheme),
                          const SizedBox(height: 16),
                        ],
                        if (isMobile && _selStartHour != null) ...[
                          _buildSelectionBar(scheme),
                          const SizedBox(height: 12),
                        ],
                        _buildLegend(scheme),
                        const SizedBox(height: 12),
                        _buildGrid(isMobile),
                        if (!isMobile && _selStartHour != null) ...[
                          const SizedBox(height: 12),
                          _buildSelectionBar(scheme),
                        ],
                      ] else
                        _buildHint(scheme),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildSourceSelector() {
    final remaining = _myTimetables.where((tt) => !_sources.any((s) => s.id == tt.id));
    final canInvite = StudentFeature.links.enabled;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppDesign.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Whose timetables?', style: Theme.of(context).textTheme.titleMedium),
          if (_sources.every((s) => s.kind == 'mine') && canInvite)
            const Text('Add a friend’s timetable or busy hours using their Tabulr link.'),
          if (_sources.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(spacing: 8, runSpacing: 4, children: [
                for (final s in _sources) InputChip(
                  avatar: CircleAvatar(backgroundColor: s.color, radius: 6),
                  label: Text(s.name, overflow: TextOverflow.ellipsis),
                  deleteButtonTooltipMessage: 'Remove ${s.name}',
                  onDeleted: () {
                    _clearSelection();
                    setState(() => _sources.remove(s));
                  },
                ),
              ]),
            ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            MenuAnchor(
              builder: (_, menu, _) => FilledButton.icon(
                onPressed: !canInvite && remaining.isEmpty
                    ? null
                    : () => menu.isOpen ? menu.close() : menu.open(),
                icon: const Icon(Icons.add),
                label: const Text('Add schedule'),
              ),
              menuChildren: [
                if (canInvite) ...[
                  MenuItemButton(
                    onPressed: _addFromCode,
                    leadingIcon: const Icon(Icons.person_add_alt_1_rounded),
                    child: const Text('Add a friend'),
                  ),
                  MenuItemButton(
                    onPressed: _pasteAvailability,
                    leadingIcon: const Icon(Icons.link),
                    child: const Text('Availability link'),
                  ),
                ],
                for (final tt in remaining)
                  MenuItemButton(
                    leadingIcon: const Icon(Icons.calendar_view_week_outlined),
                    onPressed: () => _addMyTimetable(tt),
                    child: Text(tt.name),
                  ),
              ],
            ),
            TextButton.icon(onPressed: _groups, icon: const Icon(Icons.groups_outlined), label: const Text('Study groups')),
          ]),
        ],
      ),
    );
  }

  Widget _buildBestTimes(ColorScheme scheme) {
    final best = bestSharedTimes(
      [for (final s in _sources) s.busySlots],
      days: _days.length,
      hours: _hours,
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppDesign.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            best.isNotEmpty
                ? 'Good times for everyone'
                : _sources.every((s) => s.busySlots.isEmpty)
                ? 'No classes in these timetables yet'
                : 'No shared free time in class hours',
            style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurface),
          ),
          if (best.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in best)
                  ActionChip(
                    avatar: Icon(Icons.schedule_rounded, size: 16, color: scheme.primary),
                    label: Text(
                      '${_dayLabels[t.day]} ${FreeSlotRange(t.from, t.to).label}',
                    ),
                    onPressed: () => setState(() {
                      _selDayIdx = t.day;
                      _selStartHour = t.from;
                      _selEndHour = t.to;
                    }),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLegend(ColorScheme scheme) {
    final green = AppDesign.success(context);
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        _legendItem(
          green.withValues(alpha: 0.16),
          _sources.length > 1 ? 'Everyone free, tap to pick' : 'Free, tap to pick',
          icon: Icon(Icons.add_rounded, size: 14, color: green),
        ),
        // In the order of a tile's stripes.
        for (final s in _sources) _legendItem(s.color, '${s.name} has class'),
      ],
    );
  }

  Widget _legendItem(Color fill, String label, {Widget? icon}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: AppDesign.borderRadiusXs,
          ),
          child: icon,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppDesign.muted(context),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSelectionBar(ColorScheme scheme) {
    final hasRange = _selEndHour != null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.3),
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(_selectionLabel, style: Theme.of(context).textTheme.titleSmall),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          IconButton(tooltip: 'Share proposed time', icon: const Icon(Icons.ios_share),
              onPressed: () => shareText('Study break on ${_dayLabels[_selDayIdx!]} · ${FreeSlotRange(_rangeStart, _rangeEnd).label} IST?')),
          IconButton(tooltip: 'Cancel', onPressed: _clearSelection, icon: const Icon(Icons.close)),
          if (hasRange)
            Semantics(
              label: 'Create event',
              button: true,
              child: FilledButton.icon(
                onPressed: _createEventFromSelection,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Create event'),
              ),
            ),
        ]),
      ]),
    );
  }

  Widget _buildGrid(bool isMobile) => SharedWeekGrid(
    people: [
      for (final s in _sources) (name: s.name, color: s.color, busy: s.busySlots),
    ],
    isPicked: _isInSelection,
    onTap: (day, hour) => _onSlotTap(day, hour, _computeBusyMap()),
    daysAcross: isMobile,
  );

  Widget _buildHint(ColorScheme scheme) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: AppDesign.cardDecoration(context),
      child: Column(
        children: [
          Icon(Icons.group, size: 48, color: scheme.onSurface.withValues(alpha: 0.2)),
          const SizedBox(height: 12),
          Text(
            _loadFailed
                ? "Couldn't load your timetables. Check your connection, then try again."
                : _myTimetables.isEmpty
                ? 'Your own free hours show here once you have a timetable'
                : 'Choose Add schedule to see your own free hours',
            style: TextStyle(color: scheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          if (_loadFailed)
            TextButton(onPressed: _loadTimetables, child: const Text('Try again')),
        ],
      ),
    );
  }
}

class _SlotSource {
  /// The timetable's id, or the code it was shared under.
  final String id;
  final String name;
  final Set<String> busySlots;
  final Color color;

  final String kind;
  // Assistant-generated plans contain the selections in the URL.
  bool get hosted => kind != 'mine' && !id.contains('.');
  _SlotSource({this.kind = "share", required this.id, required this.name, required this.busySlots, required this.color});
}
