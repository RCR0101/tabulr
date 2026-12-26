import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/exam_seat_card.dart';

void main() {
  test('exam times read as times, never AN or FN', () {
    expect(
      examTimeLabel('09 March 27 - 09:30 AM to 11:00 AM'),
      '9:30 AM to 11:00 AM',
    );
    expect(examTimeLabel('03/12/2026 AN'), 'Afternoon');
    expect(examTimeLabel('03/12/2026 FN'), 'Morning');
    expect(examTimeLabel('to be announced'), isNull);
  });

  test('an exam counts down until its day is over', () {
    const raw = '09 March 27 - 09:30 AM to 11:00 AM';
    expect(daysToExam(raw, DateTime(2027, 3, 7, 23)), 2);
    expect(daysToExam(raw, DateTime(2027, 3, 9, 20)), 0);
    expect(daysToExam(raw, DateTime(2027, 3, 10)), isNull);
  });
}
