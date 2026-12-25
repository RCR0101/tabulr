import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/calendar/calendar_blocks.dart';
import 'package:timetable_maker/widgets/calendar/calendar_item.dart';

void main() {
  testWidgets('a class in the phone day list takes its own height, and the hours after it show', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          SlotBlock(
            item: CalendarItem(slotKey: 'x', title: 'CS F211', subtitle: 'L1', hour: 3, type: CalendarItemType.classSlot, color: Colors.blue),
            onTap: () {},
            onLongPress: () {},
          ),
          const Text('next hour'),
        ]),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(SlotBlock)).height, inInclusiveRange(44, 80));
    expect(find.text('next hour'), findsOneWidget);
  });
}
