import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/common/app_dialog.dart';

void main() {
  testWidgets('screen readers get a pop-up\'s title and subtitle', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: AppDialogFrame(
          title: 'The title',
          subtitle: 'The subtitle',
          content: Text('The body'),
          actions: [],
        ),
      ),
    ));
    expect(
      tester.getSemantics(find.text('The title')),
      matchesSemantics(label: 'The title', namesRoute: true),
    );
    expect(tester.getSemantics(find.text('The subtitle')).label, 'The subtitle');
    handle.dispose();
  });
}
