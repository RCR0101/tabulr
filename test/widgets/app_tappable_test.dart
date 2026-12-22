import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/common/app_tappable.dart';

void main() {
  testWidgets('Tab reaches it, Enter and Space press it', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            const AppTappable(child: Text('inert')),
            AppTappable(onTap: () => taps++, child: const Text('go')),
          ],
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(taps, 2);
    await tester.tap(find.text('go'));
    expect(taps, 3);
  });
}
