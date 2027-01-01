import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/screens/add_swap_screen.dart';
import 'package:timetable_maker/services/core/undo_redo_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

/// Renders Add/Swap so the layout can be looked at, and checks the one filter
/// that decides what is listed.
void main() {
  setUpAll(loadPreviewFont);

  final courses = <Course>[
    makeCourse(
      courseCode: 'CS F211',
      courseTitle: 'Data Structures and Algorithms',
      sections: [
        makeSection(sectionId: 'L1', days: [DayOfWeek.M, DayOfWeek.W], hours: [2]),
        makeSection(
            sectionId: 'T1',
            type: SectionType.T,
            days: [DayOfWeek.F],
            hours: [4],
            instructor: 'BIJU K RAVEENDRAN'),
        makeSection(
            sectionId: 'P1',
            type: SectionType.P,
            days: [DayOfWeek.Th],
            hours: [7, 8],
            instructor: 'APURBA DAS'),
      ],
      midSemExam: ExamSchedule(
          date: DateTime(2026, 10, 8), timeSlot: TimeSlot.MS2),
      endSemExam: ExamSchedule(
          date: DateTime(2026, 12, 15), timeSlot: TimeSlot.FN),
    ),
    makeCourse(
      courseCode: 'PHY F213',
      courseTitle: 'Optics and Modern Physics for Engineering Applications',
      sections: [
        makeSection(
            sectionId: 'L2',
            days: [DayOfWeek.T, DayOfWeek.Th],
            hours: [1],
            instructor: 'RAJNEESH KUMAR MISHRA'),
      ],
      midSemExam: ExamSchedule(
          date: DateTime(2026, 10, 9), timeSlot: TimeSlot.MS1),
      endSemExam: ExamSchedule(
          date: DateTime(2026, 12, 18), timeSlot: TimeSlot.AN),
    ),
    makeCourse(
      courseCode: 'ECON F211',
      courseTitle: 'Principles of Economics',
      sections: [
        makeSection(sectionId: 'L1', days: [DayOfWeek.M], hours: [5]),
      ],
    ),
  ];

  final timetable = makeTimetable(
    courses: [
      ...courses,
      makeCourse(
        courseCode: 'MATH F211',
        courseTitle: 'Mathematics III',
        sections: [
          makeSection(sectionId: 'L1', days: [DayOfWeek.M], hours: [2]),
          makeSection(sectionId: 'L2', days: [DayOfWeek.S], hours: [3]),
        ],
      ),
      makeCourse(
        courseCode: 'BIO F111',
        courseTitle: 'General Biology',
        sections: [
          makeSection(sectionId: 'L1', days: [DayOfWeek.M], hours: [2]),
        ],
      ),
    ],
    selectedSections: [
      for (final c in courses)
        for (final s in c.sections)
          makeSelectedSection(
              courseCode: c.courseCode, sectionId: s.sectionId, section: s),
    ],
  );

  Widget screen({ThemeData? theme}) => RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          home: AddSwapScreen(
            timetable: timetable,
            onSectionToggle: (_, __, ___) {},
            undoRedo: UndoRedoService(),
            onUndo: () {},
            revision: ValueNotifier(0),
            allowSectionClash: () => false,
            onReplace: (_) => true,
          ),
        ),
      );

  testWidgets('"Fits my week" leaves only courses with a clash-free choice',
      (tester) async {
    usePreviewSurface(tester, const Size(2600, 4000));
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.text('BIO F111'), findsOneWidget);
    await tester.tap(find.text('Fits my week · 1'));
    await tester.pumpAndSettle();
    expect(find.text('MATH F211'), findsOneWidget);
    expect(find.text('BIO F111'), findsNothing);
  });

  testWidgets('a course counted in credit hours is offered, not called missing', (tester) async {
    usePreviewSurface(tester, const Size(820, 1700));
    final first = makeCourse(courseCode: 'CS U141', courseTitle: 'Discrete Structures', totalCredits: 0, totalCreditHours: 8);
    final tt = makeTimetable(courses: [first, ...courses], selectedSections: []);
    final revision = ValueNotifier(0);
    await tester.pumpWidget(MaterialApp(home: AddSwapScreen(
      timetable: tt,
      onCount: (basis) { tt.creditBasis = basis; revision.value++; },
      onSectionToggle: (_, __, ___) {},
      undoRedo: UndoRedoService(),
      onUndo: () {},
      revision: revision,
      allowSectionClash: () => false,
      onReplace: (_) => true,
    )));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'CS U141');
    await tester.pumpAndSettle();
    expect(find.text('No courses found'), findsNothing);
    await tester.tap(find.text('Count in credit hours'));
    await tester.pumpAndSettle();
    expect(find.text('Discrete Structures'), findsOneWidget);
  });

  testWidgets('Replace starts from the week as it is now', (tester) async {
    usePreviewSurface(tester, const Size(2600, 4000));
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replace one'));
    await tester.pumpAndSettle();
    expect(find.text('Which course needs changing?'), findsOneWidget);
    expect(find.text('Principles of Economics'), findsWidgets);
    await tester.tap(find.text('Add courses'));
    await tester.pumpAndSettle();
    expect(find.text('BIO F111'), findsOneWidget);
  });

  for (final (name, brightness) in previewBrightnesses) {
    for (final (kind, size) in [
      ('desktop', const Size(2600, 1700)),
      ('phone', const Size(820, 1700)),
    ]) {
      testWidgets('add swap $kind — $name', (tester) async {
        usePreviewSurface(tester, size);
        await tester.pumpWidget(screen(theme: brightness == Brightness.dark
            ? ThemeService().getDarkThemeData(AppTheme.githubDark)
            : ThemeService().getLightThemeData(AppTheme.githubDark)));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('MATH F211'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('MATH F211'));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'add_swap_${kind}_$name');
        await tester.tap(find.text('Replace one'));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'add_replace_${kind}_$name');
      });
    }
  }
}
