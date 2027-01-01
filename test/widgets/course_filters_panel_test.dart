import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/course_filters.dart';
import 'package:timetable_maker/widgets/course_filters_panel.dart';
import 'package:timetable_maker/widgets/week_hours_picker.dart';

import '../helpers/preview_harness.dart';

void main() {
  setUpAll(loadPreviewFont);

  late CourseFilters filters;
  Future<void> show(
    WidgetTester tester, {
    bool touch = false,
    bool hasBranch = true,
    VoidCallback? onAddBranch,
    Brightness brightness = Brightness.dark,
    Size size = const Size(760, 1560),
    double text = 1,
  }) async {
    filters = const CourseFilters();
    usePreviewSurface(tester, size);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(RepaintBoundary(child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark
          ? ThemeService().getDarkThemeData(AppTheme.tabulr)
          : ThemeService().getLightThemeData(AppTheme.tabulr),
      home: Scaffold(body: StatefulBuilder(
        builder: (context, update) => CourseFiltersPanel(
          filters: filters,
          onChanged: (next) => update(() => filters = next),
          count: 12,
          onDone: () {},
          amounts: const [1, 2, 3, 4, 5],
          amountLabel: 'Units',
          hasBranch: hasBranch,
          onAddBranch: onAddBranch,
          touch: touch,
          busy: {
            for (final d in [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F]) (d, 3): Colors.purple.shade200,
            (DayOfWeek.T, 7): Colors.lightBlue.shade200,
            (DayOfWeek.T, 8): Colors.lightBlue.shade200,
          },
        ),
      )),
    )));
    await tester.pumpAndSettle();
  }

  Offset cell(WidgetTester tester, String label) => tester.getCenter(find.bySemanticsLabel(label));

  testWidgets('a mouse held down turns off a block of hours', (tester) async {
    await show(tester);
    final mouse = await tester.startGesture(cell(tester, 'Monday 9 AM'), kind: PointerDeviceKind.mouse);
    await mouse.moveTo(cell(tester, 'Wednesday 10 AM'));
    await tester.pump();
    expect(filters.closedHours, isEmpty, reason: 'nothing is searched again until it is let go');
    await mouse.up();
    await tester.pumpAndSettle();
    expect(filters.closedHours, {
      for (final d in [DayOfWeek.M, DayOfWeek.T, DayOfWeek.W]) ...{(d, 2), (d, 3)},
    });
    // And on again, from one that is off.
    await tester.tapAt(cell(tester, 'Tuesday 9 AM'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(filters.closedHours, hasLength(5));
  });

  testWidgets('a finger taps one hour, drags the page, and can take a whole line', (tester) async {
    await show(tester, touch: true, size: const Size(780, 1200));
    await tester.tapAt(cell(tester, 'Friday 9 AM'));
    await tester.pumpAndSettle();
    expect(filters.closedHours, {(DayOfWeek.F, 2)});

    final before = tester.getTopLeft(find.byType(WeekHoursPicker)).dy;
    await tester.dragFrom(cell(tester, 'Monday 12 PM'), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(WeekHoursPicker)).dy, lessThan(before));
    expect(filters.closedHours, hasLength(1));

    await tester.ensureVisible(find.text('Sat'));
    await tester.tap(find.text('Sat'));
    await tester.pumpAndSettle();
    expect(filters.closedHours, hasLength(13));
    await tester.tap(find.text('8 AM'));
    await tester.pumpAndSettle();
    // Some of that hour were off, so all of it is on.
    expect(filters.closedHours.any((s) => s.$2 == 1), isFalse);
  });

  testWidgets('shortcuts turn off hours, and one half of the day replaces the other', (tester) async {
    await show(tester);
    Future<void> tap(String what) async {
      await tester.ensureVisible(find.text(what));
      await tester.tap(find.text(what));
      await tester.pumpAndSettle();
    }

    await tap('No 8 AM');
    expect(CourseFiltersPanel.describe(filters.closedHours), 'No 8 AM');
    await tap('Mornings only');
    expect(filters.closedHours, contains((DayOfWeek.M, 9)));
    await tap('Afternoons only');
    expect(filters.closedHours, isNot(contains((DayOfWeek.M, 9))));
    expect(filters.closedHours, contains((DayOfWeek.M, 3)));
    await tap('Turn all on');
    expect(filters.closedHours, isEmpty);
  });

  testWidgets('elective types wait for a branch, and say where to add it', (tester) async {
    var asked = 0;
    await show(tester, hasBranch: false, onAddBranch: () => asked++);
    final chip = find.ancestor(of: find.textContaining('HUEL'), matching: find.byType(FilterChip));
    expect(tester.widget<FilterChip>(chip).onSelected, isNull);
    await tester.ensureVisible(find.text('Add it in Profile'));
    await tester.tap(find.text('Add it in Profile'));
    expect(asked, 1);
  });

  for (final (name, touch, size, text, light) in [
    ('desktop_dark', false, const Size(740, 1560), 1.0, false),
    ('phone_light', true, const Size(780, 1500), 1.0, true),
    ('small', true, const Size(640, 1136), 1.4, false),
  ]) {
    testWidgets('looks right: $name', (tester) async {
      await show(tester, touch: touch, size: size, text: text, hasBranch: !light, onAddBranch: () {},
          brightness: light ? Brightness.light : Brightness.dark);
      await tester.ensureVisible(find.text('No 8 AM'));
      await tester.tap(find.text('No 8 AM'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 900));
      await tester.pumpAndSettle();
      await capturePreview(tester, 'filters_$name');
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -900));
      await tester.pumpAndSettle();
      await capturePreview(tester, 'filters_end_$name');
      expect(tester.takeException(), isNull);
    });
  }
}
