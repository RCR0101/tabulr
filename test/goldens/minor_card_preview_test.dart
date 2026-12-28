import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/minor_programme.dart';
import 'package:timetable_maker/models/minor_progress.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/area_accent.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/minor_card.dart';

import '../helpers/preview_harness.dart';
import '../models/academic_record_test.dart' show recordOf;

MinorCourse _c(String code, String title, {List<String> or = const []}) =>
    MinorCourse(code: code, title: title, units: 3, alternatives: or);

final _minor = MinorProgramme(
  id: 'ds',
  name: 'Data Science',
  description: 'Statistics, machine learning and the systems behind them.',
  minCourses: 5,
  minUnits: 15,
  groups: [
    MinorCourseGroup(
      name: 'Core courses',
      required: 3,
      courses: [
        _c('CS F320', 'Foundations of Data Science'),
        _c('MATH F432', 'Applied Statistical Methods', or: ['ECON F342']),
        _c('BITS F464', 'Machine Learning'),
      ],
    ),
    MinorCourseGroup(
      name: 'Electives',
      courses: [
        _c('CS F415', 'Data Mining'),
        _c('CS F425', 'Deep Learning'),
        _c('BITS F453', 'Computational Learning Theory'),
      ],
    ),
  ],
);

void main() {
  setUpAll(loadPreviewFont);

  final record = recordOf({
    'CS F320': (grade: 'A', credits: 3),
    'ECON F342': (grade: 'B', credits: 3),
    'CS F415': (grade: 'B-', credits: 3),
    'CS F425': (grade: 'E', credits: 3),
  });

  test('the tiles are the core courses, then the free choices', () {
    expect(minorSlots(_minor, MinorProgress.none), [
      (need: 3, done: 0),
      (need: 2, done: 0),
    ]);
    expect(minorSlots(_minor, MinorProgress.of(_minor, record)), [
      (need: 3, done: 2),
      (need: 2, done: 1),
    ]);
  });

  testWidgets('two core courses and four electives show 5 of 6 done', (
    tester,
  ) async {
    final minor = MinorProgramme(
      id: 'six',
      name: 'Six-course minor',
      minCourses: 6,
      groups: [
        _minor.groups.first,
        MinorCourseGroup(
          name: 'Electives',
          courses: [..._minor.groups.last.courses, _c('CS F429', 'Elective')],
        ),
      ],
    );
    final grades = recordOf({
      for (final course in minor.groups.expand((g) => g.courses))
        if (course.code != 'BITS F464') course.code: (grade: 'A', credits: 3),
    });
    final progress = MinorProgress.of(minor, grades);
    expect(minorSlots(minor, progress), [(need: 3, done: 2), (need: 3, done: 3)]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MinorCard(
              minor: minor,
              progress: progress,
              record: grades,
              open: true,
              onToggle: () {},
              onOpenCourse: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('5 of 6 done', findRichText: true), findsOneWidget);
    expect(find.text('Core courses · 1 more needed'), findsOneWidget);
    expect(find.text('Choose 3 of 4  ·  done'), findsOneWidget);
  });

  for (final (name, theme, width) in [
    ('phone_light', ThemeService().getLightThemeData(AppTheme.githubDark), 390.0),
    ('phone_dark', ThemeService().getDarkThemeData(AppTheme.draculaDark), 390.0),
    ('desktop_light', ThemeService().getLightThemeData(AppTheme.gruvboxDark), 860.0),
    ('small_phone', ThemeService().getLightThemeData(AppTheme.githubDark), 320.0),
  ]) {
    testWidgets('minor cards $name', (tester) async {
      usePreviewSurface(tester, Size(width * 2, 2400));
      await tester.pumpWidget(
        RepaintBoundary(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme,
            home: AreaAccent(
              workspace: AppWorkspace.degree,
              child: Scaffold(
                body: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final (r, open) in [
                      (record, true),
                      (AcademicRecord.empty, false),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: MinorCard(
                          minor: _minor,
                          progress: MinorProgress.of(_minor, r),
                          record: r,
                          open: open,
                          onToggle: () {},
                          onOpenCourse: (_) {},
                          addAction: (c) => c.code == 'BITS F464' ? () {} : null,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Done, B  ·  3 units'), findsOneWidget);
      expect(find.text('Pick a section'), findsOneWidget);
      expect(find.text('Choose 2 of 3  ·  1 done'), findsOneWidget);
      await capturePreview(tester, 'minor_card_$name');
    });
  }
}
