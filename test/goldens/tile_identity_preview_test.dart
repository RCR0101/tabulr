import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/timetable_constraints.dart';
import 'package:timetable_maker/models/timetable_display.dart';
import 'package:timetable_maker/services/core/timetable_ranker.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/common/tabulr_mark.dart';
import 'package:timetable_maker/widgets/generated_timetable_card.dart';
import 'package:timetable_maker/widgets/timetable/course_palette.dart';
import 'package:timetable_maker/widgets/timetable/timetable_grid.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

/// The tile look together, on several themes: the mark, an option's week, and
/// a class being dragged onto another section.
void main() {
  setUpAll(loadPreviewFont);

  const m = DayOfWeek.M, t = DayOfWeek.T, w = DayOfWeek.W;
  const th = DayOfWeek.Th, f = DayOfWeek.F;
  final picks = [
    ('CS F211', 'L1', [m, w, f], [2]),
    ('MATH F211', 'L1', [m, w], [3]),
    ('EEE F111', 'L2', [t, th], [2]),
    ('HSS F222', 'L1', [t, th], [5]),
    ('CS F211', 'P1', [t], [7, 8]),
    ('PHY F110', 'P3', [th], [7, 8]),
  ];
  final option = GeneratedTimetable(
    id: '4-day week, light days',
    sections: [
      for (final (code, id, days, hours) in picks)
        ConstraintSelectedSection(
          courseCode: code,
          sectionId: id,
          section: makeSection(sectionId: id, days: days, hours: hours),
        ),
    ],
    pros: const ['Friday ends at 10 AM'],
    cons: const [],
    hoursPerDay: {for (final d in DayOfWeek.values) d: 1},
    totalCredits: 18,
  );
  final maths = Course(
    courseCode: 'MATH F211',
    courseTitle: 'Mathematics III',
    lectureCredits: 3,
    practicalCredits: 0,
    totalCredits: 3,
    sections: [
      makeSection(sectionId: 'L1', days: [m, w], hours: [3]),
      makeSection(sectionId: 'L2', days: [t, th], hours: [4]),
      makeSection(sectionId: 'L3', days: [m, w], hours: [2]),
    ],
  );
  final slots = [
    for (final (code, id, days, hours) in picks)
      for (final day in days)
        TimetableSlot(
          day: day,
          hours: hours,
          courseCode: code,
          courseTitle: code,
          sectionId: id,
          instructor: 'APURBA DAS',
          room: 'F102',
        ),
  ];

  for (final (name, theme, brightness) in [
    ('github_light', AppTheme.githubDark, Brightness.light),
    ('dracula_dark', AppTheme.draculaDark, Brightness.dark),
    ('gruvbox_light', AppTheme.gruvboxDark, Brightness.light),
    ('amoled_dark', AppTheme.amoledDark, Brightness.dark),
  ]) {
    testWidgets('renders $name', (tester) async {
      usePreviewSurface(tester, const Size(1500, 2100));
      await tester.pumpWidget(
        RepaintBoundary(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: brightness == Brightness.light
                ? ThemeService().getLightThemeData(theme)
                : ThemeService().getDarkThemeData(theme),
            home: Scaffold(
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Row(
                      spacing: 40,
                      children: [
                        TabulrWordmark(height: 44),
                        TileLoader(),
                        ClashMark(size: 40),
                      ],
                    ),
                  ),
                  GeneratedTimetableCard(
                    ranked: RankedTimetable(
                      timetable: option,
                      tier: 1,
                      closeness: 0.9,
                      axisSatisfaction: const {},
                      weakAxes: const [],
                    ),
                    onSelect: () {},
                  ),
                  Expanded(
                    child: Builder(
                      builder:
                          (context) => TimetableGrid(
                            slots: slots,
                            layout: TimetableLayout.vertical,
                            size: TimetableSize.fit,
                            palette: CoursePalette.forCourses(
                              context,
                              slots.map((s) => s.courseCode),
                            ),
                            alternatives: [maths],
                            onSectionSwap: (_, _, _) {},
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final hand = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('block-MATH F211-L1-3')).first),
        kind: PointerDeviceKind.mouse,
      );
      await hand.moveBy(const Offset(20, 0));
      await tester.pump(const Duration(milliseconds: 400));
      await hand.moveBy(const Offset(90, 50));
      await tester.pump(const Duration(milliseconds: 500));
      await capturePreview(tester, 'tile_identity_$name');
      expect(tester.takeException(), isNull);
      await hand.up();
      await tester.pumpWidget(const SizedBox());
    });
  }
}
