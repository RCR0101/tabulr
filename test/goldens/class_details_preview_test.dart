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

  final course = makeCourse(
    courseCode: 'BITS F330',
    courseTitle: 'Negotiation Skills and Techniques',
    sections: [
      makeSection(days: [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F], hours: [8], instructor: 'RAJASEKARAN RAGHUNATHAN, Bidisha Saha', room: 'J220'),
      makeSection(sectionId: 'L2', days: [DayOfWeek.T], hours: [3], instructor: 'Shreya Biswas', room: 'J107'),
      makeSection(sectionId: 'T1', type: SectionType.T, days: [DayOfWeek.Th], hours: [2], room: 'J107'),
    ],
    midSemExam: makeExam(date: DateTime(2027, 3, 11), timeSlot: TimeSlot.MS4),
    endSemExam: makeExam(date: DateTime(2027, 5, 8), timeSlot: TimeSlot.AN),
  );
  final tt = makeTimetable(courses: [course], selectedSections: [
    for (final s in [course.sections.first, course.sections.last])
      makeSelectedSection(courseCode: course.courseCode, sectionId: s.sectionId, section: s),
  ]);

  for (final (name, brightness) in previewBrightnesses) {
    for (final phone in [false, true]) {
      testWidgets('class details show both exams, phone $phone, $name', (tester) async {
        usePreviewSurface(tester, phone ? const Size(820, 1700) : const Size(2600, 1500));
        var removed = '';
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
            onRemoveSection: (_, __) {},
            onRemoveCourse: (code) => removed = code,
            onSwitchSection: (_, __) {},
          )),
        )));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('BITS').first);
        await tester.pumpAndSettle();
        await capturePreview(tester, 'class_details_${phone ? 'phone' : 'desktop'}_$name');
        expect(find.text('11 Mar'), findsOneWidget);
        expect(find.text('8 May'), findsOneWidget);
        expect(find.textContaining('Negotiation Skills'), findsWidgets);
        // Both exams as tall as each other, whatever their times.
        expect(tester.getTopLeft(find.text('11 Mar')).dy, tester.getTopLeft(find.text('8 May')).dy);
        await tester.ensureVisible(find.text('Remove'));
        await tester.tap(find.text('Remove'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('All of BITS F330'));
        await tester.pumpAndSettle();
        expect(removed, 'BITS F330');
      });
    }
  }
}
