import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable_constraints.dart';
import 'package:timetable_maker/models/timetable_display.dart';
import 'package:timetable_maker/services/core/timetable_generator.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/services/data/campus_service.dart';
import 'package:timetable_maker/widgets/take_lite.dart';
import 'package:timetable_maker/widgets/timetable/course_palette.dart';
import 'package:timetable_maker/widgets/timetable/timetable_grid.dart';

import 'registration_flow.dart' show Measure;
import 'test_data.dart';

/// Run after the guest registration flow. Time the solver separately from
/// frame scheduling, then render its actual results in the same week grid.
Future<List<int>> planningProfile(WidgetTester t, Measure measure) async {
  final courses = [
    for (var i = 0; i < 6; i++)
      makeCourse(
        courseCode: 'TEST F${201 + i}',
        courseTitle: 'Topics in Engineering $i',
        sections: [
          for (var j = 0; j < 4; j++)
            makeSection(
              sectionId: 'L${j + 1}',
              days:
                  j.isEven
                      ? [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F]
                      : [DayOfWeek.T, DayOfWeek.Th, DayOfWeek.S],
              hours: [1 + i + j ~/ 2],
            ),
        ],
      ),
  ];
  final codes = courses.map((c) => c.courseCode).toList();
  final constraints = TimetableConstraints(mandatoryCourses: codes);
  final durations = <int>[];
  late List<GeneratedTimetable> options;
  await t.runAsync(() async {
    for (var i = 0; i < 5; i++) {
      final clock = Stopwatch()..start();
      options = await TimetableGenerator.generateTimetables(
        courses,
        constraints,
      );
      durations.add(clock.elapsedMicroseconds);
    }
  });
  expect(options.length, greaterThanOrEqualTo(24));
  final weeks = [
    for (final plan in options.take(24))
      TimetableService().generateTimetableSlots([
        for (final pick in plan.sections)
          makeSelectedSection(
            courseCode: pick.courseCode,
            sectionId: pick.sectionId,
            section: pick.section,
          ),
      ], courses),
  ];
  final index = ValueNotifier(0);
  addTearDown(index.dispose);
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder<int>(
          valueListenable: index,
          builder:
              (context, i, _) => TimetableGrid(
                slots: weeks[i],
                layout: TimetableLayout.vertical,
                size: TimetableSize.medium,
                palette: CoursePalette.forCourses(context, codes),
              ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  await measure('grid', () async {
    for (var i = 1; i < weeks.length; i++) {
      index.value = i;
      await t.pump(const Duration(milliseconds: 32));
    }
    expect(
      t.widget<TimetableGrid>(find.byType(TimetableGrid)).slots,
      same(weeks.last),
    );
  });

  final original = CampusService.currentCampus;
  addTearDown(() => CampusService.setCampus(original));
  for (final campus in Campus.values) {
    await CampusService.setCampus(campus);
    unawaited(TakeLite.show(t.element(find.byType(TimetableGrid)), null));
    await t.pumpAndSettle();
    final start = find.textContaining('A minute ');
    await Scrollable.ensureVisible(t.element(start), alignment: .5);
    await t.pumpAndSettle();
    await measure('minute_${campus.name}', () async {
      await t.tap(start.hitTestable());
      await t.pump();
      // Include both the camera move and steady animation after it settles.
      await t.pump(const Duration(seconds: 3));
      expect(find.text('Back to class'), findsOneWidget);
      await t.tap(find.text('Back to class'));
      await t.pumpAndSettle();
    });
    final bunk = find.text('Bunk this class');
    await t.ensureVisible(bunk);
    await t.tap(bunk);
    await t.pumpAndSettle();
    expect(find.byType(TakeLite), findsNothing);
  }
  return durations;
}
