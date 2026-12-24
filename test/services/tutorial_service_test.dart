import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/ui/tutorial_service.dart';

/// The sidebar step's target is full height and at the window's origin, where
/// tutorial_coach_mark threw the card off screen and drew no backdrop.
void main() {
  testWidgets('sidebar tour card lands inside the viewport', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late BuildContext screenContext;
    await tester.pumpWidget(RepaintBoundary(
      child: MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.white,
          body: Builder(builder: (context) {
            screenContext = context;
            return Row(
              children: [
                // Stands in for AppSidebar: full height, fixed width, and — the
                // part that matters — flush against the window origin.
                SizedBox(
                  key: TutorialKeys.sidebarNav,
                  width: 280,
                  height: double.infinity,
                  child: const ColoredBox(color: Colors.grey),
                ),
                const Expanded(child: SizedBox()),
              ],
            );
          }),
        ),
      ),
    ));

    TutorialService().showTimetableListTutorial(screenContext, force: true);
    // Stepped by hand: the overlay goes in on a timer after the frame.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final title = find.text('Everything lives here');
    expect(title, findsOneWidget);

    final card = tester.getRect(title);
    final screen = tester.getRect(find.byType(MaterialApp));
    expect(screen.contains(card.topLeft), isTrue,
        reason: 'card top-left $card is outside the screen $screen');
    expect(screen.contains(card.bottomRight), isTrue,
        reason: 'card bottom-right $card is outside the screen $screen');
    // Beside the spotlighted sidebar, not on top of it.
    expect(card.left, greaterThanOrEqualTo(280));

    // The backdrop must dim even for a target at Offset.zero.
    await tester.runAsync(() async {
      final boundary = tester.firstRenderObject<RenderRepaintBoundary>(
        find.byType(RepaintBoundary),
      );
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      // A point far from both the spotlight and the card: white page unless the
      // shadow is painted over it.
      const x = 1100, y = 700;
      final offset = (y * image.width + x) * 4;
      final red = data!.getUint8(offset);
      expect(red, lessThan(128),
          reason: 'backdrop at ($x, $y) is not dimmed (red=$red)');
    });
  });
}
