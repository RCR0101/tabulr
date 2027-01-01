part of 'command_palette.dart';

final _closedSection = RegExp(r'\b(?:full|closed|replace|swap)\b');
final _sectionId = RegExp(r'\b[ltpri]\d{1,2}[a-z]*\b');
final _freeTime = RegExp(
  r'^(?:free\s+|(?=\w{3}))(m|mon(?:day)?|t|tue(?:sday)?|w|wed(?:nesday)?|th|thu(?:rsday)?|f|fri(?:day)?|s|sat(?:urday)?)\s+(?:at\s+)?(\d{1,2})(?::00)?\s*(am|pm)?$',
);

Iterable<CommandPaletteEntry> _planningEntries(
  String q,
  NavigatorState nav,
  CommandPalette palette,
) sync* {
  final saved = CommandPaletteActions.savedTimetables;
  final active = palette.activePlan;
  final plans = <Timetable>[
    if (active != null) active,
    for (final item in saved)
      if (item.timetable case final tt? when tt.id != active?.id) tt,
  ];
  // An exact match only. Keep the surprise out of suggestions and recents.
  if (RegExp(r'^take\s+lite$').hasMatch(q)) {
    final plan = active ?? TakeLite.savedWeek(plans);
    yield CommandPaletteEntry(
      id: 'take-lite',
      label: 'Take lite',
      subtitle: 'LITE F000 · Attendance optional',
      category: CommandCategory.action,
      icon: Icons.bedtime_outlined,
      score: 200,
      onSelect: () => TakeLite.show(nav.context, plan),
    );
    return;
  }
  final pool =
      ElectivePool.values
          .where(
            (p) => [
              '${p.short.toLowerCase()} fits',
              'fits ${p.short.toLowerCase()}',
              '${p.label.toLowerCase()} fits',
            ].contains(q),
          )
          .firstOrNull;
  if (pool != null && AppTools.of(AppTool.electives).isReachable) {
    yield CommandPaletteEntry(
      label: '${pool.label} electives that fit',
      subtitle: active?.name ?? 'Choose a week in Electives',
      category: CommandCategory.action,
      score: 130,
      icon: pool.icon,
      onSelect:
          () => nav.push(
            FadeSlidePageRoute<void>(
              page: DeferredScreen(
                load: electives.loadLibrary,
                builder:
                    () => electives.ElectivesScreen(
                      initialPool: pool,
                      selectionLink: palette.selectionLink,
                    ),
              ),
            ),
          ),
    );
  }
  if (q.startsWith('compare ') &&
      AppTools.of(AppTool.compareTimetables).isReachable) {
    final names = q.substring(8).trim();
    for (final a in plans) {
      final first = a.name.toLowerCase().trim();
      if (first.isEmpty || !names.startsWith('$first ')) continue;
      final rest = names
          .substring(first.length)
          .trim()
          .replaceFirst(RegExp(r'^(vs\.?|and|with|to) '), '');
      for (final b in plans) {
        if (b.campus != a.campus ||
            b.id == a.id ||
            b.name.toLowerCase().trim() != rest) {
          continue;
        }
        yield CommandPaletteEntry(
          id: 'compare/${a.id}/${b.id}',
          label: 'Compare ${a.name} and ${b.name}',
          subtitle: 'See changed classes, gaps and free days',
          icon: Icons.compare_arrows,
          category: CommandCategory.action,
          score: 130,
          onSelect:
              () => nav.push(
                FadeSlidePageRoute<void>(
                  page: TimetableComparisonScreen(presetTimetables: [a, b]),
                ),
              ),
        );
      }
    }
    return;
  }
  /// Shows what fits a free hour. Null when that week can't be edited from here.
  VoidCallback? openHour(Timetable tt, WeekHour at) {
    if (active != null) {
      final open = palette.onFreeHour;
      return open == null ? null : () => open(at);
    }
    final open = saved.where((i) => i.id == tt.id).firstOrNull?.onFreeHour;
    return open == null ? null : () => open(nav, at);
  }

  yield* _scheduleAnswers(q, nav, active == null ? plans : [active], openHour);
  final full = _closedSection.hasMatch(q);
  final section = _sectionId.firstMatch(q)?.group(0)?.toUpperCase();
  final course = q
      .replaceAll(_closedSection, '')
      .replaceAll(_sectionId, '')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
  final free = _freeTime.firstMatch(q);
  final early = RegExp(r'^(?:my )?8\s*ams?$').hasMatch(q);
  final exam = q == 'next exam' || q == 'my next exam';
  if (!full && free == null && !early && !exam) return;
  for (final tt in active == null ? plans : [active]) {
    final name = tt.name.isEmpty ? 'My timetable' : tt.name;
    final sections = tt.selectedSections;
    final byCode = {for (final c in tt.availableCourses) c.courseCode: c};
    void stats() =>
        showTimetableStats(nav.context, timetable: () => tt, canSwitch: false);
    VoidCallback? openCourse(String code) =>
        tt.campus == CampusService.currentCampus
            ? () => nav.push(CourseScreen.route(code))
            : null;
    if (full) {
      final savedRepair =
          saved.where((item) => item.id == tt.id).firstOrNull?.onRepair;
      if (active == null ? savedRepair == null : palette.onRepair == null) {
        continue;
      }
      for (final s in sections) {
        final code = s.courseCode;
        if (section != null &&
            s.sectionId.toUpperCase().replaceAll(RegExp(r'\s'), '') !=
                section) {
          continue;
        }
        if (course.isEmpty && section == null) continue;
        if (course.isNotEmpty &&
            !(courseNicknames[course]?.containsKey(code) ?? false) &&
            code.toLowerCase().replaceAll(' ', '') !=
                course.replaceAll(RegExp(r'[\s-]'), '') &&
            !(byCode[code]?.courseTitle.toLowerCase().contains(course) ??
                false)) {
          continue;
        }
        final target = (code: code, id: s.sectionId);
        yield CommandPaletteEntry(
          id: 'repair/${tt.id}/$code/${s.sectionId}',
          score: 140,
          label: 'Replace $code ${s.sectionId}',
          subtitle: '$name · Review alternatives before applying',
          icon: Icons.find_replace,
          category: CommandCategory.context,
          preview: sections,
          onSelect: () {
            if (active != null) {
              palette.onRepair!(target, q);
            } else {
              savedRepair!(nav, target);
            }
          },
        );
      }
      continue;
    }
    if (free != null) {
      final input = free[1]!;
      final day = DayOfWeek.values.firstWhere(
        (d) =>
            getDayName(d).toLowerCase().startsWith(input) &&
            (input != 't' || d == DayOfWeek.T),
      );
      var hour = int.parse(free[2]!);
      if (free[3] != null && (hour == 0 || hour > 12)) return;
      if (free[3] == 'am' && hour == 12) hour = 0;
      if (hour > 0 &&
          hour < 12 &&
          (free[3] == 'pm' || (free[3] == null && hour < 8))) {
        hour += 12;
      }
      if (hour < 8 || hour > 19) return;
      final when =
          '${getDayName(day)} ${ScheduleConstants.hourLabels[hour - 7]}';
      final taken = [
        for (final s in sections)
          if (WeekShape.slotsOf(s.section).contains((day, hour - 7))) s.courseCode,
      ];
      final busy = [
        for (final s in sections)
          if (WeekShape.slotsOf(s.section).contains((day, hour - 7)))
            '${s.courseCode} ${s.sectionId}',
      ];
      final unknown = sections.any((s) => s.section.isUnscheduled);
      final open =
          busy.isEmpty ? openHour(tt, (day, hour - 7)) : openCourse(taken.first);
      yield CommandPaletteEntry(
        label:
            busy.isEmpty
                ? '${unknown ? 'No listed class' : 'Free'} · $when'
                : '${busy.join(', ')} · $when',
        subtitle: [
          name,
          if (unknown) 'Some times unknown',
          if (busy.isEmpty && open != null) 'See classes that fit',
        ].join(' · '),
        icon: Icons.schedule,
        category: CommandCategory.context,
        score: 130,
        preview: sections,
        onSelect: open ?? stats,
      );
    } else if (early) {
      final starts = [
        for (final s in sections)
          for (final (day, hour) in WeekShape.slotsOf(s.section))
            if (hour == 1) '${day.name} ${s.courseCode} ${s.sectionId}',
      ];
      final unknown = sections.any((s) => s.section.isUnscheduled);
      yield CommandPaletteEntry(
        label: '${starts.length} weekly 8 AM starts · $name',
        subtitle: [
          if (unknown) 'Some times unknown',
          if (starts.isEmpty) 'No 8 AM classes listed' else starts.join(' · '),
        ].join(' · '),
        icon: Icons.wb_sunny_outlined,
        category: CommandCategory.context,
        score: 130,
        preview: sections,
        onSelect: stats,
      );
    } else if (exam) {
      final upcoming = [
        for (final code in sections.map((s) => s.courseCode).toSet())
          if (byCode[code] case final course?)
            if (nextExam(course, tt.campus.code) case final exam?) exam,
      ]..sort((a, b) => a.start.compareTo(b.start));
      final next = upcoming.firstOrNull;
      yield CommandPaletteEntry(
        label:
            next == null
                ? 'No upcoming exam listed'
                : '${next.code} ${next.kind} · ${formatDayMonth(next.start)}',
        subtitle: next == null ? name : '${next.time} · $name',
        icon: Icons.event_note,
        category: CommandCategory.context,
        score: 130,
        onSelect: (next == null ? null : openCourse(next.code)) ?? stats,
      );
      if (next != null && tt.campus == CampusService.currentCampus &&
          AppDestinations.of(DrawerScreen.acadDrives).isVisible) {
        yield CommandPaletteEntry(
          label: 'Past papers: ${next.code}',
          subtitle: '${next.kind} · ${formatDayMonth(next.start)}',
          icon: Icons.article_outlined,
          category: CommandCategory.course,
          score: 115,
          onSelect: () {
            AppShell.requestAcadCourse(next.code, papers: true);
            palette.onNavigate(DrawerScreen.acadDrives);
          },
        );
      }
      if (next != null &&
          AppDestinations.of(DrawerScreen.examSeating).isVisible &&
          tt.campus == CampusService.currentCampus) {
        yield CommandPaletteEntry(
          label: 'Look up my exam room',
          subtitle: '${next.code} ${next.kind}',
          icon: Icons.event_seat,
          category: CommandCategory.navigation,
          score: 120,
          onSelect: () => palette.onNavigate(DrawerScreen.examSeating),
        );
      }
    }
  }
}
