import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/admin_todo.dart';
import 'package:timetable_maker/models/cdc_slot.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/data_freshness.dart';

void main() {
  const labels = {'hyderabad': 'Hyderabad', 'pilani': 'Pilani', 'goa': 'Goa'};
  final now = DateTime(2026, 12, 24);

  List<AdminTodo> todos(DateTime at, List<FreshnessRow> rows, {String term = '2026-2027_sem2', DateTime? end, DateTime? endsem}) =>
      datasetTodos(rows, at,
          campusLabels: labels,
          currentTerm: term,
          semesterEnd: end ?? DateTime(2027, 5, 18),
          endsemStart: endsem ?? DateTime(2027, 5, 3));

  test('the term an admin should be on', () {
    expect(expectedTerm(DateTime(2026, 7, 1)), '2026-2027_sem1');
    expect(expectedTerm(now), '2026-2027_sem2');
    expect(expectedTerm(DateTime(2027, 3, 1)), '2026-2027_sem2');
  });

  test('names only the campuses still on last term', () {
    final got = todos(now, [
      FreshnessRow('Timetable', {'hyderabad': now, 'pilani': DateTime(2026, 8), 'goa': null}, page: AdminPage.timetable),
    ]).single;
    expect(got.detail, startsWith('Pilani, Goa.'));
    expect(got.campus, 'pilani');
    expect(got.urgent, isTrue);
  });

  test('exam seating is only late close to the compres', () {
    final rows = [FreshnessRow('Exam seating', {'goa': null}, page: AdminPage.seating)];
    expect(todos(now, rows), isEmpty);
    expect(todos(DateTime(2027, 4, 25), rows), hasLength(1));
  });

  test('archiving waits until the semester has ended', () {
    // December: the new term's booklet is out, but exams are still on.
    expect(todos(DateTime(2026, 12, 5), const [], term: '2026-2027_sem1', end: DateTime(2026, 12, 18)), isEmpty);
    final after = todos(now, const [], term: '2026-2027_sem1', end: DateTime(2026, 12, 18));
    expect(after.map((t) => t.page), [AdminPage.semesterDates, AdminPage.archive]);
  });

  test('missing core courses, but not for a branch this campus does not teach', () {
    final core = {
      'A7': CdcSlot.parseAll(['CS F211', 'CS F212|CS F213', 'CS F241']),
      // Common first-year courses run here, its own don't.
      'A5': CdcSlot.parseAll(['MATH F111', 'PHY F111', 'BIO F111', 'PHA F214', 'PHA F216']),
      'A1': CdcSlot.parseAll(['MATH F111', 'PHY F111', 'BIO F111', 'CHE F211']),
      'A2': CdcSlot.parseAll(['MATH F111', 'PHY F111', 'BIO F111', 'CE F211']),
    };
    expect(missingCore(core, {'CS F211', 'CS F213', 'MATH F111', 'PHY F111', 'BIO F111', 'CHE F211', 'CE F211'}), {'CS F241': {'A7'}});
  });

  test('finds courses with no times, no compre, or an exam outside the term', () {
    Section section(List<int> hours) => Section(
          sectionId: 'L1',
          type: SectionType.L,
          instructor: '',
          room: '',
          schedule: [ScheduleEntry(days: const [DayOfWeek.M], hours: hours)],
        );
    Course course(String code, {List<Section> sections = const [], DateTime? exam, String title = 'X'}) => Course(
          courseCode: code,
          courseTitle: title,
          lectureCredits: 3,
          practicalCredits: 0,
          totalCredits: 3,
          sections: sections,
          endSemExam: exam == null ? null : ExamSchedule(date: exam, timeSlot: TimeSlot.FN),
        );
    final got = timetableTodos(
      campus: 'goa',
      campusLabel: 'Goa',
      coreByBranch: const {},
      semesterStart: DateTime(2027, 1, 7),
      semesterEnd: DateTime(2027, 5, 18),
      courses: [
        course('OK 1', sections: [section([2])], exam: DateTime(2027, 5, 18)),
        course('THESIS', title: 'Thesis'),
        course('NOTIME', sections: [section(const [])]),
        course('NOEXAM', sections: [section([3])]),
        course('OLD', sections: [section([4])], exam: DateTime(2026, 12, 14)),
      ],
    );
    expect(got.map((t) => t.codes), [
      ['OLD'],
      ['NOTIME'],
      ['NOEXAM'],
    ]);
    expect(got.first.urgent, isTrue);
  });
}
