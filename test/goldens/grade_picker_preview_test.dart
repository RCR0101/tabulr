import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/widgets/cgpa/grade_picker.dart';

import '../helpers/preview_harness.dart';

void main() {
  setUpAll(loadPreviewFont);

  for (final (name, brightness) in previewBrightnesses) {
    testWidgets('picking a grade - $name', (tester) async {
      usePreviewSurface(tester, const Size(720, 1040));
      String? picked = 'B';
      await tester.pumpWidget(RepaintBoundary(child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: previewTheme(brightness),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: StatefulBuilder(
              builder: (context, set) => Align(
                alignment: Alignment.topRight,
                child: SizedBox(
                  width: 164,
                  child: GradePicker(
                    value: picked,
                    grades: GradeConstants.normalWithReports,
                    onChanged: (g) => set(() => picked = g),
                  ),
                ),
              ),
            ),
          ),
        ),
      )));
      await tester.tap(find.byType(GradePicker));
      await tester.pumpAndSettle();
      await capturePreview(tester, 'grade_picker_$name');
      await tester.tap(find.text('A-'));
      await tester.pumpAndSettle();
      expect(picked, 'A-');
      expect(find.text('Withdrawn'), findsNothing);
    });
  }
}
