import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/free_slot_finder_screen.dart';

void main() {
  List<(int, int, int)> best(List<Set<String>> busy) => [
    for (final t in bestSharedTimes(busy, days: 6, hours: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]))
      (t.day, t.from, t.to),
  ];

  test('shared gaps between classes come before a longer free evening', () {
    // Monday: busy 1-2, 4 and 7. Tuesday: busy 1 only.
    expect(
      best([
        {'0-1', '0-2', '0-7'},
        {'0-4', '1-1'},
      ]),
      [(0, 5, 6), (0, 3, 3), (1, 2, 10)],
    );
  });

  test('a full day and days without classes offer nothing', () {
    expect(best([{for (var h = 1; h <= 10; h++) '2-$h'}]), isEmpty);
    expect(best([{}, {}]), isEmpty);
  });
}
