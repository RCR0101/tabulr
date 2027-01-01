import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/utils/datetime_utils.dart';

void main() {
  test('the FN paper is in the morning and comes before the AN one', () {
    final fn = parseExamDate('03/12/2026 FN')!;
    final an = parseExamDate('03/12/2026 AN')!;
    expect(fn, DateTime(2026, 12, 3, 9));
    expect(an, DateTime(2026, 12, 3, 14));
    expect(fn.isBefore(an), isTrue);
    expect(parseExamDate('03/12/2026 (AN)'), an);
    expect(parseExamDate('3/12/2026'), fn);
    // As an admin types it. Unread dates used to sort as text: 11, 12, 15, 8, 9.
    expect(parseExamDate('3 December 2026'), fn);
    expect(parseExamDate('3 December 2026 AN'), an);
  });

  test('reads a date with a month name and a start time', () {
    expect(
      parseExamDate('09 March 26 - 04:00 PM to 05:30 PM'),
      DateTime(2026, 3, 9, 16),
    );
    expect(
      parseExamDate('9 jan 2027 - 12:15 pm to 01:45 pm'),
      DateTime(2027, 1, 9, 12, 15),
    );
    expect(parseExamDate('09 May 27 - 12:00 AM'), DateTime(2027, 5, 9));
  });

  test('reads a two-digit year in either form as this century', () {
    expect(parseExamDate('03/12/26 (FN)'), DateTime(2026, 12, 3, 9));
    expect(parseExamDate('09 Mar 26 - 09:30 AM')!.year, 2026);
  });

  test('gives null for anything else', () {
    for (final raw in ['', 'TBA', 'AN', '03/12', 'a/b/c', '09 Foo 26 - 04:00 PM', '2026-12-03']) {
      expect(parseExamDate(raw), isNull, reason: raw);
    }
  });
}
