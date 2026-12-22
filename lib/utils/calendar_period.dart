import '../models/course.dart';

enum CalendarPeriod { classes, midsem, endsem }

int calendarDayIndex(DateTime date) => date.weekday - DateTime.monday;

DayOfWeek? calendarDayForIndex(int index) =>
    index >= 0 && index < DayOfWeek.values.length
        ? DayOfWeek.values[index]
        : null;

CalendarPeriod calendarPeriodForDate(
  DateTime date, {
  required DateTime midsemStart,
  required DateTime midsemEnd,
  required DateTime endsemStart,
  required DateTime endsemEnd,
}) {
  if (!date.isBefore(midsemStart) && !date.isAfter(midsemEnd)) {
    return CalendarPeriod.midsem;
  }
  if (!date.isBefore(endsemStart) && !date.isAfter(endsemEnd)) {
    return CalendarPeriod.endsem;
  }
  return CalendarPeriod.classes;
}

/// The cancelled slots worth saving. Each starts with its week's Monday
/// ("2026-08-03:class-M-2"); weeks over a month old are dropped so the saved
/// list stops growing.
List<String> keepRecentCancellations(Iterable<String> cancelled, DateTime now) {
  final oldest = now.subtract(const Duration(days: 35));
  return [
    for (final c in cancelled)
      if (DateTime.tryParse(c.split(':').first)?.isAfter(oldest) ?? false) c,
  ];
}
