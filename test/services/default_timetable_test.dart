import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/user_settings.dart';
import 'package:timetable_maker/screens/exam_seating_screen.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/services/data/campus_service.dart';

import '../helpers/test_data.dart';

void main() {
  test('opens on the current campus, then the latest edit', () {
    final here = CampusService.currentCampus;
    final elsewhere = Campus.values.firstWhere((c) => c != here);
    final old = makeTimetable(id: 'old', campus: here)
        .copyWith(updatedAt: DateTime(2026, 1, 1));
    final latest = makeTimetable(id: 'latest', campus: here)
        .copyWith(updatedAt: DateTime(2026, 8, 1));
    final away = makeTimetable(id: 'away', campus: elsewhere)
        .copyWith(updatedAt: DateTime(2026, 9, 1));
    expect(defaultTimetable([old, away, latest])?.id, 'latest');
    expect(defaultTimetable([away])?.id, 'away');
    expect(defaultTimetable([]), isNull);
  });

  test('the chosen timetable wins, and a deleted one is forgotten', () {
    final a = makeTimetable(id: 'a');
    final b = makeTimetable(id: 'b');
    expect(chosenTimetable([a, b], 'a')?.id, 'a');
    expect(chosenTimetable([b], 'a'), isNull);
    expect(chosenTimetable([a, b], ''), isNull);

    final settings = UserSettings.defaultSettings('me')
        .copyWith(defaultTimetableId: 'a');
    expect(UserSettings.fromJson(settings.toJson()).defaultTimetableId, 'a');
    expect(settings.removeTimetableSettings('b').defaultTimetableId, 'a');
    expect(settings.removeTimetableSettings('a').defaultTimetableId, '');
  });

  test('the exam plan keeps this semester and drops an old saved list', () {
    expect(examPlanCodes(['CS F211'], []), {'CS F211'});
    expect(examPlanCodes([], ['CS F211']), {'CS F211'});
    expect(examPlanCodes(['CS F211'], ['BIO F110']), {'CS F211'});
    expect(
      examPlanCodes(['CS F211', 'MATH F211'], ['CS F211', 'HSS F234']),
      {'CS F211', 'MATH F211', 'HSS F234'},
    );
  });
}
