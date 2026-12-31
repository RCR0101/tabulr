import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/details_panel.dart';

void main() {
  testWidgets('Esc closes the side panel, but not from behind a pop-up', (
    tester,
  ) async {
    var closed = 0;
    late BuildContext page;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            page = context;
            return Scaffold(
              body: DetailsPanel.root(
                (_) => const Text('Panel'),
                onClose: () => closed++,
              ),
            );
          },
        ),
      ),
    );

    showDialog<void>(context: page, builder: (_) => const Dialog(child: Text('Over')));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Over'), findsNothing);
    expect(closed, 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(closed, 1);
  });
}
