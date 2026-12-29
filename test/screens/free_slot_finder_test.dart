import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/free_slot_finder_screen.dart';
import 'package:timetable_maker/widgets/shared_week_grid.dart';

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

  test('the week runs as late as the latest class', () {
    expect(SharedWeekGrid.hoursFor([]).last, 10);
    expect(SharedWeekGrid.hoursFor([{'0-3'}, {'2-11'}]).last, 11);
  });

  testWidgets('a 6 PM class shows as busy', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SharedWeekGrid(
          people: const [(name: 'Me', color: Colors.blue, busy: {'0-11'})],
          isPicked: (_, _) => false,
          onTap: (_, _) {},
        ),
      ),
    ));
    expect(find.bySemanticsLabel('Mon 6:00, busy'), findsOneWidget);
    expect(find.bySemanticsLabel('Tue 6:00, free'), findsOneWidget);
  });

  test('a full day and days without classes offer nothing', () {
    expect(best([{for (var h = 1; h <= 10; h++) '2-$h'}]), isEmpty);
    expect(best([{}, {}]), isEmpty);
  });
}
