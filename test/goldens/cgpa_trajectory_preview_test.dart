import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/cgpa_data.dart';
import 'package:timetable_maker/models/course_type.dart';
import 'package:timetable_maker/screens/cgpa_trajectory_screen.dart';
import 'package:timetable_maker/widgets/charts/cgpa_trajectory_chart.dart';

import '../helpers/preview_harness.dart';

/// Renders the CGPA trajectory for a long record, to check label crowding on a
/// phone.
void main() {
  setUpAll(loadPreviewFont);
  setUp(() => SharedPreferences.setMockInitialValues({'cgpa_target_main': 8.0}));

  SemesterData sem(String name, List<String> grades, {double credits = 4}) =>
      SemesterData(
        semesterName: name,
        courses: [
          for (final (i, g) in grades.indexed)
            CourseEntry(
              courseCode: '$name-$i',
              courseTitle: 'Course $i',
              credits: credits,
              courseType: CourseType.normal,
              grade: g,
            ),
        ],
      );

  final data = CGPAData(
    semesters: {
      '1-1': sem('1-1', ['B', 'B-', 'C', 'A-', 'B']),
      '1-2': sem('1-2', ['A-', 'B', 'B', 'A', 'B-']),
      '2-1': sem('2-1', ['C', 'C-', 'D', 'B-', 'C']),
      '2-2': sem('2-2', ['B', 'B', 'A-', 'B-', 'C']),
      'ST 1': sem('ST 1', ['A'], credits: 3),
      '3-1': sem('3-1', ['A-', 'A', 'B', 'A-', 'A']),
      '3-2': sem('3-2', ['A', 'A', 'A-', 'B', 'A']),
      'ST 2': sem('ST 2', ['B-'], credits: 3),
      '4-1': sem('4-1', ['A-', 'B', 'A', 'A-']),
    },
  );

  for (final (name, brightness) in previewBrightnesses) {
    testWidgets('render cgpa trajectory - $name', (tester) async {
      usePreviewSurface(tester, const Size(820, 1500));
      await tester.pumpWidget(
        MaterialApp(
          theme: previewTheme(brightness),
          home: CgpaTrajectoryScreen(cgpaData: data),
        ),
      );
      await tester.pumpAndSettle();

      // Readout starts on the latest semester…
      expect(find.textContaining('4-1  SGPA 9.00'), findsOneWidget);
      // …and follows a tap on another column (2-1 is the 3rd of 9).
      final plot = tester.getRect(find.descendant(
        of: find.byType(CgpaTrajectoryChart),
        matching: find.byType(CustomPaint),
      ).last);
      final slot = (plot.width - 24) / 9;
      await tester.tapAt(Offset(plot.left + 24 + slot * 2.5, plot.center.dy));
      await tester.pumpAndSettle();
      expect(find.textContaining('2-1  SGPA 5.60'), findsOneWidget);
      expect(find.text('Target 8.00'), findsOneWidget);
      await tester.tap(find.byTooltip('Next semester'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2-2  SGPA'), findsOneWidget);
      final icon = find.byIcon(Icons.chevron_left).first;
      Focus.of(tester.element(icon)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(find.textContaining('2-1  SGPA 5.60'), findsOneWidget);
      await capturePreview(tester, 'cgpa_trajectory_$name');
    });
  }
}
