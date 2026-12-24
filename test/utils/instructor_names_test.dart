import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course_history.dart';
import 'package:timetable_maker/utils/instructor_names.dart';

void main() {
  test('spellings of one person are joined and look-alikes are not', () {
    final people = resolveNames([
      'JAMMA TRINATH',
      'TRINATH JAMMA',
      'ABHIJITH VJ',
      'ABHIJITH V J',
      'BANDHAN BANDHU MAJUM',
      'BANDHAN BANDHU MAJUMDAR',
      'ANIL KUMAR B M',
      'P ANIL KUMAR',
      'SUBHOJIT ROY',
      'SUBHAJIT ROY',
      'MUDDASANI RAJKUMAR',
      'MUDDASANI RAJKUMARI',
      'JYOTI SHARMA',
      'JYOTI SHARMA(RS)',
      'MANASA RAO <x@example.com>',
      'SAI SHREYA CHERUVU SAI SHREYA CHERUVU',
      'K S DEEPAK',
      'MOHD FIRASATH ALI',
      'MOHD FIRASATH ALI K S DEEPAK',
    ]);
    expect(people['JAMMA TRINATH'], people['TRINATH JAMMA']);
    expect(people['ABHIJITH VJ'], ['ABHIJITH V J']);
    expect(people['BANDHAN BANDHU MAJUM'], ['BANDHAN BANDHU MAJUMDAR']);
    for (final apart in [
      'ANIL KUMAR B M',
      'P ANIL KUMAR',
      'SUBHOJIT ROY',
      'SUBHAJIT ROY',
      'MUDDASANI RAJKUMAR',
      'JYOTI SHARMA',
      'JYOTI SHARMA(RS)',
    ]) {
      expect(people[apart], [apart]);
    }
    expect(people['MANASA RAO <x@example.com>'], ['MANASA RAO']);
    expect(people['SAI SHREYA CHERUVU SAI SHREYA CHERUVU'], [
      'SAI SHREYA CHERUVU',
    ]);
    expect(people['MOHD FIRASATH ALI K S DEEPAK'], [
      'MOHD FIRASATH ALI',
      'K S DEEPAK',
    ]);
  });

  test('checked spellings are joined under the right one', () {
    final people = resolveNames([
      'ONKAR KULKARNI',
      'ONKAR P KULKARNI',
      'OMKAR KULKARNI',
      'ARANYA BHUTI BHATTACHARJEE',
      'ARANYA BHUTI BHATTACHE',
      'ARANYA BHUTI BHATTACHERJEE',
      'MAYA VINAY',
    ]);
    expect(people['OMKAR KULKARNI'], ['ONKAR P KULKARNI']);
    expect(people['ONKAR KULKARNI'], ['ONKAR P KULKARNI']);
    expect(people['ARANYA BHUTI BHATTACHE'], ['ARANYA BHUTI BHATTACHARJEE']);
    // Not on this campus under the other spelling, so left as written.
    expect(people['MAYA VINAY'], ['MAYA VINAY']);
  });

  test('a cut-off name keeps its record under the full one', () {
    Map<String, dynamic> term(String id, String who) => {
      'term': id,
      'courses': {
        'CS_F211': {
          'instructors': [who],
          'ic': [who],
          'sections': 1,
        },
      },
    };
    final history = CourseHistory.fromBundle([
      term('2025-26-1', 'BANDHAN BANDHU MAJUM'),
      term('2025-26-2', 'BANDHAN BANDHU MAJUMDAR'),
    ]);
    expect(history.instructors.single.terms, hasLength(2));
    expect(
      history.keyOf('Bandhan Bandhu Majum'),
      history.keyOf('Dr. Bandhan Bandhu Majumdar'),
    );
  });
}
