import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/cgpa_data.dart';
import 'package:timetable_maker/models/course_type.dart';
import 'package:timetable_maker/screens/cgpa_target_screen.dart';
import 'package:timetable_maker/widgets/cgpa/retakes_tab.dart';

import '../helpers/preview_harness.dart';

void main() {
  setUpAll(loadPreviewFont);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  CourseEntry course(String code, double units, [String? grade]) => CourseEntry(
    courseCode: code,
    courseTitle: 'Course $code',
    credits: units,
    courseType: CourseType.normal,
    grade: grade,
  );

  // 20 units at B (CGPA 8.00), with one 3-unit course still to be graded.
  final data = CGPAData(
    semesters: {
      '1-1': SemesterData(
        semesterName: '1-1',
        courses: [for (var i = 0; i < 5; i++) course('CS F10$i', 4, 'B')],
      ),
      '1-2': SemesterData(
        semesterName: '1-2',
        courses: [course('MATH F112', 3)],
      ),
    },
  );

  Future<void> open(
    WidgetTester tester, {
    String? profile,
    CgpaTargetTab? tab = CgpaTargetTab.thisSemester,
    Size size = const Size(820, 1700),
    CGPAData? of,
  }) async {
    usePreviewSurface(tester, size);
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          key: UniqueKey(),
          theme: previewTheme(Brightness.light),
          home: CgpaTargetScreen(
            cgpaData: of ?? data,
            profileId: profile,
            initialTab: tab,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('the retakes that lift the CGPA most count, however many are ticked', () {
    // Eight 1-unit C courses, then three 5-unit B- ones worth far more.
    final many = CGPAData(
      semesters: {
        '1-1': SemesterData(
          semesterName: '1-1',
          courses: [
            for (var i = 0; i < 8; i++) course('CS F10$i', 1, 'C'),
            for (var i = 0; i < 3; i++) course('CS F20$i', 5, 'B-'),
          ],
        ),
      },
    );
    // (8*6 + 15*7 + 15*3 + 5*4) / 23
    expect(RetakesTab.bestPossible(many), closeTo(218 / 23, 0.001));
  });

  testWidgets('one target drives all three tabs and is kept per profile', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('8.10'), findsWidgets);
    expect(await CgpaTargetScreen.savedTarget(null), isNull);

    await tester.enterText(find.byType(TextField).first, '8.11');
    await tester.pumpAndSettle();
    expect(await CgpaTargetScreen.savedTarget(null), 8.11);
    expect(await CgpaTargetScreen.savedTarget('friend'), isNull);

    // (8.11 * 40 - 160) / 20, over last semester's 20 units.
    await tester.tap(find.text('Next semester'));
    await tester.pumpAndSettle();
    expect(find.text('8.22'), findsOneWidget);

    await tester.tap(find.text('Retakes'));
    await tester.pumpAndSettle();
    expect(find.textContaining('found · fewest'), findsOneWidget);
    // Raised while this tab is showing, and the others still follow.
    await tester.enterText(find.byType(TextField).first, '8.12');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next semester'));
    await tester.pumpAndSettle();
    expect(find.text('8.24'), findsOneWidget);

    await open(tester, profile: 'friend');
    expect(find.text('8.10'), findsWidgets);
    await open(tester);
    expect(find.text('8.12'), findsWidgets);
  });

  testWidgets('opens on next semester once every grade is in', (tester) async {
    int tab() => tester.widget<TabBar>(find.byType(TabBar)).controller!.index;
    await open(tester, tab: null); // 1-2 still has a course to grade
    expect(tab(), CgpaTargetTab.thisSemester.index);
    await open(
      tester,
      tab: null,
      of: CGPAData(semesters: {'1-1': data.semesters['1-1']!}),
    );
    expect(tab(), CgpaTargetTab.nextSemester.index);
    await open(tester, tab: null, of: CGPAData(semesters: const {}));
    expect(tab(), CgpaTargetTab.thisSemester.index);
  });

  testWidgets('a half-typed target keeps the last one and says what to type', (
    tester,
  ) async {
    await open(tester);
    for (final bad in ['', '11', 'abc']) {
      await tester.enterText(find.byType(TextField).first, bad);
      await tester.pumpAndSettle();
      expect(find.text('Type a number up to 10'), findsOneWidget);
      expect(await CgpaTargetScreen.savedTarget(null), isNull);
    }
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets('retakes show whether the target is passed or out of reach', (
    tester,
  ) async {
    for (final target in [5.0, 9.99]) {
      SharedPreferences.setMockInitialValues({'cgpa_target_main': target});
      await open(
        tester,
        tab: CgpaTargetTab.retakes,
        of: CGPAData(
          semesters: {
            '1-1': SemesterData(
              semesterName: '1-1',
              // Ten courses: eight A's in retakes still fall short of 9.99.
              courses: [
                for (var i = 0; i < 10; i++) course('CS F1${i}0', 4, 'B'),
              ],
            ),
          },
        ),
      );
      expect(find.text('What each retake could do'), findsOneWidget);
      // One B to A out of ten courses.
      expect(find.text('CGPA 8.20'), findsOneWidget);
      await tester.ensureVisible(find.text('See all 10'));
      await tester.tap(find.text('See all 10'));
      await tester.pumpAndSettle();
      expect(find.text('CGPA 8.20'), findsNWidgets(10));
      await capturePreview(tester, 'cgpa_target_retakes_${target.toInt()}');
    }
  });

  testWidgets('out of reach says so and leads to a way that works', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'cgpa_target_main': 9.5});
    await open(tester);
    expect(find.textContaining('Not possible this semester alone'), findsOneWidget);
    // An A in every retake makes 10; one more semester tops out at 9.
    expect(find.widgetWithText(ActionChip, 'Next semester'), findsNothing);
    await capturePreview(tester, 'cgpa_target_out_of_reach');
    await tester.tap(find.widgetWithText(ActionChip, 'Retakes'));
    await tester.pumpAndSettle();
    expect(find.textContaining('found · fewest'), findsOneWidget);
  });

  testWidgets('a new record and a small phone with large text both hold up', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final tab in CgpaTargetTab.values) {
      await open(tester, tab: tab, size: const Size(680, 1200));
      expect(tester.takeException(), isNull);
      await open(
        tester,
        tab: tab,
        size: const Size(680, 1200),
        of: CGPAData(semesters: {}),
      );
      expect(find.text('No grades entered yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('render next semester', (tester) async {
    await open(tester, tab: CgpaTargetTab.nextSemester);
    await capturePreview(tester, 'cgpa_target_next');
  });
}
