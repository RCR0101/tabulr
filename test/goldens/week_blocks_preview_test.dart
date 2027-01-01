import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/timetable_widget.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

void main() {
  setUpAll(loadPreviewFont);

  Course course(String code, String title, List<Section> sections, int day) => makeCourse(
    courseCode: code, courseTitle: title, sections: sections,
    midSemExam: makeExam(date: DateTime(2027, 3, day), timeSlot: TimeSlot.MS2),
    endSemExam: makeExam(date: DateTime(2027, 5, day), timeSlot: TimeSlot.AN),
  );
  // ignore: constant_identifier_names
  const M = DayOfWeek.M, T = DayOfWeek.T, W = DayOfWeek.W, Th = DayOfWeek.Th, F = DayOfWeek.F;
  final courses = [
    course('CS F303', 'Computer Networks', [
      makeSection(days: [T, Th], hours: [2], instructor: 'PARESH SAXENA', room: 'F102'),
      makeSection(sectionId: 'P1', type: SectionType.P, days: [M], hours: [4, 5], instructor: 'Nikumani Choudhury, Vannala Sai Durga', room: 'I015'),
      makeSection(sectionId: 'T1', type: SectionType.T, days: [W], hours: [10], instructor: 'Paresh Saxena', room: 'I122'),
    ], 9),
    course('CS F364', 'Design & Analysis of Algo', [makeSection(days: [M, W, F], hours: [1], instructor: 'APURBA DAS', room: 'F102')], 11),
    course('BITS F330', 'Negotiation Skills and Techniques', [makeSection(days: [M, W, F], hours: [8], instructor: 'RAJASEKARAN RAGHUNATHAN', room: 'J220')], 12),
    course('CS F363', 'Compiler Construction', [
      makeSection(days: [T, Th], hours: [3], instructor: 'J JABEZ CHRISTOPHER', room: 'F102'),
      makeSection(sectionId: 'P2', type: SectionType.P, days: [W], hours: [4, 5], instructor: 'J Jabez Christopher, Karumanchi Jitendra Sai Kumar', room: 'D313'),
    ], 13),
    course('BIOT F422', 'Nanobiotechnology', [makeSection(days: [T, Th], hours: [4], instructor: 'MOHAN RAO CHINTALAGIRI', room: 'G102')], 15),
  ];
  final tt = makeTimetable(courses: courses, selectedSections: [
    for (final c in courses)
      for (final s in c.sections)
        makeSelectedSection(courseCode: c.courseCode, sectionId: s.sectionId, section: s),
  ]);

  for (final (name, brightness) in previewBrightnesses) {
      for (final (layout, phone) in [(TimetableLayout.horizontal, false), (TimetableLayout.vertical, false), (TimetableLayout.vertical, true)]) {
        testWidgets('week blocks ${layout.name}${phone ? ' phone' : ''} $name', (tester) async {
          usePreviewSurface(tester, phone ? const Size(820, 1500) : const Size(2700, 1700));
          await tester.pumpWidget(RepaintBoundary(child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: brightness == Brightness.dark
                ? ThemeService().getDarkThemeData(AppTheme.tabulr)
                : ThemeService().getLightThemeData(AppTheme.tabulr),
            home: Scaffold(body: TimetableWidget(
              timetableSlots: TimetableService().generateTimetableSlots(tt.selectedSections, tt.availableCourses),
              selectedSections: tt.selectedSections,
              availableCourses: tt.availableCourses,
              campusCode: 'hyderabad',
              size: TimetableSize.fit,
              layout: layout,
              onRemoveSection: (_, __) {},
              onRemoveCourse: (_) {},
              onSwitchSection: (_, __) {},
            )),
          )));
          await tester.pumpAndSettle();
          if (layout == TimetableLayout.horizontal) {
            await tester.tap(find.textContaining('F303').first);
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
          await capturePreview(tester, 'block_${phone ? 'phone' : layout.name}_$name');
        });
      }
  }
}
