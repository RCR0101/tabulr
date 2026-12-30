import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/core/registration.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/registration_practice.dart';
import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

/// Every step of a practice run, on a small phone and a computer.
void main() {
  setUpAll(loadPreviewFont);
  for (final (name, size, dark) in [
    ('phone', const Size(720, 1280), false),
    ('desktop', const Size(1800, 1500), true),
  ]) {
    testWidgets('practice run - $name', (t) async {
      usePreviewSurface(t, size);
      final week = makeTimetable(courses: [
        makeCourse(courseCode: 'CS F363', courseTitle: 'Compiler Construction', sections: [
          makeSection(hours: [2]),
          makeSection(sectionId: 'L2', hours: [5]),
          makeSection(sectionId: 'L3', hours: [8]),
        ]),
        makeCourse(courseCode: 'CS F303', courseTitle: 'Computer Networks', sections: [makeSection(hours: [3])]),
        makeCourse(courseCode: 'BIOT F422', courseTitle: 'Nanobiotechnology', sections: [makeSection(hours: [9])]),
      ]);
      final themes = ThemeService();
      await t.pumpWidget(RepaintBoundary(child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: dark ? themes.getDarkThemeData(AppTheme.githubDark) : themes.getLightThemeData(AppTheme.githubDark),
        home: Scaffold(body: Builder(builder: (context) => Center(child: TextButton(
          onPressed: () => practiseRegistration(context, Registration(week)..applySetup(['CS F363 L|L3'])),
          child: const Text('open'),
        )))),
      )));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      Future<void> step(String shot, [String? press]) async {
        if (press != null) {
          await t.tap(find.textContaining(press).first);
          await t.pumpAndSettle();
        }
        await capturePreview(t, 'practice_${name}_$shot');
        expect(t.takeException(), isNull);
      }

      await step('1_ask');
      await step('2_full', 'Full');
      await step('3_next', 'Take L3');
      await t.tap(find.text('Selected'));
      await t.pumpAndSettle();
      await step('4_stuck', 'Full');
      await t.tap(find.text('Drop course'));
      await t.pumpAndSettle();
      await t.tap(find.text('Selected'));
      await t.pumpAndSettle();
      await step('5_done');
      await t.tap(find.text('Choose backups'));
      await t.pumpAndSettle();
      expect(find.byType(RegistrationPractice), findsNothing);
    });
  }
}
