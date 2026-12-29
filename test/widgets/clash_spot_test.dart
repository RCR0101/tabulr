import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/clash_detector.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/widgets/timetable/swap_highlight.dart';

import '../helpers/test_data.dart';

void main() {
  test('a clash is found at its first hour, between the sections it names', () {
    final a = makeCourse(courseCode: 'CS F211', sections: [
      makeSection(days: [DayOfWeek.M], hours: [2]),
      makeSection(sectionId: 'L10', days: [DayOfWeek.F], hours: [9]),
    ]);
    final b = makeCourse(courseCode: 'CS F212', sections: [
      makeSection(days: [DayOfWeek.Th, DayOfWeek.F], hours: [8, 9]),
    ]);
    final picks = [
      for (final (c, i) in [(a, 0), (a, 1), (b, 0)])
        makeSelectedSection(
          courseCode: c.courseCode,
          sectionId: c.sections[i].sectionId,
          section: c.sections[i],
        ),
    ];
    final slots = TimetableService().generateTimetableSlots(picks, [a, b]);
    final clash = ClashDetector.detectClashes(picks, [a, b]).single;
    final spot = ClashSpot.of(clash, slots)!;
    expect((spot.day, spot.hour), (DayOfWeek.F, 9));
    expect(spot.sections, {'CS F211-L10', 'CS F212-L1'});

    // An exam clash is not in the week.
    final exam = ClashWarning(
      type: ClashType.midSemExam,
      message: 'Midsem clash on 8 Mar',
      conflictingCourses: const ['CS F211', 'CS F212'],
      severity: ClashSeverity.error,
    );
    expect(ClashSpot.of(exam, slots), isNull);
  });
}
