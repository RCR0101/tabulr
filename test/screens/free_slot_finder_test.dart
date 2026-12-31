import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/free_slot_finder_screen.dart';
import 'package:timetable_maker/widgets/shared_week_grid.dart';
import 'package:timetable_maker/widgets/timetable/weekly_event_dialog.dart';

void main() {
  List<(int, int, int)> best(List<Set<String>> busy) => [
    for (final t in bestSharedTimes(busy, days: 6, hours: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]))
      (t.day, t.from, t.to),
  ];

  test('free slots show the same boundaries as the reserved event', () {
    const single = FreeSlotRange(4, 4);
    expect(single.label, '11:00 AM – 12:00 PM');
    expect(single.duration, 1);
    const crossingNoon = FreeSlotRange(4, 10);
    expect(crossingNoon.label, '11:00 AM – 6:00 PM');
    expect(crossingNoon.end.hour - crossingNoon.start.hour, crossingNoon.duration);
    expect(crossingNoon.duration, 7);
    expect(const FreeSlotRange(12, 12).label, '7:00 PM – 8:00 PM');
  });

  testWidgets('a blank event stays open until the title is valid', (tester) async {
    String? result;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          result = await showWeeklyEventDialog(context,
              dayLabel: 'Monday', range: const FreeSlotRange(4, 10));
        },
        child: const Text('Open'),
      ),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('11:00 AM – 6:00 PM'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  ');
    await tester.tap(find.text('Add to Calendar'));
    await tester.pumpAndSettle();
    expect(find.text('Enter an event title.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' Study group ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(result, 'Study group');
  });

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
