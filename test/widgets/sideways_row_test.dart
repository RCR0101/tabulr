import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/common/app_dialog.dart';
import 'package:timetable_maker/widgets/common/sideways_row.dart';

void main() {
  testWidgets('a row fades only at an edge with more behind it', (tester) async {
    Future<List<bool>> fades(double width) async {
      await tester.pumpWidget(MaterialApp(
        home: Center(child: SizedBox(width: 300, child: SidewaysRow.of([
          for (var i = 0; i < 3; i++) SizedBox(width: width, height: 40),
        ]))),
      ));
      await tester.pumpAndSettle();
      final state = tester.state(find.byType(SidewaysRow)) as dynamic;
      return [state.fadesBefore as bool, state.fadesAfter as bool];
    }

    expect(await fades(50), [false, false]);
    expect(await fades(200), [false, true]);
    await tester.drag(find.byType(SidewaysRow), const Offset(-150, 0));
    await tester.pumpAndSettle();
    expect(await fades(200), [true, true]);
    await tester.drag(find.byType(SidewaysRow), const Offset(-900, 0));
    await tester.pumpAndSettle();
    expect(await fades(200), [true, false]);
  });

  testWidgets('the first tap on a suggested name keeps it ready to be replaced', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => TextButton(
      onPressed: () => AppDialog.input(context: context, title: 'New', initialValue: 'Timetable 2'),
      child: const Text('open'),
    ))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField)).controller!;
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(field.selection.textInside(field.text), 'Timetable 2');
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(field.selection.isCollapsed, isTrue);
  });
}
