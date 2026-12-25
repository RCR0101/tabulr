import 'dart:async';
import 'package:flutter/material.dart';
import '../constants/app_constants.dart';
import '../services/ui/responsive_service.dart';
import '../models/course.dart';
import '../models/timetable.dart';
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
import '../widgets/timetable/course_palette.dart';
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
import '../widgets/calendar/calendar_item.dart';
import '../widgets/calendar/calendar_blocks.dart';
import '../widgets/calendar/add_event_dialog.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final ProfessorService _professorService = ProfessorService();
  final ConfigService _config = ConfigService();
  late final CalendarController _calendar = CalendarController()
    ..addListener(_changed);

  int _mobileDayIndex = calendarDayIndex(DateTime.now()); // 0=Mon, 5=Sat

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
          label: 'Academic Calendar',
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

  static String _dedupeInstructor(String raw) {
    final parts = raw
        .split(RegExp(r'[,/]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);
    final seen = <String>{};
    final unique = <String>[];
    for (final p in parts) {
      if (seen.add(p.toLowerCase())) unique.add(p);
    }
    return unique.join(', ');
  }

  CalendarPeriod _periodForDate(DateTime date) => calendarPeriodForDate(
    date,
    midsemStart: _config.midsemStart,
    midsemEnd: _config.midsemEnd,
    endsemStart: _config.endsemStart,
    endsemEnd: _config.endsemEnd,
  );

  // Build calendar items for a given day, merging consecutive identical slots
  /// The [DayOfWeek] for a 0-based week-column index, or null for Sunday
  /// (index 6), which the enum has no value for. The week runs Mon(0)…Sun(6).
  static DayOfWeek? _bitsDayFor(int index) => calendarDayForIndex(index);

  /// Day-column items for [day]. Null means Sunday, which only has exams.
  List<CalendarItem> _itemsForDay(DayOfWeek? day, {DateTime? date}) {
    final items = <CalendarItem>[];
    if (_calendar.selected == null) {
      _addCustomEvents(items, day);
      return items;
    }

    final period = date != null ? _periodForDate(date) : CalendarPeriod.classes;

    // During exam periods, show exams instead of recurring classes
    if (period == CalendarPeriod.midsem || period == CalendarPeriod.endsem) {
      if (date != null) {
        items.addAll(_examItemsForDate(date, period));
      }
      // Still show custom events during exam weeks
      _addCustomEvents(items, day);
      return items;
    }

    // No classes on Sunday.
    if (day == null) return items;

    // Nor on holidays, "classwork suspended" days, recess, or outside the
    // first-to-last day of classes. Same rule as the .ics export and feed.
    if (date != null &&
        !hasClassOn(
          _calendar.academicEvents,
          date,
          semesterStart: _config.semesterStart,
          semesterEnd: _config.semesterEnd,
        )) {
      _addCustomEvents(items, day);
      return items;
    }

    // Collect raw per-hour entries grouped by section identity
    final sectionSlots = <String, RawSlotGroup>{};

    for (final sel in _calendar.selected!.selectedSections) {
      for (final entry in sel.section.schedule) {
        if (entry.days.contains(day)) {
          final groupKey = '${sel.courseCode}|${sel.sectionId}';
          sectionSlots.putIfAbsent(
            groupKey,
            () => RawSlotGroup(
              courseCode: sel.courseCode,
              sectionId: sel.sectionId,
              room: sel.section.room,
              instructor: _dedupeInstructor(sel.section.instructor),
              color: _courseColor(sel.courseCode),
              hours: [],
            ),
          );
          sectionSlots[groupKey]!.hours.addAll(entry.hours);
        }
      }
    }

    // Merge consecutive hours into spans
    for (final group in sectionSlots.values) {
      final sorted = group.hours.toList()..sort();
      int spanStart = sorted.first;
      int spanEnd = spanStart;

      for (int i = 1; i < sorted.length; i++) {
        if (sorted[i] == spanEnd + 1) {
          spanEnd = sorted[i];
        } else {
          items.add(_makeClassItem(group, day, spanStart, spanEnd));
          spanStart = sorted[i];
          spanEnd = spanStart;
        }
      }
      items.add(_makeClassItem(group, day, spanStart, spanEnd));
    }

    _addCustomEvents(items, day);

    return items;
  }

  void _addCustomEvents(List<CalendarItem> items, DayOfWeek? day) {
    if (day == null) return; // Custom events are Mon–Sat only.
    for (final event in _calendar.events) {
      if (event.day == day) {
        final key = 'event-${event.id}-${event.hour}';
        final anyScrapped = event.occupiedHours.any(
          (h) => _calendar.isCancelled('event-${event.id}-$h'),
        );
        items.add(
          CalendarItem(
            type: CalendarItemType.customEvent,
            title: event.title,
            subtitle: event.professorName ?? event.description ?? '',
            hour: event.hour,
            spanHours: event.durationHours,
            color:
                event.type == 'prof_meeting'
                    ? _courseColor('_prof_meeting')
                    : _courseColor('_custom_event'),
            slotKey: key,
            scrapped: anyScrapped,
            event: event,
          ),
        );
      }
    }
  }

  List<CalendarItem> _examItemsForDate(DateTime date, CalendarPeriod period) {
    final items = <CalendarItem>[];
    if (!_examsMatchTimetable) return items;

    final isMidsem = period == CalendarPeriod.midsem;
    final examLabel = isMidsem ? 'MidSem' : 'Compre';

    final processedCourses = <String>{};
    for (final sel in _calendar.selected!.selectedSections) {
      if (processedCourses.contains(sel.courseCode)) continue;
      processedCourses.add(sel.courseCode);

      final course = _calendar.courses[sel.courseCode];
      if (course == null) continue;

      final exam = isMidsem ? course.midSemExam : course.endSemExam;
      if (exam == null) continue;

      if (exam.date.year != date.year ||
          exam.date.month != date.month ||
          exam.date.day != date.day) {
        continue;
      }

      // Map TimeSlot to grid hours using campus-specific times
      final campusCode = _calendar.selected!.campus.code;
      final examTimes =
          ExamSlotConstants.campusExamStartTimes[campusCode] ??
          ExamSlotConstants.campusExamStartTimes['hyderabad']!;
      final examLabels =
          ExamSlotConstants.campusTimeSlotNames[campusCode] ??
          ExamSlotConstants.defaultTimeSlotNames;

      final examStartTime = examTimes[exam.timeSlot]!;
      final examStartHour = examStartTime[0];
      final examStartMin = examStartTime[1];

      // Fractional grid position: hour 1.0 = 8:00 AM, 2.5 = 9:30 AM, etc.
      final fractionalStart = (examStartHour - 8) + 1 + examStartMin / 60.0;
      // Integer hour for mobile list view (floor to nearest hour row)
      final gridHour = (examStartHour - 8) + 1;

      final durationMin =
          isMidsem
              ? ScheduleConstants.midsemExamDuration.inMinutes
              : ScheduleConstants.endsemExamDuration.inMinutes;
      final fractionalDuration = durationMin / 60.0;
      final intSpan = (durationMin / 60).ceil();

      final timeLabel = examLabels[exam.timeSlot] ?? '';

      // Look up exam room if we have student ID
      final roomInfo = _calendar.examRooms[sel.courseCode];

      items.add(
        CalendarItem(
          type: CalendarItemType.exam,
          title: '$examLabel: ${sel.courseCode}',
          subtitle: timeLabel,
          examRoom: roomInfo?.roomNo,
          courseCode: sel.courseCode,
          hour: gridHour,
          spanHours: intSpan,
          fractionalHour: fractionalStart,
          fractionalSpan: fractionalDuration,
          color:
              isMidsem
                  ? Theme.of(context).colorScheme.tertiary
                  : Theme.of(context).colorScheme.error,
          slotKey: 'exam-${sel.courseCode}-${date.day}',
          scrapped: false,
          examDate: formatDayMonthYear(date),
        ),
      );
    }
    return items;
  }

  CalendarItem _makeClassItem(
    RawSlotGroup group,
    DayOfWeek day,
    int startHour,
    int endHour,
  ) {
    final span = endHour - startHour + 1;
    final key = 'class-${day.name}-$startHour';
    final anyScrapped = List.generate(
      span,
      (i) => startHour + i,
    ).any((h) => _calendar.isCancelled('class-${day.name}-$h'));

    return CalendarItem(
      type: CalendarItemType.classSlot,
      title: group.courseCode,
      courseCode: group.courseCode,
      subtitle: '${group.sectionId}  ·  ${roomLabel(group.room)}',
      hour: startHour,
      spanHours: span,
      color: group.color,
      instructor: group.instructor,
      slotKey: key,
      scrapped: anyScrapped,
    );
  }

  /// The whole semester's holidays, deadlines and exam windows in one list.
  void _showAcademicCalendar() {
    showAcademicCalendarSheet(
      context,
      campusId: _calendar.selected?.campus.code,
    );
  }

  List<CalendarItem> _bannersForDay(DateTime date) {
    final items = <CalendarItem>[];

    // Academic calendar (holidays, add/drop deadlines, exam windows).
    for (final ev in _calendar.academicEvents) {
      if (!ev.coversDay(date)) continue;
      items.add(
        CalendarItem(
          type: CalendarItemType.academic,
          title: ev.label,
          subtitle:
              ev.isRange
                  ? 'Academic calendar · multi-day'
                  : 'Academic calendar',
          hour: 0,
          color: academicCategoryColor(context, ev.category),
          slotKey: 'acad-${ev.category.name}-${ev.label}-${date.day}',
        ),
      );
    }

    for (final ann in _calendar.announcements) {
      if (_sameDay(ann.eventDate, date)) {
        items.add(
          CalendarItem(
            type: CalendarItemType.announcement,
            title: ann.title,
            subtitle: ann.courseCode,
            hour: ann.startTime?.hour ?? 0,
            color: AppDesign.warning(context),
            announcement: ann,
            slotKey: 'ann-${ann.id}',
          ),
        );
      }
    }

    return items;
  }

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
                  final compact = constraints.maxWidth < 900;
                  return _buildCalendarBody(theme, compact: compact);
                },
              ),
    );
  }

  Widget _buildCalendarBody(ThemeData theme, {required bool compact}) {
    final scheme = theme.colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final viewKey = ValueKey(
      compact ? '${_calendar.weekKey}-day-$_mobileDayIndex' : '${_calendar.weekKey}-week',
    );
    final view = KeyedSubtree(
      key: viewKey,
      child: RepaintBoundary(
        child: compact ? _buildSingleDayView(theme) : _buildWeekView(theme),
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(color: scheme.surfaceContainerLowest),
      child: Column(
        children: [
          compact ? _buildMobileHeader(theme) : _buildDesktopHeader(theme),
          if (compact) _buildMobileDaySelector(theme),
          if (_calendar.selected != null && !_examsMatchTimetable)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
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
                transitionBuilder:
                    (child, animation) =>
                        FadeTransition(opacity: animation, child: child),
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

  Widget _buildAgendaRail(ThemeData theme) {
    final today = DateTime.now();
    final dayIndex = today.weekday - 1;
    final date = _calendar.weekStart.add(Duration(days: dayIndex));
    final items = _itemsForDay(_bitsDayFor(dayIndex), date: date)
      ..sort((a, b) => a.effectiveHour.compareTo(b.effectiveHour));
    final banners = _bannersForDay(date);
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
                    'Nothing scheduled today',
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
      padding: const EdgeInsets.only(bottom: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 3,
            height: 40,
            margin: const EdgeInsets.only(right: 10),
            decoration: BoxDecoration(
              color: item.color,
              borderRadius: BorderRadius.circular(3),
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
                  'H${item.effectiveHour}${item.subtitle.isEmpty ? '' : '  ·  ${item.subtitle}'}',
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
  }) {
    return PopupMenuButton<String>(
      tooltip: includeUtilities ? 'Calendar options' : 'Week options',
      icon: iconOnly ? const Icon(Icons.more_horiz_rounded) : null,
      onSelected: (value) {
        if (value == 'today') _goToToday();
        if (value == 'timetable') _showTimetablePicker();
        if (value == 'academic_dates') _showAcademicCalendar();
        if (value == 'student_id') _editStudentId();
        if (value == 'scrap_week') _calendar.cancelWeek();
        if (value == 'restore_week') {
          _calendar.restoreWeek();
        }
      },
      itemBuilder:
          (context) => [
            if (includeUtilities) ...[
              if (!isToday)
                const PopupMenuItem(
                  value: 'today',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.today_outlined),
                    title: Text('Go to today'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              PopupMenuItem(
                value: 'timetable',
                enabled: _calendar.timetables.isNotEmpty,
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.calendar_view_week_outlined),
                  title: const Text('Switch timetable'),
                  subtitle: Text(
                    _calendar.selected?.name ?? 'No timetable selected',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'academic_dates',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.event_note_outlined),
                  title: Text('Academic dates'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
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

  Widget _buildDesktopHeader(ThemeData theme) {
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 18, 20, 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: AppDesign.borderRadiusLg,
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .65)),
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
                    _calendar.studentId != null && _calendar.studentId!.isNotEmpty
                        ? _calendar.studentId!
                        : 'Set student ID',
                  ),
                ),
                const Spacer(),
                _buildWeekMenu(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileHeader(ThemeData theme) {
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 10, 10, 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: AppDesign.borderRadiusLg,
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .65)),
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
          ],
        ),
      ),
    );
  }

  Widget _buildMobileDaySelector(ThemeData theme) {
    final days = List.generate(
      7,
      (index) => _calendar.weekStart.add(Duration(days: index)),
    );
    final labels = DayConstants.weekDays;
    final today = DateTime.now();
    final selected = _mobileDayIndex.clamp(0, 6);
    final scheme = theme.colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Container(
      height: 66,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: AppDesign.borderRadiusLg,
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .65)),
      ),
      child: Row(
        children: List.generate(7, (index) {
          final current = _sameDay(days[index], today);
          final active = index == selected;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: AppTappable(
                onTap: () => setState(() => _mobileDayIndex = index),
                child: AnimatedContainer(
                  duration: reduceMotion ? Duration.zero : AppDesign.motionFast,
                  curve: AppDesign.curveStandard,
                  decoration: BoxDecoration(
                    color:
                        active ? scheme.primaryContainer : Colors.transparent,
                    borderRadius: AppDesign.borderRadiusSm,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        labels[index],
                        style: theme.textTheme.labelSmall?.copyWith(
                          color:
                              active
                                  ? scheme.onPrimaryContainer
                                  : scheme.onSurfaceVariant,
                          fontWeight:
                              active ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${days[index].day}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color:
                              active
                                  ? scheme.onPrimaryContainer
                                  : current
                                  ? scheme.primary
                                  : scheme.onSurface,
                          fontWeight:
                              active || current
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ),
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
    final items = _itemsForDay(day, date: date);
    final banners = _bannersForDay(date);

    const startHour = 1;
    const endHour = 12;

    final allBanners = <int, List<CalendarItem>>{};
    for (final b in banners) {
      for (int h = b.hour; h < b.hour + b.spanHours; h++) {
        allBanners.putIfAbsent(h, () => []).add(b);
      }
    }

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
        itemCount: endHour - startHour + 2,
        itemBuilder: (context, index) {
          if (index == 0) {
            final monthDay = formatDayMonth(date);
            return Padding(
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
            );
          }
          final hour = startHour + index - 1;
          final hourItems = items.where((it) => it.hour == hour).toList();
          final hourBanners = allBanners[hour] ?? [];

          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 52,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      children: [
                        Text(
                          'H$hour',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          // The whole range wraps mid-number here.
                          TimeSlotInfo.getHourSlotName(hour).split('-').first,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: ResponsiveService.clampedFontSize(
                              context,
                              9,
                            ),
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child:
                      hourItems.isEmpty && hourBanners.isEmpty
                          ? Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerLowest,
                              borderRadius: AppDesign.borderRadiusSm,
                              border: Border(
                                bottom: BorderSide(
                                  color: theme.colorScheme.outline.withValues(
                                    alpha: 0.06,
                                  ),
                                ),
                              ),
                            ),
                          )
                          : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ...hourBanners.map(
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
                              ...hourItems.map(
                                (item) => Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: SlotBlock(
                                    item: item,
                                    onTap: () => _showItemDetail(context, item),
                                    onLongPress:
                                        () => _showItemDetail(context, item),
                                  ),
                                ),
                              ),
                            ],
                          ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildWeekView(ThemeData theme) {
    final scheme = theme.colorScheme;
    final days = List.generate(7, (i) => _calendar.weekStart.add(Duration(days: i)));
    final dayLabels = DayConstants.weekDays;
    final today = DateTime.now();
    final bitsDays = [for (var i = 0; i < 7; i++) _bitsDayFor(i)];
    final bannersByDay = [for (final day in days) _bannersForDay(day)];

    const startHour = 1;
    const endHour = 12;
    const hourHeight = 64.0;
    const headerHeight = 58.0;
    const timeColWidth = 60.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final dayWidth = (constraints.maxWidth - timeColWidth) / 7;

        return Column(
          children: [
            // Day headings stay visually quiet so events remain the focus.
            Container(
              height: headerHeight,
              color: scheme.surface,
              child: Row(
                children: [
                  SizedBox(width: timeColWidth),
                  ...List.generate(7, (index) {
                    final isDayToday = _sameDay(days[index], today);
                    final banners = bannersByDay[index];
                    final hasExam = banners.any(
                      (banner) => banner.type == CalendarItemType.exam,
                    );
                    final hasAnnouncement = banners.any(
                      (banner) => banner.type == CalendarItemType.announcement,
                    );
                    final bitsDay = bitsDays[index];

                    return GestureDetector(
                      onLongPress:
                          bitsDay == null ? null : () => _showDayMenu(bitsDay),
                      child: Container(
                        width: dayWidth.clamp(44.0, double.infinity),
                        decoration: BoxDecoration(
                          color:
                              isDayToday
                                  ? scheme.primary.withValues(alpha: .025)
                                  : null,
                          border: Border(
                            left: BorderSide(
                              color: scheme.outlineVariant.withValues(
                                alpha: .55,
                              ),
                            ),
                            bottom: BorderSide(
                              color:
                                  isDayToday
                                      ? scheme.primary
                                      : scheme.outlineVariant.withValues(
                                        alpha: .7,
                                      ),
                              width: isDayToday ? 2 : 1,
                            ),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              dayLabels[index],
                              style: theme.textTheme.labelSmall?.copyWith(
                                color:
                                    isDayToday
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${days[index].day}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color:
                                    isDayToday
                                        ? scheme.primary
                                        : scheme.onSurface,
                                fontWeight:
                                    isDayToday
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (hasExam)
                                  Container(
                                    width: 4,
                                    height: 4,
                                    margin: const EdgeInsets.only(right: 4),
                                    decoration: BoxDecoration(
                                      color: scheme.error,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                if (hasAnnouncement)
                                  Container(
                                    width: 4,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: AppDesign.warning(context),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),

            _buildBannerRow(bannersByDay, dayWidth, timeColWidth, theme),

            const Divider(height: 1),

            // Scrollable time grid
            Expanded(
              child: SingleChildScrollView(
                child: SizedBox(
                  height: (endHour - startHour + 1) * hourHeight,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Time labels
                      SizedBox(
                        width: timeColWidth,
                        child: Column(
                          children: List.generate(endHour - startHour + 1, (i) {
                            final hour = startHour + i;
                            final label =
                                TimeSlotInfo.hourSlotNames[hour]
                                    ?.split('-')[0]
                                    .trim() ??
                                '$hour';
                            return SizedBox(
                              height: hourHeight,
                              child: Align(
                                alignment: Alignment.topRight,
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    right: 8,
                                    top: 2,
                                  ),
                                  child: Text(
                                    label,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontSize:
                                          ResponsiveService.clampedFontSize(
                                            context,
                                            10,
                                          ),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),

                      // Day columns
                      ...List.generate(7, (dayIdx) {
                        final dayItems = _itemsForDay(
                          bitsDays[dayIdx],
                          date: days[dayIdx],
                        );
                        final isToday = _sameDay(days[dayIdx], today);

                        return SizedBox(
                          width: dayWidth,
                          child: Stack(
                            children: [
                              // Today column tint
                              if (isToday)
                                Positioned.fill(
                                  child: Container(
                                    color: scheme.primary.withValues(
                                      alpha: 0.03,
                                    ),
                                  ),
                                ),
                              // Grid lines
                              ...List.generate(endHour - startHour + 1, (i) {
                                return Positioned(
                                  top: i * hourHeight,
                                  left: 0,
                                  right: 0,
                                  height: hourHeight,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      border: Border(
                                        top: BorderSide(
                                          color: scheme.outline.withValues(
                                            alpha: 0.1,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                              // Column separator
                              Positioned(
                                top: 0,
                                bottom: 0,
                                left: 0,
                                child: Container(
                                  width: 1,
                                  color: scheme.outline.withValues(alpha: 0.1),
                                ),
                              ),
                              ...dayItems.map((item) {
                                final top =
                                    (item.effectiveHour - startHour) *
                                    hourHeight;
                                final height =
                                    item.effectiveSpan * hourHeight - 2;
                                return Positioned(
                                  top: top + 1,
                                  left: 2,
                                  right: 2,
                                  height: height,
                                  child: SlotBlock(
                                    item: item,
                                    onTap: () => _showItemDetail(context, item),
                                    onLongPress: () => _showSlotMenu(item),
                                  ),
                                );
                              }),
                              if (isToday)
                                TimeIndicatorLine(
                                  startHour: startHour,
                                  endHour: endHour,
                                  hourHeight: hourHeight,
                                ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBannerRow(
    List<List<CalendarItem>> bannersByDay,
    double dayWidth,
    double timeColWidth,
    ThemeData theme,
  ) {
    if (bannersByDay.every((banners) => banners.isEmpty)) {
      return const SizedBox.shrink();
    }

    return Container(
      color: theme.colorScheme.surfaceContainerLow,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: timeColWidth),
          ...List.generate(7, (i) {
            final banners = bannersByDay[i];
            if (banners.isEmpty) return SizedBox(width: dayWidth);
            return SizedBox(
              width: dayWidth,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Column(
                  children:
                      banners.map((item) {
                        return AppTappable(
                          borderRadius: AppDesign.innerBorderRadius(context),
                          onTap: () => _showItemDetail(context, item),
                          child: Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 2),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: item.color.withValues(alpha: 0.15),
                              borderRadius: AppDesign.innerBorderRadius(
                                context,
                              ),
                              border: Border(
                                left: BorderSide(color: item.color, width: 3),
                              ),
                            ),
                            child: Text(
                              item.title,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: item.color,
                                fontWeight: FontWeight.w600,
                                fontSize: ResponsiveService.clampedFontSize(
                                  context,
                                  9,
                                ),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        );
                      }).toList(),
                ),
              ),
            );
          }),
        ],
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
        title: 'Cancelled this time',
        onTap: () {
          Navigator.pop(context);
          _calendar.cancelSlot(item.slotKey);
        },
      ),
      AppDialogOption(
        icon: Icons.event_busy_rounded,
        title: 'Cancelled all week',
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
            _detailRow(
              Icons.meeting_room_outlined,
              'Room ${item.examRoom}',
              theme,
            ),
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
                title: 'Past papers and notes',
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
