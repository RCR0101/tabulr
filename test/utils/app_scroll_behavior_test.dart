import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/utils/app_scroll_behavior.dart';

void main() {
  testWidgets('dragging a list puts the keyboard away', (tester) async {
    await tester.pumpWidget(MaterialApp(
      scrollBehavior: const AppScrollBehavior(),
      home: Scaffold(
        body: Column(children: [
          const TextField(),
          Expanded(child: ListView(children: [for (var i = 0; i < 40; i++) Text('Course $i')])),
        ]),
      ),
    ));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.drag(find.byType(ListView), const Offset(0, -80));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
  });
}
