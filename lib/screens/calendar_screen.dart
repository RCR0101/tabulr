import '../services/data/student_features.dart';
import '../services/data/exam_seating_service.dart';
import 'dart:math' show max, min;
import 'dart:async';
import 'package:flutter/material.dart';
import '../constants/app_constants.dart';
import '../services/ui/responsive_service.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../widgets/calendar/calendar_day_tabs.dart';
import '../widgets/common/shimmer_loading.dart';
import '../services/core/calendar_controller.dart';
import '../services/data/professor_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/config_service.dart';
import '../services/ui/toast_service.dart';
import '../models/calendar_event.dart';
import '../models/academic_calendar_event.dart';
import '../widgets/academic_calendar_list.dart';
import '../utils/datetime_utils.dart';
import '../utils/calendar_period.dart';
import '../utils/design_constants.dart';
import '../widgets/common/short_page.dart';
import '../widgets/timetable/course_palette.dart';
import '../widgets/timetable/editor_exports.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_tappable.dart';
import '../widgets/common/app_button.dart';
import '../utils/page_info_helper.dart';
import '../widgets/tutorial_service.dart';
import '../widgets/command_palette.dart';
import '../widgets/app_destinations.dart';
import '../widgets/app_shell.dart';
import 'course_screen.dart';
import '../widgets/common/app_dropdown.dart';
import '../widgets/calendar/calendar_day_items.dart';
import '../widgets/calendar/calendar_item.dart';
import '../widgets/calendar/calendar_blocks.dart';
import '../widgets/calendar/add_event_dialog.dart';

part 'calendar_week.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, this.source});

  /// Lets tests fill the calendar without Firebase.
  final CalendarSource? source;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> with WatchStudentFeatures {
  final ProfessorService _professorService = ProfessorService();
  final ConfigService _config = ConfigService();
  late final CalendarController _calendar = CalendarController(widget.source)
    ..addListener(_changed);

  int _mobileDayIndex = calendarDayIndex(DateTime.now()); // 0=Mon, 5=Sat

  bool _seatingOn = StudentFeature.seating.enabled;
  @override
  void featuresChanged() {
    final enabled = StudentFeature.seating.enabled;
    if (enabled == _seatingOn) return;
    _seatingOn = enabled;
    ExamSeatingService().forgetAccount();
    _calendar.clearSeating();
    if (enabled) unawaited(_calendar.load());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    unawaited(_calendar.load());
    unawaited(_professorService.loadProfessors());
    CommandPaletteActions.register(
      DrawerScreen.calendar,
      () => [
        CommandPaletteEntry(
          label: 'Add event',
          subtitle: 'Add a custom calendar event',
          icon: Icons.add,
          category: CommandCategory.context,
          onSelect: _addEvent,
        ),
        CommandPaletteEntry(
          label: 'Academic dates',
          subtitle: 'Holidays, deadlines and exam windows',
          icon: Icons.event_note,
          category: CommandCategory.context,
          onSelect: _showAcademicCalendar,
        ),
      ],
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Runs when the tab is shown again: the shell turns tickers off behind it.
    if (TickerMode.valuesOf(context).enabled && _calendar.isStale) {
      _calendar.load();
    }
  }

  /// Exam dates and rooms come from this term's data for the campus the app is
  /// set to, so they say nothing about a timetable from anywhere else.
  bool get _examsMatchTimetable {
    final t = _calendar.selected;
    return t != null &&
        t.campus == CampusService.currentCampus &&
        !ConfigService().isPastTerm(t.term);
  }

  @override
  void dispose() {
    _calendar.dispose();
    CommandPaletteActions.unregister(DrawerScreen.calendar);
    super.dispose();
  }

  Future<void> _onTimetableChanged(Timetable? timetable) async {
    if (timetable == null) return;

    final clashes = _calendar.clashesWith(timetable);
    if (clashes.isNotEmpty) {
      final proceed = await AppDialog.adaptive<bool>(
        context: context,
        title: 'Schedule clash',
        icon: Icons.warning_amber,
        iconColor: AppDesign.warning(context),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('This timetable clashes with your custom events:'),
            const SizedBox(height: 12),
            ...clashes
                .take(5)
                .map(
                  (c) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.warning_amber,
                          size: 16,
                          color: AppDesign.warning(context),
                        ),
                        const SizedBox(width: AppDesign.spacingSm),
                        Expanded(
                          child: Text(c, style: const TextStyle(fontSize: 13)),
                        ),
                      ],
                    ),
                  ),
                ),
            if (clashes.length > 5)
              Text(
                '...and ${clashes.length - 5} more',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface.withValues(
                    alpha: AppDesign.opacityMedium,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.ghost,
            onTap: () => Navigator.pop(context, false),
          ),
          AppButton(
            label: 'Switch anyway',
            onTap: () => Navigator.pop(context, true),
          ),
        ],
      );

      if (proceed != true) return;
    }

    _calendar.select(timetable);
  }

  void _goToToday() {
    final today = DateTime.now();
    _mobileDayIndex = calendarDayIndex(today);
    _calendar.showWeek(today);
  }

  Future<void> _editStudentId() async {
    final result = await AppDialog.input(
      context: context,
      title: 'Student ID',
      initialValue: _calendar.studentId,
      hint: 'e.g. 2021A7PS0001H',
      confirmLabel: 'Save',
    );

    if (result != null && result.isNotEmpty) {
      if (!await _calendar.setStudentId(result.toUpperCase())) {
        ToastService.showError('Could not save your student ID');
      }
    }
  }

  // --- Custom event management ---

  Future<void> _addEvent() async {
    // Search actions offers this even while the page has nothing to add to.
    if (!_calendar.canEdit) {
      ToastService.showInfo(
        _calendar.loadFailed
            ? "Your calendar didn't load, so nothing can be added yet. Try again."
            : 'Your calendar is still loading. Try again in a moment.',
      );
      return;
    }
    final result = await AppDialog.open<CalendarEvent>(
      context: context,
      builder:
          (_) => AddEventDialog(
            professorService: _professorService,
            initialDay: _bitsDayFor(_mobileDayIndex) ?? DayOfWeek.M,
            selectedTimetable: _calendar.selected,
            existingEvents: _calendar.events,
          ),
    );

    if (result != null) _calendar.addEvent(result);
  }

  void _deleteEvent(CalendarEvent event) {
    _calendar.deleteEvent(event);
    ToastService.showSuccess('Event removed');
  }

  void _cancelAllWeek(CalendarItem item) => switch (item) {
    CalendarItem(type: CalendarItemType.classSlot) =>
      _calendar.cancelCourse(item.title),
    CalendarItem(type: CalendarItemType.customEvent, :final event?) =>
      _calendar.cancelEvent(event),
    _ => _calendar.cancelSlot(item.slotKey),
  };

  /// The [DayOfWeek] for a 0-based week-column index, or null for Sunday
  /// (index 6), which the enum has no value for. The week runs Mon(0)…Sun(6).
  static DayOfWeek? _bitsDayFor(int index) => calendarDayForIndex(index);

  /// The whole semester's holidays, deadlines and exam windows in one list.
  void _showAcademicCalendar() {
    showAcademicCalendarSheet(
      context,
      campusId: _calendar.selected?.campus.code,
    );
  }

  bool get _canSync =>
      (_calendar.selected?.selectedSections.isNotEmpty ?? false) &&
      !ConfigService().isPastTerm(_calendar.selected?.term) &&
      !ConfigService().calendarFeedsOff;

  void _syncCalendar() => showLiveCalendarLink(context, _calendar.selected);

  CalendarDayItems get _dayItems => CalendarDayItems(
    calendar: _calendar,
    config: _config,
    showExams: _examsMatchTimetable,
    courseColor: _courseColor,
    categoryColor: (category) => academicCategoryColor(context, category),
    announcementColor: AppDesign.warning(context),
    scheme: Theme.of(context).colorScheme,
  );

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Color _courseColor(String code) => CoursePalette.forSections(
    context,
    _calendar.selected?.selectedSections ?? const [],
  ).colorFor(code);

  String _dayLabel(DayOfWeek d) => getDayName(d, abbreviated: true);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: 'Calendar',
        actions: [
          PageInfoHelper.infoButton(
            context,
            PageInfoHelper.calendar,
            key: TutorialKeys.infoCalendar,
          ),
          const SizedBox(width: AppDesign.spacingSm),
        ],
      ),
      body:
          _calendar.isLoading
              ? const CalendarSkeleton()
              : _calendar.loadFailed
              ? EmptyStateWidget(
                icon: Icons.cloud_off_outlined,
                title: "Couldn't load your calendar",
                subtitle: 'Check your connection and try again.',
                actionLabel: 'Try again',
                actionIcon: Icons.refresh,
                onAction: _calendar.load,
              )
              : LayoutBuilder(
                builder: (context, constraints) {
                  final compact =
                      constraints.maxWidth <
                      900 *
                          (MediaQuery.textScalerOf(context).scale(14) / 14)
                              .clamp(1, 1.5);
                  final body = _buildCalendarBody(theme, compact: compact);
                  return compact
                      ? ShortPage(minHeight: 460, child: body)
                      : body;
                },
              ),
    );
  }

  Widget _buildCalendarBody(ThemeData theme, {required bool compact}) {
    final scheme = theme.colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final viewKey = ValueKey(
      compact
          ? '${_calendar.weekKey}-day-$_mobileDayIndex'
          : '${_calendar.weekKey}-week',
    );
    final view = KeyedSubtree(
      key: viewKey,
      child: RepaintBoundary(
        child: compact ? _buildSingleDayView(theme) : _buildWeekView(theme),
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
      ),
      child: Column(
        children: [
          compact
              ? _buildMobileHeader(theme)
              : LayoutBuilder(
                builder:
                    (context, box) => _buildDesktopHeader(
                      theme,
                      inlineSync:
                          box.maxWidth >=
                          1100 *
                              (MediaQuery.textScalerOf(context).scale(14) / 14)
                                  .clamp(1, 2),
                    ),
              ),
          if (compact) _buildMobileDaySelector(theme),
          if (_calendar.selected != null && !_examsMatchTimetable)
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 10 : 20,
                8,
                compact ? 10 : 20,
                0,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  ConfigService().isPastTerm(_calendar.selected!.term)
                      ? 'Exams are hidden: this timetable is from an earlier semester.'
                      : 'Exams are hidden: this timetable is for '
                          '${_calendar.selected!.campus.displayName}, and Tabulr is set to '
                          '${CampusService.currentCampus.displayName}.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 10 : 20,
                compact ? 8 : 16,
                compact ? 10 : 20,
                compact ? 10 : 20,
              ),
              child: AnimatedSwitcher(
                duration:
                    reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                // The day on its way out says nothing: both at once muddled the
                // labels a screen reader uses.
                transitionBuilder:
                    (child, animation) => AnimatedBuilder(
                      animation: animation,
                      builder:
                          (_, inner) => ExcludeSemantics(
                            excluding: !animation.isForwardOrCompleted,
                            child: inner,
                          ),
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                child:
                    compact
                        ? view
                        : Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: view),
                            const SizedBox(width: 14),
                            SizedBox(
                              width: 272,
                              child: _buildAgendaRail(theme),
                            ),
                          ],
                        ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Why [date] is empty, when that is because classes haven't begun.
  String _emptyDay(DateTime date, {required bool hasBanners}) {
    if (hasBanners) return 'No classes';
    final start = classWindow(
      _calendar.academicEvents,
      semesterStart: _config.semesterStart,
      semesterEnd: _config.semesterEnd,
    ).start;
    return _calendar.selected != null && date.isBefore(start)
        ? 'Classes start ${formatDayMonth(start)}'
        : 'Nothing scheduled';
  }

  Widget _buildAgendaRail(ThemeData theme) {
    final today = DateTime.now();
    final dayIndex = today.weekday - 1;
    final date = _calendar.weekStart.add(Duration(days: dayIndex));
    final items = _dayItems.forDay(_bitsDayFor(dayIndex), date: date)
      ..sort((a, b) => a.effectiveHour.compareTo(b.effectiveHour));
    final banners = _dayItems.bannersFor(date);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(left: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'DAY FOCUS',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            _sameDay(date, today) ? 'Today' : formatDayMonth(date),
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            '${DayConstants.weekDays[dayIndex]}  ·  ${formatDayMonth(date)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                if (banners.isNotEmpty) ...[
                  _agendaLabel(theme, 'NOTICES'),
                  ...banners.map((item) => _agendaItem(item, theme)),
                  const SizedBox(height: 10),
                ],
                _agendaLabel(theme, 'SCHEDULE'),
                if (items.isEmpty)
                  Text(
                    _emptyDay(date, hasBanners: banners.isNotEmpty),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                else
                  ...items.map((item) => _agendaItem(item, theme)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Tap an item for details',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _agendaLabel(ThemeData theme, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      label,
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
      ),
    ),
  );

  Widget _agendaItem(CalendarItem item, ThemeData theme) => AppTappable(
    onTap: () => _showItemDetail(context, item),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 3,
            height: 40,
            margin: const EdgeInsets.only(right: 10),
            decoration: BoxDecoration(
              color: item.color,
              borderRadius: AppDesign.pillBorderRadius,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_startLabel(item)}${item.subtitle.isEmpty ? '' : '  ·  ${item.subtitle}'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  bool get isToday => _sameDay(_calendar.weekStart, CalendarController.mondayOf(DateTime.now()));

  String _weekLabel({bool compact = false}) {
    final weekEnd = _calendar.weekStart.add(const Duration(days: 6));
    const months = DayConstants.monthNames;
    if (_calendar.weekStart.month == weekEnd.month) {
      return compact
          ? '${_calendar.weekStart.day}-${weekEnd.day} ${months[_calendar.weekStart.month]}'
          : '${_calendar.weekStart.day} - ${weekEnd.day} ${months[_calendar.weekStart.month]} ${_calendar.weekStart.year}';
    }
    return compact
        ? '${_calendar.weekStart.day} ${months[_calendar.weekStart.month]} - ${weekEnd.day} ${months[weekEnd.month]}'
        : '${_calendar.weekStart.day} ${months[_calendar.weekStart.month]} - ${weekEnd.day} ${months[weekEnd.month]} ${weekEnd.year}';
  }

  Widget _buildTimetableSelector(ThemeData theme) {
    if (_calendar.timetables.isEmpty) {
      return Text(
        'No timetable selected',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    return AppDropdown<String>(
      value: _calendar.selected?.id,
      isExpanded: true,
      decoration: AppDesign.inputDecoration(
        context,
        dense: true,
        label: 'Timetable',
      ),
      items:
          _calendar.timetables
              .map(
                (timetable) => DropdownMenuItem(
                  value: timetable.id,
                  child: Text(
                    timetable.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
      onChanged: (id) {
        if (id == null) return;
        _onTimetableChanged(
          _calendar.timetables.firstWhere((timetable) => timetable.id == id),
        );
      },
    );
  }

  Future<void> _showTimetablePicker() async {
    if (_calendar.timetables.isEmpty) return;
    final selected = await AppDialog.adaptive<Timetable>(
      context: context,
      title: 'Show timetable',
      icon: Icons.calendar_view_week_outlined,
      content: Column(
        children: [
          for (final t in _calendar.timetables)
            AppDialogOption(
              title: t.name,
              selected: t.id == _calendar.selected?.id,
              onTap: () => Navigator.pop(context, t),
            ),
        ],
      ),
    );
    if (selected != null) _onTimetableChanged(selected);
  }

  Widget _buildWeekMenu({
    bool iconOnly = false,
    bool includeUtilities = false,
    bool includeSync = false,
  }) {
    return PopupMenuButton<String>(
      clipBehavior: Clip.antiAlias,
      tooltip: includeUtilities ? 'Calendar options' : 'Week options',
      borderRadius: AppDesign.buttonBorderRadius(context),
      icon: iconOnly ? const Icon(Icons.more_horiz_rounded) : null,
      onSelected: (value) {
        if (value == 'sync') _syncCalendar();
        if (value == 'student_id') _editStudentId();
        if (value == 'scrap_week') _calendar.cancelWeek();
        if (value == 'restore_week') {
          _calendar.restoreWeek();
        }
      },
      itemBuilder:
          (context) => [
            if (includeUtilities || includeSync) ...[
              if (_canSync)
                const PopupMenuItem(
                  value: 'sync',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.event_repeat_rounded),
                    title: Text('Sync to my calendar'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              if (includeUtilities)
                const PopupMenuItem(
                  value: 'student_id',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.badge_outlined),
                    title: Text('Student ID'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              const PopupMenuDivider(),
            ],
            const PopupMenuItem(
              value: 'scrap_week',
              child: ListTile(
                dense: true,
                leading: Icon(Icons.event_busy_outlined),
                title: Text('Cancel the whole week'),
                contentPadding: EdgeInsets.zero,
              ),
            ),
            const PopupMenuItem(
              value: 'restore_week',
              child: ListTile(
                dense: true,
                leading: Icon(Icons.restore_rounded),
                title: Text('Restore week'),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ],
      child:
          iconOnly
              ? null
              : const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.more_horiz_rounded, size: 18),
                    SizedBox(width: 6),
                    Text('Week options'),
                  ],
                ),
              ),
    );
  }

  Widget _buildDesktopHeader(ThemeData theme, {required bool inlineSync}) {
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 18, 20, 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: AppDesign.cardColor(context),
        borderRadius: AppDesign.borderRadiusLg,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: AppDesign.borderRadiusMd,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => _calendar.moveWeek(-1),
                        icon: const Icon(Icons.chevron_left_rounded),
                        tooltip: 'Previous week',
                      ),
                      SizedBox(
                        width: 270,
                        child: Text(
                          _weekLabel(),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.4,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => _calendar.moveWeek(1),
                        icon: const Icon(Icons.chevron_right_rounded),
                        tooltip: 'Next week',
                      ),
                    ],
                  ),
                ),
                if (!isToday) ...[
                  const SizedBox(width: 8),
                  TextButton(onPressed: _goToToday, child: const Text('Today')),
                ],
                const Spacer(),
                if (_canSync && inlineSync) ...[
                  OutlinedButton.icon(
                    onPressed: _syncCalendar,
                    icon: const Icon(Icons.event_repeat_rounded, size: 18),
                    label: const Text('Sync to my calendar'),
                  ),
                  const SizedBox(width: 8),
                ],
                OutlinedButton.icon(
                  onPressed: _showAcademicCalendar,
                  icon: const Icon(Icons.event_note_outlined, size: 18),
                  label: const Text('Academic dates'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _addEvent,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add event'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                SizedBox(width: 300, child: _buildTimetableSelector(theme)),
                const SizedBox(width: 12),
                TextButton.icon(
                  onPressed: _editStudentId,
                  icon: const Icon(Icons.badge_outlined, size: 18),
                  label: Text(
                    _calendar.studentId != null &&
                            _calendar.studentId!.isNotEmpty
                        ? _calendar.studentId!
                        : 'Set student ID',
                  ),
                ),
                const Spacer(),
                _buildWeekMenu(includeSync: _canSync && !inlineSync),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileHeader(ThemeData theme) {
    final showToday = !isToday || _mobileDayIndex != calendarDayIndex(DateTime.now());
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 10, 10, 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppDesign.cardColor(context),
        borderRadius: AppDesign.borderRadiusLg,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: AppDesign.borderRadiusMd,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => _calendar.moveWeek(-1),
                          icon: const Icon(Icons.chevron_left_rounded),
                          tooltip: 'Previous week',
                        ),
                        Expanded(
                          child: Text(
                            _weekLabel(compact: true),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -.2,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => _calendar.moveWeek(1),
                          icon: const Icon(Icons.chevron_right_rounded),
                          tooltip: 'Next week',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  onPressed: _addEvent,
                  icon: const Icon(Icons.add_rounded, size: 20),
                  tooltip: 'Add event',
                ),
                _buildWeekMenu(iconOnly: true, includeUtilities: true),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: _calendar.timetables.isEmpty ? null : _showTimetablePicker,
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            _calendar.selected?.name ?? 'Switch timetable',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.arrow_drop_down_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
                if (showToday) TextButton(onPressed: _goToToday, child: const Text('Today')),
                if (showToday ||
                    MediaQuery.sizeOf(context).width < MediaQuery.textScalerOf(context).scale(360))
                  IconButton(
                    tooltip: 'Academic dates',
                    onPressed: _showAcademicCalendar,
                    icon: const Icon(Icons.event_note_outlined),
                  )
                else
                  TextButton.icon(
                    onPressed: _showAcademicCalendar,
                    icon: const Icon(Icons.event_note_outlined, size: 18),
                    label: const Text('Academic dates'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static const double _hourTall = 58;

  Widget _buildMobileDaySelector(ThemeData theme) => CalendarDayTabs(
    weekStart: _calendar.weekStart,
    selected: _mobileDayIndex.clamp(0, 6),
    onSelect: (index) => setState(() => _mobileDayIndex = index),
    itemsOn: (index, date) => _dayItems.forDay(_bitsDayFor(index), date: date),
  );

  /// Hours with nothing on before item [i], from the latest thing to end so far.
  static double _freeBefore(List<CalendarItem> items, int i) {
    if (i == 0) return 0;
    final ended = [
      for (final e in items.take(i)) e.effectiveHour + e.effectiveSpan,
    ].reduce(max);
    return max(0, items[i].effectiveHour - ended);
  }

  /// Hour 1 starts at 8:00, and exams can start on the half hour.
  static String _startLabel(CalendarItem item) {
    final minutes = ((item.effectiveHour + 7) * 60).round();
    return CalendarEvent.formatTime(
      item.event?.startTime ??
          TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
  }

  Widget _buildSingleDayView(ThemeData theme) {
    final dayIndex = _mobileDayIndex.clamp(0, 6);
    final day = _bitsDayFor(dayIndex);
    final fullDayNames = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final date = _calendar.weekStart.add(Duration(days: dayIndex));
    final items = _dayItems.forDay(day, date: date)
      ..sort((a, b) => a.effectiveHour.compareTo(b.effectiveHour));
    final banners = _dayItems.bannersFor(date);

    return GestureDetector(
      onHorizontalDragEnd: (details) {
        if (details.primaryVelocity == null) return;
        if (details.primaryVelocity! < -200 && dayIndex < 6) {
          setState(() => _mobileDayIndex = dayIndex + 1);
        } else if (details.primaryVelocity! > 200 && dayIndex > 0) {
          setState(() => _mobileDayIndex = dayIndex - 1);
        }
      },
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: 1 + (items.isEmpty ? 1 : items.length),
        itemBuilder: (context, index) {
          if (index == 0) {
            final monthDay = formatDayMonth(date);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12, left: 4),
                  child: Row(
                    children: [
                      Text(
                        fullDayNames[dayIndex],
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: AppDesign.spacingSm),
                      Text(
                        monthDay,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                    ],
                  ),
                ),
                ...banners.map(
                  (b) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: AppTappable(
                      onTap: () => _showItemDetail(context, b),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: b.color.withValues(alpha: 0.15),
                          borderRadius: AppDesign.borderRadiusSm,
                        ),
                        child: Text(
                          b.title,
                          style: theme.textTheme.labelMedium
                              ?.copyWith(
                                color: b.color,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }
          if (items.isEmpty) {
            return EmptyStateWidget(
              icon: Icons.event_available_outlined,
              title: _emptyDay(date, hasBanners: banners.isNotEmpty),
              actionLabel: _calendar.canEdit && day != null ? 'Add event' : null,
              actionIcon: Icons.add_rounded,
              onAction: _addEvent,
            );
          }
          final item = items[index - 1];
          final free = _freeBefore(items, index - 1);
          final hours = free.floor();
          final row = Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 72,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6, left: 4),
                    child: Text(
                      _startLabel(item),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  // As tall as it is long.
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (item.effectiveSpan * _hourTall).clamp(44, 400),
                    ),
                    child: SlotBlock(
                      roomy: true,
                      item: item,
                      onTap: () => _showItemDetail(context, item),
                      onLongPress: () => _showItemDetail(context, item),
                    ),
                  ),
                ),
              ],
            ),
          );
          if (hours < 1) return row;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // A gap looks as long as it is.
              Container(
                height: min(free, 4) * _hourTall * .7,
                padding: const EdgeInsets.only(left: 72),
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  '$hours ${hours == 1 ? 'hour' : 'hours'} free',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              row,
            ],
          );
        },
      ),
    );
  }

  void _showDayMenu(DayOfWeek day) {
    AppDialog.adaptive<void>(
      context: context,
      title: _dayLabel(day),
      subtitle: 'For this week only',
      icon: Icons.today_outlined,
      content: Column(
        children: [
          AppDialogOption(
            icon: Icons.event_busy_outlined,
            title: 'Cancel everything',
            onTap: () {
              Navigator.pop(context);
              _calendar.cancelDay(day);
            },
          ),
          AppDialogOption(
            icon: Icons.restore_rounded,
            title: 'Restore everything',
            onTap: () {
              Navigator.pop(context);
              _calendar.restoreDay(day);
            },
          ),
        ],
      ),
    );
  }

  void _showSlotMenu(CalendarItem item) {
    AppDialog.adaptive<void>(
      context: context,
      title: item.title,
      subtitle: item.scrapped ? 'Cancelled this week' : null,
      content: Column(children: _slotActions(item)),
    );
  }

  List<Widget> _slotActions(CalendarItem item) => [
    if (item.scrapped)
      AppDialogOption(
        icon: Icons.restore_rounded,
        title: 'Restore',
        onTap: () {
          Navigator.pop(context);
          _calendar.restoreSlot(item.slotKey, hours: item.spanHours);
        },
      )
    else ...[
      AppDialogOption(
        icon: Icons.event_busy_outlined,
        title: 'Cancel this occurrence',
        onTap: () {
          Navigator.pop(context);
          _calendar.cancelSlot(item.slotKey);
        },
      ),
      AppDialogOption(
        icon: Icons.event_busy_rounded,
        title: 'Cancel for the week',
        onTap: () {
          Navigator.pop(context);
          _cancelAllWeek(item);
        },
      ),
    ],
    if (item.type == CalendarItemType.customEvent && item.event != null)
      AppDialogOption(
        icon: Icons.delete_outline_rounded,
        color: Theme.of(context).colorScheme.error,
        title: 'Delete this event',
        onTap: () {
          Navigator.pop(context);
          _deleteEvent(item.event!);
        },
      ),
  ];

  void _showItemDetail(BuildContext context, CalendarItem item) {
    final theme = Theme.of(context);
    final event = item.event;
    final about = item.announcement?.description ?? '';
    final code = item.courseCode;
    void go(VoidCallback then) {
      Navigator.pop(context);
      then();
    }

    AppDialog.adaptive<void>(
      context: context,
      title: item.title,
      subtitle: item.scrapped ? 'Cancelled' : null,
      icon: switch (item.type) {
        CalendarItemType.exam => Icons.edit_note_rounded,
        CalendarItemType.announcement => Icons.campaign_outlined,
        CalendarItemType.academic => Icons.event_outlined,
        _ => Icons.schedule_rounded,
      },
      iconColor: item.color,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.subtitle.isNotEmpty)
            _detailRow(Icons.info_outline_rounded, item.subtitle, theme),
          if (item.examRoom != null)
            ListenableBuilder(listenable: StudentFeatures.instance,
              builder: (_, _) => StudentFeature.seating.enabled
                ? _detailRow(Icons.meeting_room_outlined, 'Room ${item.examRoom}', theme)
                : const Text('Check the official seating notice.')),
          if (item.instructor != null)
            _detailRow(Icons.person_outline_rounded, item.instructor!, theme),
          if (item.type == CalendarItemType.classSlot)
            _detailRow(
              Icons.access_time_rounded,
              TimeSlotInfo.getHourRangeName(
                List.generate(item.spanHours, (i) => item.hour + i),
              ),
              theme,
            ),
          if (item.type == CalendarItemType.customEvent && event != null)
            _detailRow(Icons.access_time_rounded, event.timeRangeLabel, theme),
          if (item.type == CalendarItemType.exam && item.examDate != null)
            _detailRow(Icons.event_outlined, item.examDate!, theme),
          if (about.isNotEmpty) _detailRow(Icons.notes_rounded, about, theme),
          const SizedBox(height: 8),
          if (code != null)
            AppDialogOption(
              icon: Icons.menu_book_outlined,
              title: 'Course details',
              onTap: () => go(() => CourseScreen.open(context, code)),
            ),
          if (item.type == CalendarItemType.exam) ...[
            AppDialogOption(
              icon: Icons.event_seat_outlined,
              title: 'Open Exam Seating',
              onTap: () => go(() => AppShell.goTo(DrawerScreen.examSeating)),
            ),
            if (code != null &&
                AppDestinations.of(DrawerScreen.acadDrives).isVisible)
              AppDialogOption(
                icon: Icons.folder_open_outlined,
                title: 'Past papers & notes',
                onTap: () => go(() => AppShell.openAcadDrives(code)),
              ),
          ],
          ..._slotActions(item),
        ],
      ),
    );
  }

  Widget _detailRow(IconData icon, String text, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: theme.colorScheme.onSurface.withValues(
              alpha: AppDesign.opacityMedium,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

// --- Slot block widget ---

// --- Add Event Dialog ---

// --- Models ---
