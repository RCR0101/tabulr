import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/campus.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/widgets/timetable_stats_panel.dart';
import 'package:timetable_maker/widgets/week_strips.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

/// Renders the TT Stats panel so the design can be looked at. Writing the PNG
/// is the point; there is nothing asserted here.
void main() {
  setUpAll(loadPreviewFont);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // A deliberately awkward week: 8 AM starts, a lab that eats lunch, a long
  // back-to-back run, a Saturday tutorial, and a gap on Tuesday.
  final courses = [
    makeCourse(
      courseCode: 'CS F211',
      courseTitle: 'Data Structures & Algorithms',
      lectureCredits: 3,
      practicalCredits: 1,
      sections: [
        makeSection(
            sectionId: 'L1',
            days: [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F],
            hours: [1]),
        makeSection(
            sectionId: 'L2',
            days: [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F],
            hours: [7],
            instructor: 'Prof Y'),
        makeSection(
            sectionId: 'P1',
            type: SectionType.P,
            days: [DayOfWeek.W],
            hours: [5, 6]),
      ],
      midSemExam: makeExam(date: DateTime(2026, 3, 10), timeSlot: TimeSlot.MS1),
      endSemExam: makeExam(date: DateTime(2026, 5, 12), timeSlot: TimeSlot.FN),
    ),
    makeCourse(
      courseCode: 'MATH F211',
      courseTitle: 'Mathematics III',
      lectureCredits: 3,
      practicalCredits: 0,
      sections: [
        makeSection(
            sectionId: 'L1',
            days: [DayOfWeek.T, DayOfWeek.Th],
            hours: [2, 3]),
      ],
      midSemExam: makeExam(date: DateTime(2026, 3, 11), timeSlot: TimeSlot.MS2),
      endSemExam: makeExam(date: DateTime(2026, 5, 14), timeSlot: TimeSlot.AN),
    ),
    makeCourse(
      courseCode: 'EEE F111',
      courseTitle: 'Electrical Sciences',
      lectureCredits: 3,
      practicalCredits: 1,
      sections: [
        makeSection(
            sectionId: 'L1',
            days: [DayOfWeek.M, DayOfWeek.W],
            hours: [2, 3, 4]),
        makeSection(
            sectionId: 'T1',
            type: SectionType.T,
            days: [DayOfWeek.S],
            hours: [4]),
        makeSection(
            sectionId: 'T2',
            type: SectionType.T,
            days: [DayOfWeek.F],
            hours: [2]),
      ],
      midSemExam: makeExam(date: DateTime(2026, 3, 12), timeSlot: TimeSlot.MS1),
      endSemExam: makeExam(date: DateTime(2026, 5, 15), timeSlot: TimeSlot.FN),
    ),
    makeCourse(
      courseCode: 'BITS F225',
      courseTitle: 'Environmental Studies',
      lectureCredits: 3,
      practicalCredits: 0,
      sections: [
        makeSection(sectionId: 'L1', days: [DayOfWeek.T], hours: [8]),
        makeSection(sectionId: 'L2', days: [DayOfWeek.T], hours: [4]),
      ],
      midSemExam: makeExam(date: DateTime(2026, 3, 13), timeSlot: TimeSlot.MS3),
    ),
    makeCourse(
      courseCode: 'HSS F236',
      courseTitle: 'Introduction to Film Studies',
      lectureCredits: 3,
      practicalCredits: 0,
      sections: [
        makeSection(sectionId: 'L1', days: [DayOfWeek.Th], hours: [7, 8]),
      ],
      midSemExam: makeExam(date: DateTime(2026, 3, 16), timeSlot: TimeSlot.MS4),
      endSemExam: makeExam(date: DateTime(2026, 5, 18), timeSlot: TimeSlot.AN),
    ),
  ];

  final timetable = Timetable(
    id: 'preview',
    name: 'Sem 1',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
    campus: Campus.hyderabad,
    availableCourses: courses,
    selectedSections: [
      for (final c in courses)
        for (final s in c.sections.where((s) => s.sectionId.endsWith('1')))
          SelectedSection(
              courseCode: c.courseCode, sectionId: s.sectionId, section: s),
    ],
    clashWarnings: [],
  );

  for (final (name, brightness) in previewBrightnesses) {
    for (final (device, size) in [
      ('phone', const Size(820, 2900)),
      ('desktop', const Size(2000, 1640)),
    ]) {
      testWidgets('render stats - $device $name', (tester) async {
        usePreviewSurface(tester, size);
        await tester.pumpWidget(RepaintBoundary(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: previewTheme(brightness),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showTimetableStats(
                    context,
                    timetable: () => timetable,
                    onSwitch: brightness == Brightness.dark ? null : (_, __) {},
                    onOpen: () {},
                    onReplaceCourse: () {},
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        if (device == 'phone') {
          await tester.tap(find.text('Find a better week'));
          await tester.pumpAndSettle();
          await tester.tap(find.textContaining('CS F211 lecture  ·'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('L1 to L2'));
          await tester.pumpAndSettle();
          // The week at the top, and the same one inside the option.
          expect(find.byType(WeekStrips), findsNWidgets(2));
        } else {
          await tester.tap(find.text('Start later'));
          await tester.tap(find.text('Fewer gaps'));
          await tester.pumpAndSettle();
          await tester.tap(find.textContaining('L1 to L2').first, warnIfMissed: false);
          await tester.pumpAndSettle();
        }
        await capturePreview(tester, 'tt_stats_${device}_$name');
        await tester.tap(find.text('Exams'));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'tt_stats_exams_${device}_$name');
      });
    }
  }
}
