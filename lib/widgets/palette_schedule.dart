part of 'command_palette.dart';

final _dayRequest = RegExp(
  r'^(?:(?:my )?(classes|schedule|free|gaps)(?: on)? )?(today|tomorrow|m|mon(?:day)?|t|tue(?:sday)?|w|wed(?:nesday)?|th|thu(?:rsday)?|f|fri(?:day)?|s|sat(?:urday)?|sun(?:day)?)$',
);
final _courseRequest = RegExp(
  r'^(?:my )?(rooms?|where is|when is|classes|schedule|instructors?|exams?|midsems?|compres?)(?: (?:for )?(.+))?$',
);

/// Split at gaps, so a second class after lunch never hides a free hour.
Iterable<List<int>> _hourBlocks(Iterable<int> hours) sync* {
  final sorted = hours.toSet().toList()..sort();
  var start = 0;
  for (var i = 1; i <= sorted.length; i++) {
    if (i == sorted.length || sorted[i] != sorted[i - 1] + 1) {
      yield sorted.sublist(start, i);
      start = i;
    }
  }
}

String _blockTime(List<int> block) {
  if (block.length == 1) return TimeSlotInfo.getHourSlotName(block.first);
  final start = ScheduleConstants.hourLabels[block.first];
  final end = TimeSlotInfo.getHourSlotName(block.last).split('-').last;
  return '$start–$end';
}

/// Answers only from the plan's chosen sections. Dates refer to the weekly
/// timetable in India, which cannot establish cancellations or holidays.
Iterable<CommandPaletteEntry> _scheduleAnswers(
  String query,
  NavigatorState nav,
  List<Timetable> plans,
  VoidCallback? Function(Timetable, WeekHour) openHour,
) sync* {
  final q = query
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceFirst(RegExp(r'\?$'), '');
  final byDay = _dayRequest.firstMatch(q);
  final lookup = _courseRequest.firstMatch(q);
  if (byDay == null && lookup == null) return;
  if (byDay != null && byDay[1] == null && !['today', 'tomorrow'].contains(q)) {
    return;
  }
  final intent = byDay?[1] ?? lookup?[1] ?? 'classes';
  final rawSubject = byDay == null ? (lookup![2] ?? '') : '';
  final sectionId = _sectionId.firstMatch(rawSubject)?.group(0);
  final subject = rawSubject.replaceAll(_sectionId, '').trim();
  final dayInput = byDay?[2];
  final india = DateTime.now().toUtc().add(
    const Duration(hours: 5, minutes: 30),
  );
  final dayIndex = switch (dayInput) {
    null => null,
    'today' => india.weekday - 1,
    'tomorrow' => india.weekday % 7,
    _ => const [
      'monday',
      'tuesday',
      'wednesday',
      'thursday',
      'friday',
      'saturday',
      'sunday',
    ].indexWhere((name) => name.startsWith(dayInput)),
  };
  final day =
      dayIndex != null && dayIndex < DayOfWeek.values.length
          ? DayOfWeek.values[dayIndex]
          : null;
  final free = intent == 'free' || intent == 'gaps';
  final exams =
      intent.startsWith('exam') ||
      intent.startsWith('midsem') ||
      intent.startsWith('compre');
  if ((intent.startsWith('when') || intent.startsWith('where')) &&
      subject.isEmpty) {
    return;
  }

  for (final tt in plans) {
    final name = tt.name.isEmpty ? 'My timetable' : tt.name;
    final sections = tt.selectedSections;
    final unknown = sections.any((s) => s.section.isUnscheduled);
    final dayName = day == null ? 'Sunday' : getDayName(day);
    final week =
        '$name · Weekly timetable${unknown ? " · Some times unknown" : ""}';
    void stats() =>
        showTimetableStats(nav.context, timetable: () => tt, canSwitch: false);
    VoidCallback? openCourse(String code) =>
        tt.campus == CampusService.currentCampus
            ? () => nav.push(CourseScreen.route(code))
            : null;
    CommandPaletteEntry answer(
      String key,
      String label,
      String detail,
      IconData icon, {
      int order = 0,
      VoidCallback? open,
    }) => CommandPaletteEntry(
      id: 'schedule/${tt.id}/$key',
      label: label,
      subtitle: detail,
      category: CommandCategory.context,
      icon: icon,
      score: 150 - order * .01,
      preview: sections,
      onSelect: open ?? stats,
    );
    if (dayIndex == 6) {
      yield answer(
        'sun',
        'No Sunday slots in the timetable',
        week,
        Icons.calendar_today_outlined,
      );
      continue;
    }
    if (free && day != null) {
      final busy = WeekShape.of(sections.map((s) => s.section)).hours[day]!;
      final blocks = _hourBlocks(
        ScheduleConstants.classHours.where((h) => !busy.contains(h)),
      );
      if (blocks.isEmpty) {
        yield answer(
          'busy',
          'No free slots · $dayName',
          week,
          Icons.event_busy_outlined,
        );
      }
      for (final block in blocks) {
        final open = openHour(tt, (day, block.first));
        yield answer(
          'free/${block.first}',
          '$dayName · ${_blockTime(block)}',
          [
            unknown ? 'No listed class · Some times unknown' : 'Free in weekly timetable',
            name,
            if (open != null)
              'See classes that fit${block.length > 1 ? ' at ${ScheduleConstants.hourLabels[block.first]}' : ''}',
          ].join(' · '),
          open: open,
          Icons.event_available_outlined,
          order: block.first,
        );
      }
      continue;
    }
    final codes = sections.map((s) => s.courseCode).toSet();
    final courses = {
      for (final course in tt.availableCourses)
        if (codes.contains(course.courseCode)) course.courseCode: course,
    };
    bool matches(String code) =>
        subject.isEmpty ||
        courseMatches(code, courses[code]?.courseTitle ?? '', subject);
    if (exams) {
      final found = <({Course course, String kind, ExamSchedule exam})>[];
      for (final c in courses.values.where((c) => matches(c.courseCode))) {
        if (!intent.startsWith('compre') && c.midSemExam != null) {
          found.add((course: c, kind: 'Midsem', exam: c.midSemExam!));
        }
        if (!intent.startsWith('midsem') && c.endSemExam != null) {
          found.add((course: c, kind: 'Compre', exam: c.endSemExam!));
        }
      }
      found.sort((a, b) {
        final date = a.exam.date.compareTo(b.exam.date);
        if (date != 0) return date;
        final times = ExamSlotConstants.campusExamStartTimes[tt.campus.code];
        int minutes(TimeSlot slot) =>
            (times?[slot]?.first ?? 0) * 60 + (times?[slot]?.last ?? 0);
        return minutes(a.exam.timeSlot).compareTo(minutes(b.exam.timeSlot));
      });
      if (found.isEmpty && (subject.isEmpty || codes.any(matches))) {
        yield answer(
          'exams',
          'No exam listed',
          name,
          Icons.event_note_outlined,
        );
      }
      for (final (i, item) in found.indexed) {
        final code = item.course.courseCode;
        final time = TimeSlotInfo.getTimeSlotName(
          item.exam.timeSlot,
          campus: tt.campus.code,
        );
        yield answer(
          'exam/$code/${item.kind}',
          '$code · ${item.kind}',
          '${formatDayMonthYear(item.exam.date)} · $time · $name',
          Icons.event_note_outlined,
          order: i,
          open: openCourse(code),
        );
      }
      continue;
    }

    var count = 0;
    for (final selected in sections) {
      final code = selected.courseCode;
      if (!matches(code) ||
          (sectionId != null &&
              selected.sectionId.toLowerCase() != sectionId)) {
        continue;
      }
      final section = selected.section;
      final label = '$code ${selected.sectionId}';
      final room =
          section.room.trim().isEmpty ? 'Room unlisted' : section.room.trim();
      final teacher =
          section.instructor.trim().isEmpty
              ? 'Instructor unlisted'
              : section.instructor.trim();
      if (day != null) {
        final hours = WeekShape.slotsOf(
          section,
        ).where((s) => s.$1 == day).map((s) => s.$2);
        for (final block in _hourBlocks(hours)) {
          count++;
          yield answer(
            '$label/${block.first}',
            '${_blockTime(block)} · $label',
            '$dayName · $room · $name · Weekly',
            Icons.schedule_rounded,
            order: block.first,
            open: openCourse(code),
          );
        }
      } else {
        final schedule =
            section.isUnscheduled
                ? 'Time unlisted'
                : [
                  for (final entry in section.schedule)
                    for (final block in _hourBlocks(entry.hours))
                      '${entry.days.map((day) => getDayName(day, abbreviated: true)).join(" ")} · ${_blockTime(block)}',
                ].join(' · ');
        final instructor = intent.startsWith('instructor');
        yield answer(
          label,
          '$label · ${instructor ? teacher : room}',
          '$schedule · $name',
          instructor ? Icons.person_outline_rounded : Icons.place_outlined,
          open: openCourse(code),
        );
      }
    }
    if (day != null && count == 0) {
      yield answer(
        'empty',
        'No listed classes · $dayName',
        week,
        Icons.event_available_outlined,
      );
    }
  }
}
