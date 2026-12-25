import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/design_constants.dart';
import 'package:timetable_maker/widgets/common/app_dropdown.dart';
import 'package:timetable_maker/widgets/common/app_tappable.dart';

import '../helpers/preview_harness.dart';

void main() {
  setUpAll(loadPreviewFont);

  Future<void> pump(
    WidgetTester tester,
    Size size,
    int count,
    ValueChanged<int?> onChanged,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    int? value;
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeService().getLightThemeData(AppTheme.githubDark),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: StatefulBuilder(
                builder:
                    (context, setState) => Column(
                      children: [
                        for (final small in [false, true])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: AppDropdown<int>(
                              value: value,
                              hint: small ? const Text('All branches') : null,
                              width: small ? 220 : null,
                              isExpanded: true,
                              decoration:
                                  small
                                      ? null
                                      : AppDesign.inputDecoration(
                                        context,
                                        label: 'Branch',
                                        hint: 'Pick a branch',
                                      ),
                              items: [
                                for (var i = 0; i < count; i++)
                                  DropdownMenuItem(
                                    value: i,
                                    child: Text('Branch number $i'),
                                  ),
                              ],
                              onChanged: (v) {
                                setState(() => value = v);
                                onChanged(v);
                              },
                            ),
                          ),
                      ],
                    ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  for (final (name, size) in [
    ('desktop', const Size(900, 560)),
    ('phone', const Size(390, 780)),
  ]) {
    testWidgets('a long list can be searched on $name', (tester) async {
      int? picked;
      await pump(tester, size, 30, (v) => picked = v);
      expect(find.text('Pick a branch'), findsOneWidget);
      await tester.tap(find.byType(AppDropdown<int>).first);
      await tester.pumpAndSettle();
      await capturePreview(tester, 'app_dropdown_search_$name');
      await tester.enterText(find.byType(TextField), 'number 27');
      await tester.pumpAndSettle();
      expect(find.text('Branch number 2'), findsNothing);
      await tester.tap(find.text('Branch number 27'));
      await tester.pumpAndSettle();
      expect(picked, 27);
      expect(find.text('Branch number 27'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a short list has no search', (tester) async {
    int? picked;
    await pump(tester, const Size(900, 560), 3, (v) => picked = v);
    await tester.tap(find.byType(AppDropdown<int>).first);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Branch number 1').last);
    await tester.pumpAndSettle();
    expect(picked, 1);
  });

  testWidgets('hovering tints the whole box, and any part of it opens the menu', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const Size(900, 560), 3, (_) {});
    final boxes = find.byType(AppDropdown<int>);
    for (var i = 0; i < 2; i++) {
      final tint = find.descendant(of: boxes.at(i), matching: find.byType(AppTappable));
      expect(tester.getRect(tint), tester.getRect(boxes.at(i)));
      final data = tester.getSemantics(tint).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      await tester.tapAt(tester.getTopLeft(boxes.at(i)) + const Offset(4, 6));
      await tester.pumpAndSettle();
      expect(find.text('Branch number 1'), findsOneWidget);
      await tester.tapAt(const Offset(880, 540));
      await tester.pumpAndSettle();
    }
    // And from the keyboard.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Branch number 1'), findsOneWidget);
    semantics.dispose();
  });
}
