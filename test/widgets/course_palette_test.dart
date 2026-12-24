import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/demo_data.dart';
import 'package:timetable_maker/widgets/timetable/course_palette.dart';

void main() {
  testWidgets('a course has the same colour off the week as on it', (
    tester,
  ) async {
    late CoursePalette week, elsewhere;
    final sections = DemoData.selections;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeService().getLightThemeData(AppTheme.sunset),
        home: Builder(
          builder: (context) {
            week = CoursePalette.forCourses(context, [
              for (final s in sections)
                if (s.section.schedule.isNotEmpty) s.courseCode,
            ]);
            elsewhere = CoursePalette.forSections(context, sections);
            return const SizedBox();
          },
        ),
      ),
    );
    for (final s in sections) {
      if (s.section.schedule.isEmpty) continue;
      expect(elsewhere.colorFor(s.courseCode), week.colorFor(s.courseCode));
    }
  });
}
