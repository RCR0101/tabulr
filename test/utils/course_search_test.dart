import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/utils/course_search.dart';

void main() {
  test('a course is found by code, title or what students call it', () {
    bool ml(String q) => courseMatches('BITS F464', 'Machine Learning', q);
    for (final q in ['ml', 'ML ', 'machine', 'bits f46']) {
      expect(ml(q), isTrue, reason: q);
    }
    expect(ml('dsa'), isFalse);
    expect(courseMatches('CS F211', 'Data Structures & Algorithms', 'dsa'), isTrue);
  });
}
