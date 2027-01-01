import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/week_options.dart';
import 'package:timetable_maker/widgets/timetable_stats_panel.dart';
import 'package:timetable_maker/widgets/week_strips.dart';

import '../helpers/test_data.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> improve(WidgetTester tester) async {
    final button = find.widgetWithText(ExpansionTile, 'Find a better week');
    if (button.evaluate().isEmpty || find.byType(FilterChip).evaluate().isNotEmpty) return;
    await tester.ensureVisible(button);
    await tester.tap(find.text('Find a better week'));
    await tester.pumpAndSettle();
  }

  Future<void> unfold(WidgetTester tester) async {
    await improve(tester);
    await tester.ensureVisible(find.textContaining('CS F211 lecture  ·'));
    await tester.tap(find.textContaining('CS F211 lecture  ·'));
    await tester.pumpAndSettle();
  }

  void surface(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> pump(
    WidgetTester tester,
    Timetable timetable, {
    bool canSwitch = true,
  }) async {
    surface(tester, const Size(410, 1400));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TimetableStatsPanel(
              timetable: timetable,
              canSwitch: canSwitch,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await improve(tester);
  }

  Course early({double lecture = 3, double practical = 1}) => makeCourse(
    courseCode: 'CS F211',
    lectureCredits: lecture,
    practicalCredits: practical,
    sections: [
      makeSection(sectionId: 'L1', days: [DayOfWeek.W], hours: [1]),
      makeSection(sectionId: 'L2', days: [DayOfWeek.W], hours: [3]),
    ],
  );

  testWidgets('the load is shown against its limit, and over it in words', (
    tester,
  ) async {
    await pump(tester, makeTimetable(courses: [early()]));
    expect(find.textContaining('4 of 25 units'), findsOneWidget);
    expect(find.textContaining('over the limit'), findsNothing);

    await pump(
      tester,
      makeTimetable(courses: [early(lecture: 24, practical: 3)]),
    );
    expect(
      find.textContaining('27 of 25 units, over the limit'),
      findsOneWidget,
    );
  });

  testWidgets('a past semester gets no options', (tester) async {
    await pump(tester, makeTimetable(courses: [early()]), canSwitch: false);
    expect(find.text('Find a better week'), findsNothing);
    expect(find.text('Exams'), findsOneWidget);
  });

  testWidgets('says so when nothing better exists', (tester) async {
    await pump(
      tester,
      makeTimetable(
        courses: [
          makeCourse(sections: [makeSection(hours: [3])]),
        ],
      ),
    );
    expect(find.textContaining('None of your classes has'), findsOneWidget);
  });

  testWidgets('exam times follow the campus and count the free days', (
    tester,
  ) async {
    Course exam(String code, int day) => makeCourse(
      courseCode: code,
      sections: [makeSection(hours: [3])],
      midSemExam: makeExam(
        date: DateTime(2026, 3, day),
        timeSlot: TimeSlot.MS1,
      ),
    );
    await pump(
      tester,
      makeTimetable(
        courses: [exam('CS F211', 10), exam('MATH F211', 11), exam('EEE F111', 14)],
      ),
    );
    await tester.tap(find.text('Exams'));
    await tester.pumpAndSettle();
    expect(find.text('Next day'), findsOneWidget);
    expect(find.text('2 days free'), findsOneWidget);
    expect(find.text('2 exams over 2 days, from 10 Mar'), findsOneWidget);
  });

  testWidgets('nothing overflows on a small phone with large text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    surface(tester, const Size(340, 700));
    final course = early();
    final tt = makeTimetable(
      courses: [
        makeCourse(
          courseCode: course.courseCode,
          sections: course.sections,
          midSemExam: makeExam(
            date: DateTime(2026, 3, 10),
            timeSlot: TimeSlot.MS1,
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimetableStatsPanel(timetable: tt, onSwitch: (_, __) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await unfold(tester);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Exams'));
    await tester.tap(find.text('Exams'));
    await tester.pumpAndSettle();
    expect(find.text('Midsems'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rows of choices do not touch with a mouse', (tester) async {
    await pump(tester, makeTimetable(courses: [early()]));
    final chips = tester.widgetList(find.byType(FilterChip)).length;
    final rects = [
      for (var i = 0; i < chips; i++)
        tester.getRect(find.byType(FilterChip).at(i)),
    ];
    final rows = {for (final r in rects) r.top}.toList()..sort();
    expect(rows.length, greaterThan(1));
    for (final row in rows.skip(1)) {
      final above = rects.where((r) => r.top < row).map((r) => r.bottom);
      expect(row - above.reduce((a, b) => a > b ? a : b), 8);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('from a card, the way to the timetable sits under the week', (
    tester,
  ) async {
    surface(tester, const Size(1000, 800));
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TimetableStatsPanel(
            timetable: makeTimetable(courses: [early()]),
            onOpen: () => opened++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.text('Open timetable to make changes');
    expect(
      tester.getTopLeft(button).dx,
      lessThan(tester.getTopLeft(find.text('Pick what matters to you')).dx),
    );
    await tester.tap(button);
    expect(opened, 1);
  });

  testWidgets('a mouse previews by pointing, and the row is not a button', (
    tester,
  ) async {
    await pump(tester, makeTimetable(courses: [early()]));
    await unfold(tester);
    final row = tester.getCenter(find.text('L1 to L2'));
    WeekStrips strips() => tester.widget(find.byType(WeekStrips));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(row);
    await tester.pumpAndSettle();
    expect(strips().to?.sectionId, 'L2');
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.basic,
    );

    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(strips().to, isNull);
  });

  testWidgets('picking what matters ranks, says why, and is remembered', (
    tester,
  ) async {
    await pump(tester, makeTimetable(courses: [early()]));
    bool picked(String label) =>
        tester
            .widget<FilterChip>(find.widgetWithText(FilterChip, label))
            .selected;

    // Nothing is assumed about what they want.
    expect(find.textContaining('Matches:'), findsNothing);
    expect(WeekWish.values.any((w) => picked(w.label)), isFalse);

    await tester.tap(find.text('Start later'));
    await tester.pumpAndSettle();
    expect(find.text('Matches: Start later'), findsOneWidget);

    await tester.tap(find.text('Finish earlier'));
    await tester.pumpAndSettle();
    expect(find.text('Matches: Start later'), findsOneWidget);
    await tester.tap(find.text('Start later'));
    await tester.pumpAndSettle();
    expect(
      find.text('No other section that fits would give you that.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Fewer gaps'));
    await tester.tap(find.text('More breaks'));
    await tester.pumpAndSettle();
    expect(picked('Fewer gaps'), isFalse);
    expect(picked('More breaks'), isTrue);

    await tester.pumpWidget(const SizedBox());
    await pump(tester, makeTimetable(courses: [early()]));
    expect(picked('More breaks'), isTrue);
    expect(picked('Finish earlier'), isTrue);
  });

  for (final (name, size) in [
    ('phone', const Size(390, 1500)),
    ('desktop', const Size(1400, 1000)),
  ]) {
    testWidgets('preview, switch and undo on a $name', (tester) async {
      surface(tester, size);
      final tt = makeTimetable(courses: [early()]);
      final before = [...tt.selectedSections];
      final revision = ValueNotifier(0);
      addTearDown(revision.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder:
                  (context) => TextButton(
                    onPressed:
                        () => showTimetableStats(
                          context,
                          timetable: () => tt,
                          revision: revision,
                          onSwitch: (code, id) {
                            tt.selectedSections[0] = SelectedSection(
                              courseCode: code,
                              sectionId: id,
                              section: tt.availableCourses.single.sections.last,
                            );
                            revision.value++;
                          },
                          onUndo: () {
                            tt.selectedSections
                              ..clear()
                              ..addAll(before);
                            revision.value++;
                          },
                        ),
                    child: const Text('open'),
                  ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // Phones repeat the week inside the tapped option.
      WeekStrips strips() => tester.widget(find.byType(WeekStrips).first);
      expect(find.text('Switch'), findsNothing);
      await unfold(tester);
      expect(find.text('L1 to L2'), findsOneWidget);
      expect(
        find.textContaining('10 AM to 11 AM (was 8 AM to 9 AM)'),
        findsOneWidget,
      );
      expect(find.textContaining('8 AM start on 1 day'), findsOneWidget);

      await tester.tap(find.text('L1 to L2'));
      await tester.pumpAndSettle();
      expect(strips().to?.sectionId, 'L2');
      expect(
        find.byType(WeekStrips),
        findsNWidgets(name == 'phone' ? 2 : 1),
      );
      expect(tt.selectedSections.single.sectionId, 'L1');

      await tester.tap(find.text('Switch'));
      await tester.pumpAndSettle();
      expect(tt.selectedSections.single.sectionId, 'L2');
      expect(find.text('CS F211 is now in L2'), findsOneWidget);
      expect(strips().to, isNull);
      expect(find.text('L2 to L1'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(tt.selectedSections.single.sectionId, 'L1');
      expect(find.text('L1 to L2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
