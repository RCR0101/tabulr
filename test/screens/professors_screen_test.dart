import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/course_history.dart';
import 'package:timetable_maker/screens/professors_screen.dart';
import 'package:timetable_maker/services/data/campus_service.dart';
import 'package:timetable_maker/services/data/course_history_service.dart';
import 'package:timetable_maker/services/data/professor_service.dart';

void main() {
  testWidgets('Faculty follows a campus switched on another page', (tester) async {
    SharedPreferences.setMockInitialValues({});
    CourseHistoryService().seedForTest(CourseHistory.fromBundle(const []));
    final before = CampusService.currentCampus;
    ProfessorService().seedForTest(const []);
    await tester.pumpWidget(const MaterialApp(home: ProfessorsScreen()));
    await tester.pump(const Duration(seconds: 1));
    var loads = 0;
    void count() {
      if (ProfessorService().isLoading) loads++;
    }
    ProfessorService().addListener(count);
    addTearDown(() => ProfessorService().removeListener(count));

    await CampusService.setCampus(Campus.values.firstWhere((c) => c != before));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(loads, greaterThan(0));

    await CampusService.setCampus(before);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
