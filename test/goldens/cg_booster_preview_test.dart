import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/cgpa_data.dart';
import 'package:timetable_maker/models/course_type.dart';
import 'package:timetable_maker/screens/cg_booster_screen.dart';

import '../helpers/preview_harness.dart';

/// Renders the CG Booster with a course at the repeat limit, one repeated once
/// and the grade cap set, so the retake rules can be looked at. Also pins the
/// two rules: a capped search never plans above the cap, and a course at the
/// limit cannot be ticked.
void main() {
  setUpAll(loadPreviewFont);

  CourseEntry e(String code, String title, String grade) => CourseEntry(
    courseCode: code,
    courseTitle: title,
    credits: 4,
    courseType: CourseType.normal,
    grade: grade,
  );

  // Latest grades: C, B, B-, A-, A over 20 units = CG 8.00.
  final data = CGPAData(
    semesters: {
      '1-1': SemesterData(
        semesterName: '1-1',
        courses: [
          e('CS F111', 'Computer Programming', 'E'),
          e('MATH F111', 'Mathematics I', 'C'),
          e('PHY F111', 'Mechanics, Oscillations and Waves', 'B-'),
        ],
      ),
      '1-2': SemesterData(
        semesterName: '1-2',
        courses: [
          e('BIO F111', 'General Biology', 'A-'),
          e('EEE F111', 'Electrical Sciences', 'A'),
        ],
      ),
      '2-1': SemesterData(
        semesterName: '2-1',
        courses: [
          e('CS F111', 'Computer Programming', 'D'),
          e('MATH F111', 'Mathematics I', 'B'),
        ],
      ),
      '3-1': SemesterData(
        semesterName: '3-1',
        courses: [e('CS F111', 'Computer Programming', 'C')],
      ),
    },
  );

  for (final (name, brightness) in previewBrightnesses) {
   for (final (device, size) in [
    ('phone', const Size(820, 2200)),
    ('desktop', const Size(2400, 1500)),
   ]) {
    testWidgets('render cg booster - $device $name', (tester) async {
      usePreviewSurface(tester, size);

      await tester.pumpWidget(
        MaterialApp(
          theme: previewTheme(brightness),
          home: CGBoosterScreen(cgpaData: data),
        ),
      );
      await tester.pumpAndSettle();

      // CS F111 is at the limit: shown, but its checkbox does nothing.
      final boxes = tester.widgetList<Checkbox>(find.byType(Checkbox));
      expect(boxes.where((b) => b.onChanged == null).length, 1);
      expect(find.textContaining('no more retakes allowed'), findsOneWidget);
      expect(find.textContaining('Repeated once (2-1)'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '8.4');
      await tester.tap(find.text('Advanced settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('A- (9 points)').last);
      await tester.pumpAndSettle();

      // Results update live; no button to press.
      expect(find.textContaining('ways to get there'), findsOneWidget);
      // Capped at A-: no plan may ask for an A.
      expect(find.text('A'), findsNothing);

      await capturePreview(tester, 'cg_booster_${device}_$name');
    });
   }
  }
}
