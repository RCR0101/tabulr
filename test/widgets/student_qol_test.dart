import 'package:timetable_maker/widgets/generator/presets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/timetable_constraints.dart';
import 'package:timetable_maker/services/core/plan_journal.dart';
import 'package:timetable_maker/services/core/timetable_generator_controller.dart';
import 'package:timetable_maker/services/core/timetable_ranker.dart';
import 'package:timetable_maker/services/core/week_comparison.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';
import 'package:timetable_maker/utils/course_filters.dart';
import 'package:timetable_maker/widgets/command_palette.dart';
import 'package:timetable_maker/widgets/common/section_actions.dart';
import 'package:timetable_maker/widgets/search_filter_widget.dart';
import 'package:timetable_maker/widgets/timetable/swap_highlight.dart';
import 'package:timetable_maker/widgets/timetable/timetable_blocks.dart';
import '../helpers/test_data.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('apply a starter preset from the phone generator', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final controller = TimetableGeneratorController()..addMandatoryCourse('A');
    addTearDown(controller.dispose);
    await t.pumpWidget(
      MaterialApp(home: Scaffold(body: GeneratorPresets(controller))),
    );
    await t.tap(find.text('Generator presets'));
    await t.pumpAndSettle();
    await t.tap(find.text('Keep Friday free'));
    await t.pumpAndSettle();
    expect(controller.freeDayPreference, [DayOfWeek.F]);
    expect(controller.requireFreeDays, isTrue);
    expect(controller.mandatoryCourses, ['A']);
  });

  test(
    'a preset restores hard and soft constraints without replacing courses',
    () {
      final source =
          TimetableGeneratorController()
            ..addMandatoryCourse('A')
            ..setHoursWindow(startSlot: 3, endSlot: 8)
            ..requireHoursWindow = true
            ..toggleFreeDayPreference(DayOfWeek.F)
            ..requireFreeDays = true
            ..minimizeGaps = true
            ..addLabAvoidance(LabAvoidance(day: DayOfWeek.M, hours: [4, 5]))
            ..setAxisImportance(RankAxis.timeFit, AxisImportance.high)
            ..setInstructorRankings({
              'A': InstructorRankings(lectureInstructors: ['Jane']),
            });
      final encoded = GeneratorPreset.capture('Late start', source).encode();
      final target = TimetableGeneratorController()..addMandatoryCourse('B');
      target.applyPreset(GeneratorPreset.decode(encoded)!);
      expect(target.mandatoryCourses, ['B']);
      expect(target.requireFreeDays, isTrue);
      expect(target.earliestStartSlot, 3);
      expect(target.avoidLabs.single.hours, [4, 5]);
      expect(target.axisImportance[RankAxis.timeFit], AxisImportance.high);
      expect(GeneratorPreset.capture('Late start', target).encode(), encoded);
      expect(GeneratorPreset.decode('bad'), isNull);
      source.dispose();
      target.dispose();
    },
  );

  test('comparison counts only direct, same-type alternatives', () {
    final a = makeCourse(
      sections: [
        makeSection(),
        makeSection(sectionId: 'L2', hours: [3]),
      ],
      midSemExam: makeExam(),
    );
    final b = makeCourse(
      courseCode: 'B',
      sections: [
        makeSection(hours: [3]),
        makeSection(sectionId: 'T1', type: SectionType.T, hours: [6]),
      ],
      midSemExam: makeExam(date: DateTime(2026, 5, 11)),
    );
    final pair = WeekComparison(makeTimetable(courses: [a, b]));
    expect(pair.withoutBackup, 2);
    expect(pair.latestFinish, '10:50 AM');
    expect(pair.closeExamPairs, 1);
    // Three exams on one day are three pairs, not two.
    final sameDay = [for (final c in ['A', 'B', 'C']) makeCourse(courseCode: c, sections: [makeSection()], midSemExam: makeExam())];
    expect(WeekComparison(makeTimetable(courses: sameDay)).closeExamPairs, 3);
    expect(WeekComparison(makeTimetable(courses: sameDay)).clashes, greaterThan(0));
    expect(WeekComparison(makeTimetable(courses: [a])).withoutBackup, 0);
    expect(WeekComparison(makeTimetable()).withoutBackup, isNull);
  });

  test('section pins persist separately for each campus and account', () async {
    final pins = SectionPins(StudentStore('account.goa.'), 'pins');
    await pins.toggle('CS F111', 'L1');
    final again = SectionPins(pins.store, 'pins');
    await again.ready;
    expect(again.has('CS F111', 'L1'), isTrue);
    final other = SectionPins(StudentStore('account.pilani.'), 'pins');
    await other.ready;
    expect(other.value, isEmpty);
    await again.toggle('CS F111', 'L1');
    expect(again.value, isEmpty);
  });

  test(
    'course history survives unrelated palette actions and deduplicates',
    () async {
      addTearDown(CommandPaletteActions.resetForTest);
      for (final code in ['A', 'B', 'A']) {
        await CommandPaletteActions.openedCourse(code);
      }
      for (var i = 0; i < 7; i++) {
        CommandPaletteActions.recordUsage(
          CommandPaletteEntry(
            label: 'item $i',
            icon: Icons.add,
            category: CommandCategory.action,
            onSelect: () {},
          ),
        );
      }
      await Future<void>.delayed(Duration.zero);
      CommandPaletteActions.resetForTest();
      await CommandPaletteActions.restoreRecents();
      expect(CommandPaletteActions.recentCourses, [
        'course/A/overview',
        'course/B/overview',
      ]);
      expect(CommandPaletteActions.recentIds, hasLength(5));
    },
  );

  testWidgets('clearing the filters keeps the search, and Undo brings them back', (
    tester,
  ) async {
    VoidCallback? undo;
    final old = ToastService.presenter;
    addTearDown(() => ToastService.presenter = old);
    ToastService.presenter =
        ({required message, required type, actionLabel, onAction, onNever}) =>
            undo = onAction;
    String query = 'thermo';
    final before = CourseFilters(closedHours: {(DayOfWeek.F, 3)}, units: {4});
    var filters = before;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => SearchFilterWidget(
              initialQuery: query,
              filters: filters,
              onSearchChanged: (q, f) => update(() => (query, filters) = (q, f)),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(query, 'thermo');
    expect(filters.count, 0);
    undo!();
    await tester.pump();
    expect(query, 'thermo');
    expect(filters, same(before));
    // One at a time too.
    await tester.tap(find.byTooltip('Remove 4 units'));
    await tester.pump();
    expect(filters.units, isEmpty);
    expect(filters.closedHours, before.closedHours);
  });

  testWidgets('swap emphasis survives rebuilds then expires', (t) async {
    Widget build(String id) {
      final slot = TimetableSlot(
        courseCode: 'A',
        courseTitle: 'A',
        sectionId: id,
        day: DayOfWeek.M,
        hours: [3],
        room: '',
        instructor: '',
      );
      return MaterialApp(
        home: SwapHighlight(
          slots: [slot],
          child: Builder(
            builder: (context) {
              final block = CourseBlock(
                day: DayOfWeek.M,
                startHour: 3,
                endHour: 3,
                slot: slot,
              );
              return Text(
                SwapHighlight.tagOf(context, block) ?? 'still',
              );
            },
          ),
        ),
      );
    }

    await t.pumpWidget(build('L1'));
    expect(find.text('still'), findsOneWidget);
    await t.pumpWidget(build('L2'));
    await t.pumpWidget(build('L2'));
    expect(find.text('Moved'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(find.text('still'), findsOneWidget);
  });
}
