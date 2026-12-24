import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/common/app_tab_bar.dart';

import '../helpers/layout_audit.dart';
import '../helpers/preview_harness.dart';

void main() {
  setUpAll(loadPreviewFont);

  Future<void> pump(WidgetTester tester, Size size, int length, Widget child) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          theme: ThemeService().getLightThemeData(AppTheme.githubDark),
          home: DefaultTabController(
            length: length,
            child: Scaffold(body: Column(children: [child])),
          ),
        ),
      ),
    );
  }

  testWidgets('three tabs fit a small phone', (tester) async {
    await pump(
      tester,
      const Size(360, 200),
      3,
      const AppTabBar(
        tabs: [
          Tab(text: 'This semester'),
          Tab(text: 'Next semester'),
          Tab(text: 'Retakes'),
        ],
      ),
    );
    expectNoUnexpectedClipping(tester);
    for (final label in ['This semester', 'Next semester']) {
      final text = tester.renderObject<RenderBox>(find.text(label));
      expect(
        text.size.width,
        greaterThanOrEqualTo(text.getMaxIntrinsicWidth(double.infinity) - .5),
        reason: label,
      );
    }
  });

  testWidgets('semesters keep Add beside them, however many there are', (
    tester,
  ) async {
    for (final count in [3, 24]) {
      await pump(
        tester,
        const Size(1000, 200),
        count,
        Row(
          children: [
            Flexible(
              child: AppTabBar(
                key: ValueKey(count),
                scrollable: true,
                tabs: [
                  for (var i = 0; i < count; i++) Tab(text: 'Sem $i   8.1'),
                ],
              ),
            ),
            TextButton(onPressed: () {}, child: const Text('Add')),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final add = tester.getRect(find.text('Add'));
      expect(add.right, lessThan(1000));
      if (count == 3) {
        expect(add.left, lessThan(500));
        await capturePreview(tester, 'app_tab_bar_semesters');
      }
    }
  });
}
