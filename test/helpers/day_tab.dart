import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/utils/datetime_utils.dart';
import 'package:timetable_maker/widgets/timetable/timetable_agenda.dart' show todayOfWeek;

/// The tab for [day] in the phone's one-day view. Today's says "Today", so a test
/// that taps a day by its name fails once a week.
Finder dayTab(DayOfWeek day) => find.text(
  day == todayOfWeek(DateTime.now()) ? 'Today' : getDayName(day, abbreviated: true),
);
