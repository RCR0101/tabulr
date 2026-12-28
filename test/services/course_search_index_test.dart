import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/core/course_search_index.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';

void main() {
  final index = CourseSearchIndex([
    ('CS F212', 'Database Systems'),
    ('CS F372', 'Operating Systems'),
    ('CS F213', 'Object Oriented Programming'),
    for (int i = 20; i >= 10; i--) ('TEST F$i', 'Topics in Systems'),
  ]);

  test('strong matches stay deterministic and disambiguate titles', () {
    for (final q in [
      'dbms',
      'CS-F212',
      'csf212',
      'database',
      'systems database',
    ]) {
      final result = index.search(q);
      expect(result.single.code, 'CS F212');
      expect(result.single.approximate, isFalse);
    }
    expect(index.search('topics').map((e) => e.code), [
      for (var i = 10; i <= 17; i++) 'TEST F$i',
    ]);
    expect(index.search(''), hasLength(8));
  });

  test('suggests misspelled titles only on a plain title miss', () {
    final result = index.search('databse systems').first;
    expect(result.code, 'CS F212');
    expect(result.approximate, isTrue);
    expect(index.search('opreating systems').first.code, 'CS F372');
    for (final q in [
      'dbsm',
      'cs f211',
      'dbms p1 full',
      '-',
      'x' * 70,
      'sys*tems',
    ]) {
      expect(index.search(q), isEmpty);
    }
  });

  test('explicit departments outrank profile and local availability on shared titles', () {
    final shared = CourseSearchIndex([
      ('ME F212', 'Fluid Mechanics'), ('CE F231', 'Fluid Mechanics'),
      ('CHE F212', 'Fluid Mechanics'), ('AN F211', 'Fluid Mechanics and Machines'),
    ]);
    expect(shared.search('fluid mechanics', departments: {'ME'}).first.code, 'ME F212');
    expect(shared.search('fluid mechanics', offered: {'CHE F212'}).first.code, 'CHE F212');
    expect(shared.search('me fluid mechanics', departments: {'CHE'}).first.code, 'ME F212');
    expect(shared.search('me fluid mecanics').single.code, 'ME F212');
    expect(shared.search('ce f231', departments: {'ME'}).single.code, 'CE F231');
  });

  test('same-campus catalogue replacement invalidates cached keys', () {
    final master = CoursesMasterService();
    addTearDown(master.resetForTest);
    void load(String title) => master.seedForTest([
      CourseMasterEntry(
        courseCode: 'EX F110',
        title: title,
        credits: 3,
        type: 'Normal',
      ),
    ]);
    load('Operating Systems');
    final first = master.searchIndex;
    expect(first, same(master.searchIndex));
    load('Computer Networks');
    expect(master.searchIndex, isNot(same(first)));
    expect(master.searchIndex.search('operating'), isEmpty);
    expect(master.searchIndex.search('networks').single.code, 'EX F110');
    master.resetForTest();
    expect(master.searchIndex.search('networks'), isEmpty);
  });
}
