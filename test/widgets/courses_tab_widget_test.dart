import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/utils/course_utils.dart';

import 'package:timetable_maker/widgets/courses_tab_widget.dart';

import '../helpers/test_data.dart';

void main() {
  Widget harness() => MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: 380,
        height: 700,
        child: CoursesTabWidget(
          courses: const [],
          selectedSections: const [],
          projectCount: 0,
          creditBasis: CreditBasis.units,
          onProjectCountChanged: (_) {},
          onSectionToggle: (_, __, ___) {},
        ),
      ),
    ),
  );

  testWidgets('uses Catalog and My Plan instead of three competing tabs', (
    tester,
  ) async {
    await tester.pumpWidget(harness());

    expect(find.text('Catalog  0'), findsOneWidget);
    expect(find.text('My Plan  0'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Exams'), findsNothing);

    await tester.tap(find.text('My Plan  0'));
    await tester.pumpAndSettle();

    expect(find.text('0 selected courses'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Exams'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a search narrows the catalogue, not what is on the timetable', (tester) async {
    final mine = makeCourse(courseCode: 'CS F211', courseTitle: 'Data Structures', sections: [makeSection()]);
    final other = makeCourse(courseCode: 'BITS F464', courseTitle: 'Machine Learning', sections: [makeSection()]);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 380,
          height: 700,
          child: CoursesTabWidget(
            courses: [other], // what "ml" finds
            allCourses: [mine, other],
            selectedSections: [makeSelectedSection(courseCode: 'CS F211', section: mine.sections.first)],
            projectCount: 0,
            onProjectCountChanged: (_) {},
            onSectionToggle: (_, __, ___) {},
          ),
        ),
      ),
    ));
    expect(find.textContaining('${mine.totalCredits.toInt()}/25 units', findRichText: true), findsOneWidget);
    expect(find.text('Catalog  1'), findsOneWidget);
    await tester.tap(find.text('My Plan  1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('CS F211'), findsWidgets);
  });

  test('the course browser knows what students call a course', () {
    final ml = makeCourse(courseCode: 'BITS F464', courseTitle: 'Machine Learning', sections: [makeSection()]);
    final dsa = makeCourse(courseCode: 'CS F211', courseTitle: 'Data Structures & Algorithms', sections: [makeSection()]);
    expect(CourseUtils.searchCourses([ml, dsa], 'ml'), [ml]);
    expect(CourseUtils.searchCourses([ml, dsa], 'DSA'), [dsa]);
    expect(CourseUtils.searchCourses([ml, dsa], 'learning'), [ml]);
  });
}
