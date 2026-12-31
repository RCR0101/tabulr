import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/minor_programme.dart';
import 'package:timetable_maker/models/minor_progress.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/area_accent.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/minor_details.dart';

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

  test('a row names what is left', () {
    final p = MinorProgress.of(_minor, record);
    expect(p.coursesLeft, 2);
    expect(minorLeft(_minor, p), 'Machine Learning, 1 of your choice');
    expect(minorShape(_minor), '3 core, 2 of your choice');
  });

  for (final (name, theme, width) in [
    ('phone_light', ThemeService().getLightThemeData(AppTheme.githubDark), 390.0),
    ('phone_dark', ThemeService().getDarkThemeData(AppTheme.draculaDark), 390.0),
    ('panel_light', ThemeService().getLightThemeData(AppTheme.gruvboxDark), 520.0),
    ('small_phone', ThemeService().getLightThemeData(AppTheme.githubDark), 320.0),
  ]) {
    testWidgets('a minor in full, $name', (tester) async {
      usePreviewSurface(tester, Size(width * 2, 2600));
      final opened = <String>[];
      var added = 0;
      await tester.pumpWidget(
        RepaintBoundary(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme,
            home: AreaAccent(
              workspace: AppWorkspace.degree,
              child: Scaffold(
                body: MinorDetails(
                  minor: _minor,
                  progress: MinorProgress.of(_minor, record, degreeCodes: const {'CSF320'}),
                  record: record,
                  degreeCodes: const {'CSF320'},
                  running: const {'BITSF453'},
                  onOpenCourse: opened.add,
                  addAction: (c) => c.code == 'BITS F464' ? () => added++ : null,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('2 courses to go'), findsOneWidget);
      expect(find.text('Retake'), findsOneWidget);
      expect(find.text('In your degree'), findsOneWidget);
      expect(find.text('1, limit 2'), findsOneWidget);
      await tester.tap(find.text('Pick a section'));
      await tester.tap(find.text('Data Mining'));
      expect(added, 1);
      expect(opened, ['CS F415']);
      await capturePreview(tester, 'minor_details_$name');
    });
  }
}
