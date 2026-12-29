import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/student_batch.dart';

import '../helpers/test_data.dart';

void main() {
  tearDown(() => studentBatchForTest = null);

  final inHours = makeCourse(
    lectureCredits: 0,
    practicalCredits: 0,
    totalCredits: 0,
    totalCreditHours: 7,
  );
  final inUnits = makeCourse(courseCode: 'ME F211');

  CreditBasis basis(int? year, List<Course> courses) {
    studentBatchForTest = year;
    return studentBasis(courses);
  }

  test('the year joined comes from a BITS email only', () {
    int? year(String email) => batchFromId(AuthService.deriveUserDocId(email));
    expect(year('f20260123@hyderabad.bits-pilani.ac.in'), 2026);
    expect(year('H20260123@goa.bits-pilani.ac.in'), 2026);
    expect(year('f20230123@pilani.bits-pilani.ac.in'), 2023);
    expect(year('f20260123@gmail.com'), isNull);
    expect(year('some.professor@hyderabad.bits-pilani.ac.in'), isNull);
    expect(year('club2026@hyderabad.bits-pilani.ac.in'), isNull);
  });

  test('2026 onwards counts in credit hours, everyone else in units', () {
    expect(basis(2026, [inUnits, inHours]), CreditBasis.hours);
    expect(basis(2027, [inUnits, inHours]), CreditBasis.hours);
    expect(basis(2025, [inUnits, inHours]), CreditBasis.units);
    expect(basis(null, [inUnits, inHours]), CreditBasis.units);
  });

  test('units where nothing is offered in hours, or no course would show', () {
    expect(basis(2026, [inUnits]), CreditBasis.units);
    expect(basis(2026, []), CreditBasis.hours, reason: 'the list did not load');
  });
}
