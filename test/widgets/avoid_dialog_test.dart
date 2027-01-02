import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/core/timetable_generator_controller.dart';
import 'package:timetable_maker/widgets/generator/constraints_panel.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

void main() {
  testWidgets('the generator avoids people found by name and hours painted across the week', (t) async {
    usePreviewSurface(t, const Size(2000, 4400));
    final c = TimetableGeneratorController()
      ..addMandatoryCourse('PHY U110')
      ..addMandatoryCourse('PHY U101');
    addTearDown(c.dispose);
    final courses = [
      makeCourse(courseCode: 'PHY U110', sections: [
        makeSection(sectionId: 'P1', type: SectionType.P, instructor: 'SUTAPA ROY, Tba-phy'),
        makeSection(sectionId: 'P2', type: SectionType.P, instructor: 'Sutapa Roy, Rahul Nigam'),
      ]),
      makeCourse(courseCode: 'PHY U101', sections: [makeSection(instructor: 'Rahul Nigam')]),
    ];
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: ListenableBuilder(listenable: c, builder: (_, _) => ConstraintsPanel(controller: c, availableCourses: courses)),
    ))));
    Finder button(String row, String label) => find.descendant(
      of: find.ancestor(of: find.text(row), matching: find.byType(Row)).first,
      matching: find.text(label),
    );

    await t.tap(button('Avoid', 'Add'));
    await t.pumpAndSettle();
    expect(find.text('2 instructors'), findsOneWidget, reason: 'one person in two spellings, and no placeholder');
    await t.enterText(find.byType(TextField), 'nigam');
    await t.pumpAndSettle();
    expect(find.textContaining('PHY U110 P2, PHY U101 L1', findRichText: true), findsOneWidget);
    await t.tap(find.byType(FilterChip).last);
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(c.avoidedInstructors, ['Rahul Nigam']);

    await t.tap(button('Times to avoid', 'Add'));
    await t.pumpAndSettle();
    expect(find.text('Instructors'), findsOneWidget, reason: 'only the heading behind: this asks for hours alone');
    await t.tap(find.text('8 AM').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect([for (final a in c.avoidTimes) (a.day, a.hours.single)], [for (final d in DayOfWeek.values) (d, 1)]);
  });
}
