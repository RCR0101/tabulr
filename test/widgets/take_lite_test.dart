import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/services/data/campus_service.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/week_options.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/demo_data.dart';
import 'package:timetable_maker/widgets/command_palette.dart';
import 'package:timetable_maker/widgets/take_lite.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

void main() {
  setUpAll(loadPreviewFont);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CoursesMasterService().seedForTest([]);
  });
  tearDown(() {
    CommandPaletteActions.resetForTest();
    CoursesMasterService().resetForTest();
  });

  test(
    'the longest continuous free block includes late classes and respects day boundaries',
    () {
      final week = WeekShape.of([
        makeSection(days: DayOfWeek.values, hours: [1, 2, 3, 4, 5, 6, 12]),
        makeSection(
          days: DayOfWeek.values.where((d) => d != DayOfWeek.Th).toList(),
          hours: [9],
        ),
      ]);
      expect(TakeLite.longestBreak(week, 12), (
        day: DayOfWeek.Th,
        start: 7,
        length: 5,
      ));
      expect(TakeLite.longestBreak(WeekShape.of([]), 10), (
        day: DayOfWeek.F,
        start: 1,
        length: 10,
      ));
    },
  );

  test('Saturday never wins a break even if every weekday is full', () {
    final weekdays = DayOfWeek.values.where((day) => day != DayOfWeek.S).toList();
    final week = WeekShape.of([makeSection(days: weekdays, hours: [1, 2, 3])]);
    expect(TakeLite.longestBreak(week, 4), (day: DayOfWeek.F, start: 4, length: 1));
    expect(TakeLite.longestBreak(week, 3), isNull);
  });

  Future<void> show(
    WidgetTester t,
    Timetable? plan, {
    bool dark = false,
    bool reduced = false,
    double scale = 1,
  }) async {
    await t.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('scene'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          builder:
              (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  disableAnimations: reduced,
                  textScaler: TextScaler.linear(scale),
                ),
                child: child!,
              ),
          theme:
              dark
                  ? ThemeService().getDarkThemeData(AppTheme.tabulr)
                  : ThemeService().getLightThemeData(AppTheme.tabulr),
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () => TakeLite.show(context, plan),
                      child: const Text('Open'),
                    ),
                  ),
                ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Advanced Doing Nothing'), findsOneWidget);
  }

  testWidgets(
    'exact palette phrase opens a reversible preview and never edits or enters recents',
    (t) async {
      final plan = DemoData.timetable;
      final before = jsonEncode(plan.toJson());
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: TextButton(
                    onPressed:
                        () => CommandPalette.show(
                          context,
                          currentScreen: null,
                          activePlan: plan,
                          onNavigate: (_) => fail('unexpected navigation'),
                        ),
                    child: const Text('Open palette'),
                  ),
                ),
          ),
        ),
      );
      await t.tap(find.text('Open palette'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'take lit');
      await t.pumpAndSettle();
      expect(find.text('Take lite'), findsNothing);
      await t.enterText(find.byType(TextField), '  Take   LITE  ');
      await t.pumpAndSettle();
      expect(find.text('Take lite'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(find.text('LITE F000'), findsOneWidget);
      expect(find.text(plan.name), findsOneWidget);
      expect(CommandPaletteActions.recentIds, isEmpty);
      await t.tap(find.byTooltip('Replay animation'));
      await t.pump(const Duration(milliseconds: 800));
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(TakeLite), findsNothing);
      expect(find.text('Open palette'), findsOneWidget);
      expect(jsonEncode(plan.toJson()), before);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('a saved timetable stays on this campus', (t) async {
    final plan = makeTimetable(name: 'My plan');
    expect(
      TakeLite.savedWeek([makeTimetable(campus: Campus.goa), plan]),
      same(plan),
    );
    expect(TakeLite.savedWeek([makeTimetable(campus: Campus.goa)]), isNull);
  });

  for (final (name, plan, message) in [
    (
      'early',
      makeTimetable(
        courses: [
          makeCourse(
            sections: [makeSection(days: DayOfWeek.values.take(5).toList())],
          ),
        ],
      ),
      'generator thinks',
    ),
    (
      'friday',
      makeTimetable(
        courses: [
          makeCourse(
            sections: [
              makeSection(days: [DayOfWeek.M]),
            ],
          ),
        ],
      ),
      'already mastered',
    ),
    (
      'unknown',
      makeTimetable(
        courses: [
          makeCourse(sections: [makeSection(days: [])]),
        ],
      ),
      'times are missing',
    ),
    (
      'full',
      makeTimetable(
        courses: [
          makeCourse(
            sections: [
              makeSection(
                days: DayOfWeek.values,
                hours: List.generate(10, (i) => i + 1),
              ),
            ],
          ),
        ],
      ),
      'postponed',
    ),
    ('guest', null, 'empty week'),
  ]) {
    testWidgets('320px, large text and reduced motion, $name', (t) async {
      usePreviewSurface(t, const Size(640, 1160));
      await show(t, plan, reduced: true, scale: 1.6);
      expect(find.textContaining(message), findsOneWidget);
      expect(find.byTooltip('Replay animation'), findsNothing);
      await t.ensureVisible(find.text('Bunk this class'));
      await t.pumpAndSettle();
      await t.tap(find.text('Bunk this class'));
      await t.pumpAndSettle();
      expect(find.byType(TakeLite), findsNothing);
    });
  }

  for (final (campus, landmark, heading) in [
    (Campus.pilani, 'Pilani clock tower', 'PILANI   /   CLOCK TOWER'),
    (Campus.goa, 'Goa B-Dome', 'GOA   /   B-DOME LAWNS'),
    (Campus.hyderabad, 'Hyderabad rock garden', 'HYDERABAD   /   ROCK GARDEN'),
  ]) {
    for (final still in [false, true]) {
      testWidgets('$landmark minute, replay and return, reduced motion $still', (t) async {
        usePreviewSurface(t, still ? const Size(640, 1160) : const Size(2200, 1520));
        await CampusService.setCampus(campus);
        addTearDown(() => CampusService.setCampus(Campus.hyderabad));
        final plan = DemoData.timetable;
        final before = jsonEncode(plan.toJson());
        await show(t, plan, reduced: still, scale: still ? 1.6 : 1);
        final pair = find.bySemanticsLabel(RegExp(
          '${RegExp.escape(landmark)} at dusk.*olive green dress.*rests her head on his shoulder'
          '.*butterfly clip.*long hair.*book.*phone',
        ));
        expect(pair, findsOneWidget);
        final clock = find.byTooltip('Start a study break at the $landmark');
        await t.ensureVisible(clock);
        await t.pumpAndSettle();
        await t.tap(clock);
        await t.pump();
        await t.pump(const Duration(seconds: 33));
        expect(find.text(heading), findsOneWidget);
        expect(find.text('0:27'), findsOneWidget);
        expect(pair, findsOneWidget);
        if (!still) {
          expect(t.getBottomLeft(find.text('Breathe in')).dy, lessThan(760 * .27));
          expect(t.getBottomLeft(find.text('Back to class')).dy, lessThan(72));
          await capturePreview(t, '${campus.name}_minute', verify: true, boundaryFinder: find.byKey(const ValueKey('scene')));
        }
        await t.pump(const Duration(seconds: 27));
        await t.pumpAndSettle();
        expect(find.text('Distinction in Doing Nothing'), findsOneWidget);
        await t.ensureVisible(find.text('Another minute'));
        await t.tap(find.text('Another minute'));
        await t.pump();
        expect(find.text('1:00'), findsOneWidget);
        await t.ensureVisible(find.text('Back to class'));
        await t.tap(find.text('Back to class'));
        await t.pumpAndSettle();
        expect(find.text('Advanced Doing Nothing'), findsOneWidget);
        expect(jsonEncode(plan.toJson()), before);
      });
    }
  }

  for (final campus in Campus.values) {
    testWidgets('minute moves towards ${campus.name} and Bunk fades back', (t) async {
      usePreviewSurface(t, const Size(780, 1688));
      await CampusService.setCampus(campus);
      addTearDown(() => CampusService.setCampus(Campus.hyderabad));
      await show(t, DemoData.timetable, dark: true);
      final minute = find.textContaining('A minute ');
      final bunk = find.text('Bunk this class');
      expect(t.getTopLeft(minute).dy - t.getBottomLeft(bunk).dy, greaterThan(20));
      await t.tap(minute);
      await t.pump();
      await t.pump(const Duration(milliseconds: 750));
      final half = t.getCenter(find.text('Breathe in')).dy;
      await t.pump(const Duration(milliseconds: 800));
      expect(t.getCenter(find.text('Breathe in')).dy, lessThan(half));
      expect(t.getBottomLeft(find.text('Breathe in')).dy, lessThan(844 * .36));
      expect(t.getBottomLeft(find.text('Back to class')).dy, lessThan(72));
      await capturePreview(t, '${campus.name}_minute_phone', verify: true, boundaryFinder: find.byKey(const ValueKey('scene')));
      await t.tap(find.text('Back to class'));
      await t.pumpAndSettle();
      await t.tap(bunk);
      await t.pump();
      await t.pump(const Duration(milliseconds: 380));
      expect(find.byType(TakeLite), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      await t.pumpAndSettle();
      expect(find.byType(TakeLite), findsNothing);
    });
  }

  testWidgets('cinema fades only the dial and shows completion on time', (t) async {
    usePreviewSurface(t, const Size(780, 1688));
    await show(t, DemoData.timetable);
    await t.tap(find.textContaining('A minute '));
    await t.pump();
    await t.pump(const Duration(seconds: 3));
    final toggle = find.byKey(const ValueKey('cinema-toggle'));
    for (final hidden in [true, false, true]) {
      await t.tap(toggle);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      final fade = find.ancestor(of: find.textContaining('0:5'), matching: find.byType(AnimatedOpacity));
      expect(t.widget<AnimatedOpacity>(fade.first).opacity, hidden ? 0 : 1);
      expect(find.text('Back to class'), findsOneWidget);
    }
    await t.pump(const Duration(seconds: 56));
    await t.pump(const Duration(milliseconds: 500));
    expect(toggle, findsNothing);
    expect(find.text('Another minute'), findsOneWidget);
    await t.tap(find.byTooltip('Close'));
    await t.pumpAndSettle();
  });

  testWidgets('minute reframes on rotation without restarting the clock', (t) async {
    usePreviewSurface(t, const Size(780, 1688));
    await show(t, DemoData.timetable);
    await t.tap(find.textContaining('A minute '));
    await t.pump();
    await t.pump(const Duration(seconds: 12));
    expect(find.text('0:48'), findsOneWidget);
    t.view.physicalSize = const Size(1688, 780);
    await t.pump();
    expect(find.text('0:48'), findsOneWidget);
    expect(t.getBottomLeft(find.text('Breathe in')).dy, lessThan(390 * .45));
    expect(t.getBottomLeft(find.text('Back to class')).dy, lessThan(72));
    await t.tap(find.text('Back to class'));
    await t.pumpAndSettle();
    expect(find.text('Advanced Doing Nothing'), findsOneWidget);
    await t.tap(find.byTooltip('Close'));
    await t.pumpAndSettle();
  });

  for (final dark in [true, false]) {
    testWidgets(
      'preview, replay and dismiss the week in ${dark ? "dark" : "light"} mode',
      (t) async {
        usePreviewSurface(
          t,
          dark ? const Size(780, 1688) : const Size(2240, 1490),
        );
        final semantics = t.ensureSemantics();
        try {
          await show(t, DemoData.timetable, dark: dark);
          await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(t, meetsGuideline(androidTapTargetGuideline));
          await expectLater(t, meetsGuideline(textContrastGuideline));
        } finally {
          semantics.dispose();
        }
        await capturePreview(
          t,
          dark ? 'take_lite_dark' : 'take_lite_light',
          boundaryFinder: find.byKey(const ValueKey('scene')),
        );
        await t.tap(find.byTooltip('Replay animation'));
        await t.pump();
        expect(find.byTooltip('Skip animation'), findsOneWidget);
        await t.tap(find.byTooltip('Skip animation'));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Replay animation'));
        await t.pump();
        for (var i = 0; i < 126; i++) {
          await t.pump(const Duration(milliseconds: 50));
          expect(t.takeException(), isNull);
        }
        await t.tap(find.text('Bunk this class'));
        await t.pumpAndSettle();
        expect(find.byType(TakeLite), findsNothing);
      },
    );
  }
}
