import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/prerequisite.dart';
import 'package:timetable_maker/widgets/course_requirements.dart';

import '../models/academic_record_test.dart' show recordOf;

void main() {
  List<Map<String, dynamic>> groups(List<List<String>> all) => [
    for (final g in all)
      {'options': [for (final c in g) {'course_code': c, 'type': 'pre'}]},
  ];
  final course = CoursePrerequisites.fromMap({
    'course_code': 'CHE F433',
    'groups': groups([['CHE F243', 'ME F213']]),
    'erp_groups': groups([['CHE F214'], ['CHE F243']]),
  });

  Future<void> show(WidgetTester t, List<String> passed) => t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: CourseRequirements(
            course: course,
            byCode: const {},
            record: passed.isEmpty
                ? AcademicRecord.empty
                : recordOf({for (final c in passed) c: (grade: 'A', credits: 3)}),
            onOpen: (_) {},
          ),
        ),
      ),
    ),
  );

  testWidgets("AUGSD's list decides, and the ERP is a warning under it", (t) async {
    await show(t, []);
    expect(find.text('ERP: CHE F214 and CHE F243'), findsOneWidget);
    expect(find.textContaining('By the ERP'), findsNothing); // nothing to judge

    await show(t, ['CHE F243']);
    expect(find.text("You've met the prerequisites for this course."), findsOneWidget);
    expect(find.textContaining('By the ERP you still need CHE F214'), findsOneWidget);

    await show(t, ['CHE F243', 'CHE F214']);
    expect(find.textContaining('By the ERP'), findsNothing); // the same answer
  });

  test('requirements read as a sentence', () {
    CoursePrerequisites of(List<List<String>> all) => CoursePrerequisites.fromMap(
      {'course_code': 'X F100', 'groups': groups(all)},
    );
    expect(of([]).inWords, 'Nothing');
    expect(of([['A F1', 'B F1', 'C F1']]).inWords, 'A F1, B F1 or C F1');
    expect(of([['A F1'], ['B F1', 'C F1'], ['D F1']]).inWords, 'A F1, one of B F1 or C F1 and D F1');
  });
}
