import 'package:flutter/material.dart';

import '../models/course.dart';
import '../services/core/registration.dart';
import '../services/core/week_options.dart';
import '../utils/datetime_utils.dart';
import '../utils/name_utils.dart';
import 'avoid_dialog.dart';
import 'timetable/course_palette.dart';

/// "Rahul Nigam, Sutapa Roy · 8 AM Mon Wed". Empty when nothing is avoided.
String avoidedSummary(Registration session) {
  final days = <int, List<DayOfWeek>>{};
  for (var h = 1; h <= 12; h++) {
    for (final d in DayOfWeek.values) {
      if (session.avoidHours.contains('${d.name} $h')) (days[h] ??= []).add(d);
    }
  }
  final n = session.avoidHours.length;
  return [
    session.avoidInstructors.map(titleCaseName).join(', '),
    days.length > 3
        ? '$n hours'
        : [
            for (final MapEntry(key: h, value: d) in days.entries)
              '${WeekShape.clock(h)} ${d.length == DayOfWeek.values.length ? 'every day' : d.map((d) => getDayName(d, abbreviated: true)).join(' ')}',
          ].join(', '),
  ].where((t) => t.isNotEmpty).join(' · ');
}

/// Whom and when to keep for last when a section fills up, or null if closed.
Future<Avoided?> chooseAvoided(BuildContext context, Registration session) {
  final palette = CoursePalette.forSections(context, session.week.selectedSections);
  return pickAvoided(
    context,
    title: 'Avoid in backups',
    subtitle: 'Sections with these always come last',
    icon: Icons.person_off_outlined,
    people: teachersOf([
      for (final item in session.week.selectedSections)
        (item.courseCode, [item.section, ...session.backups(item)]),
    ]),
    instructors: session.avoidInstructors,
    hours: {
      for (final d in DayOfWeek.values)
        for (var h = 1; h <= 12; h++)
          if (session.avoidHours.contains('${d.name} $h')) (d, h),
    },
    busy: {
      for (final s in session.week.selectedSections)
        for (final slot in WeekShape.slotsOf(s.section)) slot: palette.colorFor(s.courseCode),
    },
    hoursNote: 'Turn off the hours to avoid. These are the same hours as in Week preferences.',
  );
}
