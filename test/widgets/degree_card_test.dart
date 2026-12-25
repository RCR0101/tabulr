import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/degree_card.dart';

void main() {
  testWidgets('a dual degree shows in full on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var changed = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DegreeCard(branches: const ['B4', 'A7'], detail: 'Semester 3-1', onChange: () => changed++),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Mathematics'), findsOneWidget);
    expect(find.textContaining('Computer Science'), findsOneWidget);
    await tester.tap(find.text('Change'));
    expect(changed, 1);
  });
}
