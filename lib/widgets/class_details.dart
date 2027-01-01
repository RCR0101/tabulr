part of 'timetable_widget.dart';

/// One class up close: a card beside the week on a laptop, a sheet on a phone.
extension _ClassDetails on _TimetableWidgetState {
  /// The hours of each day it meets, in order.
  Map<DayOfWeek, List<List<int>>> _meetingsOf(CourseBlock block) {
    final days = <DayOfWeek, List<List<int>>>{};
    for (final slot in widget.timetableSlots) {
      if (slot.courseCode != block.slot.courseCode ||
          slot.sectionId != block.slot.sectionId) {
        continue;
      }
      (days[slot.day] ??= []).add([...slot.hours]..sort());
    }
    for (final hours in days.values) {
      hours.sort((a, b) => a.first.compareTo(b.first));
    }
    return days;
  }

  Widget _buildBlockDetails(
    CourseBlock block, {
    required VoidCallback onClose,
    bool sheet = false,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final slot = block.slot;
    final color = _palette(context).colorFor(slot.courseCode);
    final course = widget.availableCourses
        ?.where((c) => c.courseCode == slot.courseCode)
        .firstOrNull;
    final title = Course.usableTitle(slot.courseCode, slot.courseTitle);
    final campus = widget.campusCode;
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final strong = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w700,
    );
    final line = BorderSide(color: scheme.outline.withValues(alpha: .18));

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 6, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        slot.courseCode,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                      Text(sectionLabel(slot.sectionId), style: quiet),
                    ],
                  ),
                  if (title != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SectionPinButton(slot.courseCode, slot.sectionId),
          IconButton(
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, size: 20),
            tooltip: 'Close details',
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );

    // Two facts to a row, always as tall as each other.
    Widget pair(Widget a, Widget? b) => Container(
      decoration: BoxDecoration(border: Border(top: line)),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: a),
            if (b != null) ...[
              VerticalDivider(width: 1, thickness: 1, color: line.color),
              Expanded(child: b),
            ],
          ],
        ),
      ),
    );
    Widget fact(String label, List<Widget> lines, {VoidCallback? onTap, String? tip}) {
      final body = MergeSemantics(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(label, style: quiet), ...lines],
            ),
          ),
        ),
      );
      return tip == null ? body : Tooltip(message: tip, child: body);
    }

    final teachers = [
      for (final name in slot.instructor.split(',').map((s) => s.trim()))
        if (name.isNotEmpty) name,
    ];
    // Opens their page, with their office. Guests can't see those.
    VoidCallback open(String name) => isSignedIn()
        ? () => PersonScreen.open(context, name)
        : () => ToastService.copy(name, 'Name copied');
    Widget teacher(String name) => Text(
      name,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w600,
        color: isSignedIn() ? scheme.primary : null,
      ),
    );
    Widget? exam(String kind, ExamSchedule? exam) => exam == null
        ? null
        : fact(kind, [
            Text(formatDayMonth(exam.date), style: strong),
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(18),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  shortExamTime(TimeSlotInfo.getTimeSlotName(exam.timeSlot, campus: campus)),
                  style: quiet,
                ),
              ),
            ),
          ]);
    final exams = [
      if (exam('Midsem', course?.midSemExam) case final midsem?) midsem,
      if (exam('Compre', course?.endSemExam) case final compre?) compre,
    ];
    final hasRoom = slot.room.trim().isNotEmpty;

    final details = SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          _meetingDays(block, color),
          pair(
            fact(
              'Room',
              [
                Text(
                  roomLabel(slot.room),
                  style: hasRoom
                      ? theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)
                      : theme.textTheme.bodyMedium,
                ),
              ],
              onTap: hasRoom ? () => ToastService.copy(slot.room, 'Room copied') : null,
              tip: hasRoom ? 'Copy Room' : null,
            ),
            teachers.isEmpty
                ? null
                : fact('Teacher', [teacher(teachers.first)], onTap: open(teachers.first)),
          ),
          if (teachers.length > 1)
            Container(
              decoration: BoxDecoration(border: Border(top: line)),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('With', style: quiet),
                  for (final name in teachers.skip(1))
                    InkWell(
                      onTap: open(name),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: teacher(name),
                      ),
                    ),
                ],
              ),
            ),
          if (exams.isNotEmpty) pair(exams.first, exams.elementAtOrNull(1)),
          _detailActions(block, course, onClose, sheet, line),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final missing in widget.incompleteSelectionWarnings.where(
                  (w) => w.startsWith('${slot.courseCode} '),
                ))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: AppNotice.inline(
                      '$missing. Choose one in Courses.',
                      tone: NoticeTone.warning,
                    ),
                  ),
                if (course != null) ..._otherSections(block, course, onClose, sheet),
              ],
            ),
          ),
        ],
      ),
    );
    return sheet
        ? Material(color: scheme.surface, child: details)
        : TabulrSurface(child: details);
  }

  /// The week in small: its days lit in the course's colour, with the time.
  Widget _meetingDays(CourseBlock block, Color color) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final meetings = _meetingsOf(block);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            for (final day in DayOfWeek.values)
              Expanded(
                child: Semantics(
                  excludeSemantics: true,
                  label: [
                    getDayName(day),
                    for (final hours in meetings[day] ?? const <List<int>>[])
                      TimeSlotInfo.getHourRangeName(hours),
                  ].join(' '),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 56),
                    padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
                    decoration: BoxDecoration(
                      color: meetings.containsKey(day)
                          ? color.withValues(alpha: .24)
                          : scheme.onSurface.withValues(alpha: .05),
                      borderRadius: AppDesign.innerBorderRadius(context),
                    ),
                    child: Column(
                      children: [
                        Text(
                          getDayName(day, abbreviated: true),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: meetings.containsKey(day)
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                        for (final hours in meetings[day] ?? const <List<int>>[])
                          _startTime(hours),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// "2:00" over "–2:50 PM".
  Widget _startTime(List<int> hours) {
    final theme = Theme.of(context);
    final hour = hours.first + 7;
    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(36),
      child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        children: [
          Text(
            '${hour > 12 ? hour - 12 : hour}:00',
            style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            '–${TimeSlotInfo.getHourSlotName(hours.last).split('-').last}',
            style: theme.textTheme.labelSmall,
          ),
        ],
      ),
      ),
    );
  }

  /// What can be done with the class, in one row.
  Widget _detailActions(
    CourseBlock block,
    Course? course,
    VoidCallback onClose,
    bool sheet,
    BorderSide line,
  ) {
    final slot = block.slot;
    final campus = widget.campusCode;
    final scheme = Theme.of(context).colorScheme;
    final take = widget.onRemoveSection, takeAll = widget.onRemoveCourse;
    final hasMore = widget.timetableSlots.any(
      (s) => s.courseCode == slot.courseCode && s.sectionId != slot.sectionId,
    );

    void remove(void Function() gone) {
      gone();
      // ignore: invalid_use_of_protected_member
      if (mounted) setState(() => _inspectedBlock = null);
      if (sheet) onClose();
    }

    Widget face(IconData icon, String label, Color color) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Column(
        spacing: 4,
        children: [
          Icon(icon, size: 19, color: color),
          Text(
            label,
            maxLines: 1,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
          ),
        ],
      ),
    );
    Widget press(IconData icon, String label, Color color, VoidCallback onTap) =>
        Semantics(button: true, child: InkWell(onTap: onTap, child: face(icon, label, color)));

    return ListenableBuilder(
      listenable: StudentFeatures.instance,
      builder: (context, _) {
        final actions = [
          if (course != null && campus != null && canLookUpExamRoom(course, campus))
            press(Icons.event_seat_outlined, 'Exam room', scheme.primary,
                () => openExamRoom(context, course.courseCode, campus)),
          if (course != null && AppDestinations.of(DrawerScreen.acadDrives).isVisible)
            press(Icons.article_outlined, 'Past papers', scheme.primary,
                () => openPapers(context, course.courseCode)),
          if (take != null)
            hasMore && takeAll != null
                ? PopupMenuButton<bool>(
                    tooltip: 'Remove section or course',
                    onSelected: (all) => remove(() =>
                        all ? takeAll(slot.courseCode) : take(slot.courseCode, slot.sectionId)),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: false, child: Text('Only ${sectionLabel(slot.sectionId)}')),
                      PopupMenuItem(value: true, child: Text('All of ${slot.courseCode}')),
                    ],
                    child: face(Icons.remove_circle_outline, 'Remove', scheme.error),
                  )
                : press(Icons.remove_circle_outline, 'Remove', scheme.error,
                    () => remove(() => take(slot.courseCode, slot.sectionId))),
        ];
        if (actions.isEmpty) return const SizedBox.shrink();
        return Container(
          decoration: BoxDecoration(border: Border(top: line, bottom: line)),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, action) in actions.indexed) ...[
                  if (i > 0) VerticalDivider(width: 1, thickness: 1, color: line.color),
                  Expanded(child: action),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// The course's other sections of this kind, each saying whether it fits.
  /// Pressing one shows the new week before anything changes.
  List<Widget> _otherSections(
    CourseBlock block,
    Course course,
    VoidCallback onClose,
    bool sheet,
  ) {
    final onSwitch = widget.onSwitchSection;
    final chosen = widget.selectedSections;
    final own =
        course.sections
            .where((s) => s.sectionId == block.slot.sectionId)
            .firstOrNull;
    if (onSwitch == null || chosen == null || own == null || widget.readOnly) {
      return const [];
    }
    final others = [
      for (final s in course.sections)
        // Without times there is no telling whether it fits.
        if (s.type == own.type &&
            s.sectionId != own.sectionId &&
            !s.isUnscheduled)
          s,
    ];
    if (others.isEmpty) return const [];
    final rest = [
      for (final s in chosen)
        if (s.courseCode != course.courseCode || s.section.type != own.type) s,
    ];
    final scheme = Theme.of(context).colorScheme;
    final rows = [
      for (final s in others)
        (
          section: s,
          clash: {
            for (final other in rest)
              if (other.section.schedule.any(
                (a) => s.schedule.any(
                  (b) =>
                      a.days.any(b.days.contains) &&
                      a.hours.any(b.hours.contains),
                ),
              ))
                other.courseCode,
          },
        ),
    ]..sort((a, b) => a.clash.length.compareTo(b.clash.length));
    return [
      const SizedBox(height: 18),
      Text('Other sections', style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 4),
      for (final (:section, :clash) in rows)
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(
            '${section.sectionId}  ·  ${TimeSlotInfo.getFormattedSchedule(section.schedule)}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text.rich(
            TextSpan(
              text: section.instructor.isEmpty ? '' : '${section.instructor}  ·  ',
              children: [
                clash.isEmpty
                    ? const TextSpan(text: 'Fits')
                    : TextSpan(
                      text: 'Clashes with ${clash.join(', ')}',
                      style: TextStyle(color: AppDesign.danger(context)),
                    ),
              ],
            ),
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          trailing: const Icon(Icons.swap_horiz_rounded, size: 20),
          onTap: () {
            if (sheet) onClose();
            onSwitch(course.courseCode, section.sectionId);
          },
        ),
    ];
  }
}
