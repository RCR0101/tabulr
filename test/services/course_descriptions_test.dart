import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/data/course_descriptions.dart';

void main() {
  const about = CourseDescriptions({
    'CSF320':
        'Vectors and matrices; probability and statistics for data; an '
        'introduction to machine learning, regression; starting from data.',
  });

  test('finds a topic from the start of its words', () {
    expect(about.mention('CS F320', 'machine learning'), startsWith('…an intro'));
    expect(about.mention('CS F320', 'Vector'), startsWith('Vectors'));
    // Words that are apart still count, in any order.
    expect(about.mention('CS F320', 'regression probability'), isNotNull);
    expect(about.mention('CS F320', 'art'), isNull);
    expect(about.mention('CS F320', 'machine poetry'), isNull);
    expect(about.mention('CS F320', 'an'), isNull);
    expect(about.mention('CS F999', 'machine'), isNull);
  });

  test('the Bulletin file is whole', () {
    final all =
        jsonDecode(File('assets/course_descriptions.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(all.length, greaterThan(1800));
    expect(all['CS F211'], contains('Data structures'));
    final code = RegExp(r'^[A-Z]{2,5} [FGU]\d{3}[A-Z]?$');
    expect(all.keys.where((k) => !code.hasMatch(k)), isEmpty);
    expect(all.values.where((v) => (v as String).length < 40), isEmpty);
  });
}
