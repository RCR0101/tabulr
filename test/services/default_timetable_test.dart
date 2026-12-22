import 'package:flutter_test/flutter_test.dart';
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
}
