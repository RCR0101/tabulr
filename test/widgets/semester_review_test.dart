import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/generator/semester_review.dart';
import 'package:timetable_maker/widgets/course_exam_actions.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/data/student_batch.dart';
import '../helpers/test_data.dart';

void main() {
  testWidgets('every planned course appears and only available courses proceed', (t) async {
    final codes = ['csf111', 'ME F212', 'CS F111', 'CE F231', 'BITS F123'];
    SemesterChoice? picked;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SemesterReview(
      draft: (number: 2, codes: codes, warnings: {'csf111': ['Missing CS F110']}),
      catalogue: [makeCourse(), makeCourse(courseCode: 'ME F212', sections: []),
        makeCourse(courseCode: 'CE F231'), makeCourse(courseCode: 'CE F231')],
      campus: 'Pilani', start: (choice) => picked = choice,
    ))));
    for (final code in codes) {
      expect(find.text(code), findsOneWidget);
    }
    for (final label in ['Missing CS F110', 'Already counted', 'No scheduled classes',
        'Multiple matching courses', 'Missing from this term']) {
      expect(find.textContaining(label), findsOneWidget);
    }
    await t.tap(find.textContaining('credit hours'));
    await t.pumpAndSettle();
    expect(find.textContaining('Unavailable in credit hours'), findsOneWidget);
    await t.tap(find.textContaining('units'));
    await t.pumpAndSettle();
    final go = find.text('Continue with 1 course');
    await t.scrollUntilVisible(go, 180, maxScrolls: 6);
    await t.tap(go);
    expect(picked?.codes, {'CS F111'});
    expect(codes, ['csf111', 'ME F212', 'CS F111', 'CE F231', 'BITS F123']);
  });

  testWidgets('a tie starts on what the student registers in', (t) async {
    addTearDown(() => studentBatchForTest = null);
    final catalogue = [makeCourse(),
      makeCourse(courseCode: 'CS U101', lectureCredits: 0, practicalCredits: 0, totalCreditHours: 7)];
    for (final (year, label) in [(2026, '${CreditBasis.hours.label} · 1 of 2'), (2025, '${CreditBasis.units.label} · 1 of 2')]) {
      studentBatchForTest = year;
      await t.pumpWidget(MaterialApp(home: Scaffold(body: SemesterReview(key: ValueKey(year),
        draft: (number: 2, codes: ['CS F111', 'CS U101'], warnings: const {}),
        catalogue: catalogue, campus: 'Pilani', start: (_) {}))));
      expect(t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label)).selected, isTrue);
    }
  });

  test('class details pick the next exam using the campus clock', () {
    final course = makeCourse(midSemExam: makeExam(date: DateTime(2026, 3, 1)),
        endSemExam: makeExam(date: DateTime(2026, 5, 10)));
    expect(nextExam(course, 'goa', now: DateTime.utc(2026, 2, 28))?.kind, 'Midsem');
    expect(nextExam(course, 'goa', now: DateTime.utc(2026, 3, 1, 16))?.kind, 'Compre');
    expect(nextExam(course, 'goa', now: DateTime.utc(2026, 5, 11)), isNull);
  });
}
