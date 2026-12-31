import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable_constraints.dart';
import 'package:timetable_maker/screens/timetable_comparison_screen.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/generated_timetable_card.dart';
import 'package:timetable_maker/widgets/timetable_generator_widget.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

/// Six courses with a few sections each, like a second-year week.
List<Course> _term() {
  final r = Random(4);
  Section section(String id, SectionType type, List<DayOfWeek> days, List<int> hours, String who) => Section(
        sectionId: id, type: type, instructor: who, room: 'F10${r.nextInt(9)}',
        schedule: [ScheduleEntry(days: days, hours: hours)]);
  const mwf = [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F], tts = [DayOfWeek.T, DayOfWeek.Th];
  return [
    makeCourse(courseCode: 'CS F211', courseTitle: 'Data Structures and Algorithms', sections: [
      section('L1', SectionType.L, mwf, [2], 'Dr. A Rao'), section('L2', SectionType.L, tts, [3], 'Dr. S Iyer'),
      section('P1', SectionType.P, [DayOfWeek.F], [7, 8], 'Dr. A Rao'), section('P2', SectionType.P, [DayOfWeek.W], [7, 8], 'Dr. K Menon')]),
    makeCourse(courseCode: 'CS F241', courseTitle: 'Microprocessors and Interfacing', sections: [
      section('L1', SectionType.L, tts, [4], 'Dr. P Shah'), section('L2', SectionType.L, mwf, [5], 'Dr. P Shah'),
      section('T1', SectionType.T, [DayOfWeek.S], [1], 'Dr. P Shah'), section('T2', SectionType.T, [DayOfWeek.Th], [1], 'Dr. N Gupta')]),
    makeCourse(courseCode: 'MATH F211', courseTitle: 'Mathematics III', sections: [
      section('L1', SectionType.L, mwf, [3], 'Dr. V Das'), section('L2', SectionType.L, mwf, [9], 'Dr. R Jain'),
      section('T1', SectionType.T, [DayOfWeek.T], [1], 'Dr. V Das'), section('T2', SectionType.T, [DayOfWeek.T], [8], 'Dr. V Das'), section('T3', SectionType.T, [DayOfWeek.T], [8], 'Dr. R Jain')]),
    makeCourse(courseCode: 'ECON F211', courseTitle: 'Principles of Economics', sections: [
      section('L1', SectionType.L, tts, [2], 'Dr. M Bose'), section('L2', SectionType.L, tts, [9], 'Dr. M Bose')]),
    makeCourse(courseCode: 'HSS F222', courseTitle: 'Linguistics', sections: [
      section('L1', SectionType.L, mwf, [4], 'Dr. T Khan'), section('L2', SectionType.L, [DayOfWeek.S], [2, 3], 'Dr. T Khan')]),
  ];
}

void main() {
  setUpAll(loadPreviewFont);
  for (final (name, size) in [('desktop', const Size(2880, 1800)), ('phone', const Size(780, 1688)), ('small phone', const Size(640, 1136))]) {
    testWidgets('options are grouped, and four can be compared on $name', (tester) async {
      usePreviewSurface(tester, size);
      if (name == 'small phone') {
        tester.platformDispatcher.textScaleFactorTestValue = 1.35;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }
      final term = _term();
      final chosen = <GeneratedTimetable>[];
      await tester.pumpWidget(RepaintBoundary(child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeService().getLightThemeData(AppTheme.tabulr),
        home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: TimetableGeneratorWidget(
          availableCourses: term, onTimetableSelected: chosen.add,
          mandatory: {for (final c in term) c.courseCode}))),
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generate Timetables'));
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Best matches (4)'), findsOneWidget);
      await capturePreview(tester, 'generator_results_$name');
      await tester.scrollUntilVisible(find.textContaining('more like it'), 300, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.textContaining('more like it').first);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('more like it').first);
      await tester.pumpAndSettle();
      await capturePreview(tester, 'generator_details_$name');
      expect(find.text('Same hours, other sections'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      // The fifth is refused.
      for (var i = 1; i <= 9; i += 2) {
        final card = find.ancestor(of: find.text('Option $i'), matching: find.byType(GeneratedTimetableCard));
        await tester.scrollUntilVisible(card, i == 1 ? -400 : 200, scrollable: find.byType(Scrollable).last);
        final tick = find.descendant(of: card, matching: find.text('Compare'));
        await tester.ensureVisible(tick);
        await tester.pumpAndSettle();
        await tester.tap(tick);
        await tester.pumpAndSettle();
      }
      expect(find.text('Options 1, 3, 5, 7'), findsOneWidget);
      await capturePreview(tester, 'generator_picked_$name');
      await tester.tap(find.textContaining(RegExp(r'^Compare \d')));
      await tester.pumpAndSettle();
      await capturePreview(tester, 'generator_compare_$name');
      if (name == 'desktop') {
        await tester.tap(find.text('All weeks'));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'generator_compare_weeks_$name');
      }
      if (name == 'desktop') {
        await tester.tap(find.text('What differs'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Select').hitTestable().at(1));
      await tester.pumpAndSettle();
      expect(find.byType(TimetableComparisonScreen), findsNothing);
      // Option 3's lab, which is what sets it apart from the first.
      expect(chosen.single.sections.map((s) => '${s.courseCode} ${s.sectionId}'), contains('CS F211 P2'));
      expect(tester.takeException(), isNull);
    });
  }
}
