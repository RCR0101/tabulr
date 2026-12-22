import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/widgets/course_list_widget.dart';
import 'package:timetable_maker/widgets/section_preview.dart';
import 'package:timetable_maker/widgets/timetable_widget.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

void main() {
  setUpAll(loadPreviewFont);

  final dsa = makeCourse(
    courseCode: 'CS F211',
    courseTitle: 'Data Structures and Algorithms',
    sections: [
      makeSection(sectionId: 'L1', days: [DayOfWeek.M, DayOfWeek.W], hours: [2]),
    ],
  );
  final maths = makeCourse(
    courseCode: 'MATH F211',
    courseTitle: 'Mathematics III',
    sections: [
      makeSection(sectionId: 'L1', days: [DayOfWeek.M], hours: [2]),
      makeSection(sectionId: 'L2', days: [DayOfWeek.T, DayOfWeek.F], hours: [9]),
    ],
  );
  final courses = [dsa, maths];
  final selected = [
    makeSelectedSection(
      courseCode: 'CS F211',
      sectionId: 'L1',
      section: dsa.sections.single,
    ),
  ];

  Widget list({List<Course>? shown, void Function(String, String, bool)? onToggle}) =>
      CourseListWidget(
        courses: shown ?? [maths],
        catalog: courses,
        selectedSections: selected,
        onSectionToggle: onToggle ?? (_, __, ___) {},
      );

  Widget beside({List<Course>? shown, ThemeData? theme}) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: Scaffold(
          body: SectionPreviewScope(
            child: Row(
              children: [
                SizedBox(width: 420, child: list(shown: shown)),
                Expanded(
                  child: TimetableWidget(
                    timetableSlots: TimetableService()
                        .generateTimetableSlots(selected, courses),
                    selectedSections: selected,
                    availableCourses: courses,
                    readOnly: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Finder ghost(String id, DayOfWeek day, int hour) =>
      find.byKey(ValueKey('preview-$id-$day-$hour'));

  Future<TestGesture> mouse(WidgetTester tester) async {
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    return gesture;
  }

  testWidgets('pointing at a section draws it on the week, then clears it',
      (tester) async {
    usePreviewSurface(tester, const Size(2600, 1000));
    await tester.pumpWidget(beside());
    await tester.tap(find.text('MATH F211'));
    await tester.pumpAndSettle();
    final pointer = await mouse(tester);

    await pointer.moveTo(tester.getCenter(find.text('L1').first));
    await tester.pumpAndSettle();
    expect(ghost('L1', DayOfWeek.M, 2), findsOneWidget);
    expect(find.text('clash'), findsOneWidget);

    // Friday 4 PM is past the end of this week, which stopped at Wednesday
    // 9 AM: it has to be made room for and scrolled to, not dropped.
    await pointer.moveTo(tester.getCenter(find.text('L2').first));
    await tester.pumpAndSettle();
    expect(ghost('L1', DayOfWeek.M, 2), findsNothing);
    expect(ghost('L2', DayOfWeek.F, 9), findsOneWidget);
    expect(ghost('L2', DayOfWeek.T, 9).hitTestable(), findsOneWidget);
    expect(find.text('clash'), findsNothing);

    await pointer.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.text('Friday'), findsNothing);
  });

  testWidgets('a row filtered away under the pointer takes its preview along',
      (tester) async {
    usePreviewSurface(tester, const Size(2600, 1600));
    await tester.pumpWidget(beside());
    await tester.tap(find.text('MATH F211'));
    await tester.pumpAndSettle();
    final pointer = await mouse(tester);
    await pointer.moveTo(tester.getCenter(find.text('L1').first));
    await tester.pumpAndSettle();
    await tester.pumpWidget(beside(shown: [dsa]));
    await tester.pumpAndSettle();
    expect(ghost('L1', DayOfWeek.M, 2), findsNothing);
    // Leaving the screen altogether must not write to a disposed scope.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving the screen while pointing at a section is safe',
      (tester) async {
    usePreviewSurface(tester, const Size(2600, 1600));
    await tester.pumpWidget(beside());
    await tester.tap(find.text('MATH F211'));
    await tester.pumpAndSettle();
    final pointer = await mouse(tester);
    await pointer.moveTo(tester.getCenter(find.text('L1').first));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('with no week beside the list, a tap opens one and can add',
      (tester) async {
    usePreviewSurface(tester, const Size(820, 1700));
    final toggled = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: list(onToggle: (c, s, on) => toggled.add('$c $s $on')),
      ),
    ));
    await tester.tap(find.text('MATH F211'));
    await tester.pumpAndSettle();
    expect(find.text('Tap a section to see it on your week'), findsOneWidget);

    // A clash is shown, and cannot be added from here either.
    await tester.tap(find.text('L1'));
    await tester.pumpAndSettle();
    expect(ghost('L1', DayOfWeek.M, 2), findsOneWidget);
    expect(find.text('Add L1'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.text('L2'));
    await tester.pumpAndSettle();
    expect(find.text('No class clashes'), findsOneWidget);
    await tester.tap(find.text('Add L2'));
    await tester.pumpAndSettle();
    expect(toggled, ['MATH F211 L2 false']);
  });

  for (final (name, brightness) in previewBrightnesses) {
    testWidgets('renders — $name', (tester) async {
      usePreviewSurface(tester, const Size(2600, 1500));
      await tester.pumpWidget(
        RepaintBoundary(child: beside(theme: previewTheme(brightness))),
      );
      await tester.tap(find.text('MATH F211'));
      await tester.pumpAndSettle();
      final pointer = await mouse(tester);
      await pointer.moveTo(tester.getCenter(find.text('L1').first));
      await tester.pumpAndSettle();
      await capturePreview(tester, 'section_preview_clash_$name');
      await pointer.moveTo(tester.getCenter(find.text('L2').first));
      await tester.pumpAndSettle();
      await capturePreview(tester, 'section_preview_fits_$name');
      await pointer.moveTo(Offset.zero);

      usePreviewSurface(tester, const Size(820, 1700));
      await tester.pumpWidget(RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: previewTheme(brightness),
          home: Scaffold(body: list()),
        ),
      ));
      await tester.pumpAndSettle();
      if (find.text('L2').evaluate().isEmpty) {
        await tester.tap(find.text('MATH F211'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('L2'));
      await tester.pumpAndSettle();
      await capturePreview(tester, 'section_preview_phone_$name');
    });
  }
}
