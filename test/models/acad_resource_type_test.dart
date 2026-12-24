import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/acad_resource_type.dart';

void main() {
  test('a paper reads as the term printed on it', () {
    expect(acadTermLabel({'acad_year': 2022, 'semester': 2, 'year': 2022}), '2022-23 · Sem 2');
    expect(acadTermLabel({'acad_year': 2009, 'semester': 1}), '2009-10 · Sem 1');
    expect(acadTermLabel({'acad_year': 2019, 'semester': 'summer'}), '2019-20 · Summer term');
    expect(acadTermLabel({'acad_year': 2023}), '2023-24');
    expect(acadTermLabel({'year': '2024'}), '2024');
    expect(acadTermLabel({}), isNull);
  });

  test('newest first: terms in order, bare years between the two terms they could mean', () {
    int key(Map<String, dynamic> f) => acadTermKey(f);
    final order = [
      {'acad_year': 2023, 'semester': 2}, // exams in 2024
      {'acad_year': 2023, 'semester': 1}, // exams in 2023
      {'year': 2023}, // could be either of the two around it
      {'acad_year': 2022, 'semester': 2},
      {'acad_year': 2022}, // term known, semester not
      <String, dynamic>{}, // undated sorts last
    ];
    // Reversed first, so a tie can't pass by keeping the input order.
    final sorted = [...order.reversed]..sort((a, b) => key(b).compareTo(key(a)));
    expect(sorted, order);
  });

  test('the next exam is the soonest one within three weeks, from today on', () {
    final today = DateTime(2026, 12, 1, 15, 30);
    final next = acadNextExam(midsem: DateTime(2026, 10, 1), compre: DateTime(2026, 12, 10), today: today);
    expect(next?.exam, 'compre');
    expect(acadNextExam(compre: DateTime(2026, 12, 1), today: today)?.exam, 'compre'); // today counts
    expect(acadNextExam(compre: DateTime(2026, 12, 23), today: today), isNull); // 22 days out
    expect(acadNextExam(midsem: DateTime(2026, 11, 30), today: today), isNull); // over
    expect(acadNextExam(today: today), isNull);
  });

  test('a paper gets the solution from the same exam and full term only', () {
    Map<String, dynamic> f(String id, String type, String exam, int? year, int? sem) =>
        {'id': id, 'resource_type': type, 'exam': exam, 'acad_year': year, 'semester': sem};
    final pairs = acadSolutionsFor([
      f('p1', 'pyq', 'compre', 2022, 2),
      f('p2', 'pyq', 'midsem', 2022, 2),
      f('p3', 'pyq', 'compre', 2022, null),
      f('p4', 'pyq', 'compre', 2022, 1),
      f('s1', 'solutions', 'compre', 2022, 2),
      f('s3', 'solutions', 'compre', 2022, null),
    ]);
    expect(pairs.keys.toSet(), {'p1'});
    expect(pairs['p1']?['id'], 's1');
  });

  test('in a term with several papers, each solution goes to the paper it names', () {
    Map<String, dynamic> f(String id, String type, String name) => {
          'id': id, 'resource_type': type, 'name': name,
          'exam': 'quiz', 'acad_year': 2019, 'semester': 1,
        };
    final pairs = acadSolutionsFor([
      f('q1', 'pyq', 'Quiz-1.pdf'),
      f('q1m', 'pyq', 'Quiz-1-makeup.pdf'),
      f('q2', 'pyq', 'Quiz-2.pdf'),
      f('s1', 'solutions', 'Quiz-1-sol.pdf'),
      f('s2', 'solutions', 'Quiz-2-soln (1).pdf'),
    ]);
    expect(pairs['q1']?['id'], 's1');
    expect(pairs['q2']?['id'], 's2');
    // The makeup is a different paper; no badge beats the wrong answers.
    expect(pairs.containsKey('q1m'), isFalse);
    // A solution that names neither paper pairs with nothing.
    expect(
      acadSolutionsFor([f('a', 'pyq', 'compre part1.pdf'), f('b', 'pyq', 'compre part2.pdf'), f('s', 'solutions', 'SOLUTION.pdf')]),
      isEmpty,
    );
  });

  test("a file is your instructor's when its folders name them as a word", () {
    final tokens = acadNameTokens(['Chittaranjan Hota', 'Dr. Ravi Kumar']);
    expect(tokens, {'CHITTARANJAN', 'HOTA', 'RAVI'});
    expect(acadMentions({'path': 'CS F211/C++ Hota Stuff/L1.pdf'}, tokens), isTrue);
    expect(acadMentions({'driveName': 'DSA by Ravi', 'path': 'x.pdf'}, tokens), isTrue);
    expect(acadMentions({'path': 'CS F211/Hotel booking/L1.pdf'}, tokens), isFalse);
    expect(acadMentions({'path': 'Kumar notes/a.pdf'}, tokens), isFalse); // too common to count
    expect(acadMentions({'path': 'a.pdf'}, const {}), isFalse);
  });

  test('an exam pack is that exam\'s papers and solutions, newest first', () {
    Map<String, dynamic> f(String id, String type, String? exam, int year, [int size = 10]) =>
        {'id': id, 'resource_type': type, 'exam': exam, 'acad_year': year, 'semester': 1, 'size': size};
    final files = [
      f('old', 'pyq', 'midsem', 2018),
      f('new', 'pyq', 'midsem', 2024),
      f('key', 'solutions', 'midsem', 2023),
      f('compre', 'pyq', 'compre', 2024),
      f('slides', 'lectures', 'midsem', 2024),
      f('huge', 'pyq', 'midsem', 2022, 1000),
    ];
    ids(List<Map<String, dynamic>> l) => [for (final x in l) x['id']];
    expect(ids(acadExamPack(files, 'midsem', maxBytes: 100)), ['new', 'key', 'old']);
    expect(ids(acadExamPack(files, 'midsem', maxFiles: 1)), ['new']);
    expect(acadExamPack(files, 'quiz'), isEmpty);
  });
}
