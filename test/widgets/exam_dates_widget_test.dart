import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/exam_dates_widget.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

void main() {
  testWidgets('same time is worse than same day, and neither marks other days', (tester) async {
    ExamSchedule at(int day, TimeSlot slot) => makeExam(date: DateTime(2027, 3, day), timeSlot: slot);
    final courses = [
      makeCourse(courseCode: 'AN F312', midSemExam: at(8, TimeSlot.MS3)),
      makeCourse(courseCode: 'BIO F451', midSemExam: at(8, TimeSlot.MS3)),
      makeCourse(courseCode: 'BIOT F422', midSemExam: at(13, TimeSlot.MS4)),
      makeCourse(courseCode: 'CS F363', midSemExam: at(13, TimeSlot.MS1)),
      makeCourse(courseCode: 'CS F303', midSemExam: at(9, TimeSlot.MS2)),
    ];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ExamDatesWidget(
          courses: courses,
          selectedSections: [for (final c in courses) makeSelectedSection(courseCode: c.courseCode)],
        ),
      ),
    ));
    expect(find.text('Same time'), findsNWidgets(2));
    expect(find.text('Same day'), findsNWidgets(2));
    expect(find.text('2:00 – 3:30\u00A0PM'), findsNWidgets(2));
    expect(find.text('11:30\u00A0AM – 1:00\u00A0PM'), findsOneWidget);
  });

  testWidgets('a course with no exam comes last both ways, and says so', (tester) async {
    await loadPreviewFont();
    final courses = [
      makeCourse(courseCode: 'CS F111'),
      makeCourse(courseCode: 'CS F211', midSemExam: makeExam(date: DateTime(2027, 3, 8), timeSlot: TimeSlot.MS2)),
      makeCourse(courseCode: 'CS F212', midSemExam: makeExam(date: DateTime(2027, 3, 9), timeSlot: TimeSlot.MS2)),
    ];
    tester.view.physicalSize = const Size(660, 900);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(child: MaterialApp(
      theme: ThemeService().getLightThemeData(AppTheme.githubDark),
      home: Scaffold(
        body: ExamDatesWidget(
          courses: courses,
          selectedSections: [for (final c in courses) makeSelectedSection(courseCode: c.courseCode)],
        ),
      ),
    )));
    List<String> order() => ([for (final c in courses) c.courseCode]
      ..sort((a, b) => tester.getTopLeft(find.text(a)).dy.compareTo(tester.getTopLeft(find.text(b)).dy)));
    await tester.tap(find.text('Midsem').first);
    await tester.pump();
    expect(order(), ['CS F211', 'CS F212', 'CS F111']);
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pump();
    expect(order(), ['CS F212', 'CS F211', 'CS F111']);
    expect(find.text('Not listed'), findsWidgets);
    await capturePreview(tester, 'exam_dates_narrow');
    // The whole time shows, on two lines if it must.
    final time = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text('11:30\u00A0AM – 1:00\u00A0PM').first, matching: find.byType(RichText)));
    expect(time.didExceedMaxLines, isFalse);
    expect(time.maxLines, isNull);
  });
}
