import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/ui/tutorial_service.dart';
import 'package:timetable_maker/widgets/common/tutorial_overlay.dart';

import '../helpers/layout_audit.dart';

void main() {
  tearDown(() {
    TutorialService().reset();
  });

  testWidgets(
    'Timetable editor tour keeps scrim steady during Next/Back transitions and renders every card inside the viewport including rightmost & full-height targets',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      late BuildContext screenContext;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              actions: [
                IconButton(
                  key: TutorialKeys.commandPalette,
                  onPressed: () {},
                  icon: const Icon(Icons.search),
                  tooltip: 'Search',
                ),
                TextButton(
                  key: TutorialKeys.campusSelector,
                  onPressed: () {},
                  child: const Text('Hyderabad'),
                ),
                IconButton(
                  key: TutorialKeys.toolsMenu,
                  onPressed: () {},
                  icon: const Icon(Icons.more_horiz),
                  tooltip: 'Editor menu',
                ),
              ],
            ),
            body: Builder(
              builder: (context) {
                screenContext = context;
                return Row(
                  children: [
                    SizedBox(
                      key: TutorialKeys.courseBrowser,
                      width: 360,
                      height: double.infinity,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: FilledButton(
                            key: TutorialKeys.generatorFab,
                            onPressed: () {},
                            child: const Text('Generate'),
                          ),
                        ),
                      ),
                    ),
                    const Expanded(child: SizedBox()),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      TutorialService().showEditorTutorial(screenContext, force: true);
      await tester.pumpAndSettle();

      final overlayState = tester.state<TutorialOverlayState>(
        find.byType(TutorialOverlay),
      );
      final screenRect = Offset.zero & const Size(1280, 800);

      final expectedTitles = [
        'Search anything (⌘K / Ctrl+K)',
        'Select campus',
        'Pick your courses',
        'Build your timetable',
        'Tools & more',
      ];

      for (var i = 0; i < expectedTitles.length; i++) {
        expect(find.text(expectedTitles[i]), findsOneWidget);
        expect(find.byKey(const ValueKey('tutorial-card')), findsOneWidget);

        final cardRect = tester.getRect(
          find.byKey(const ValueKey('tutorial-card')),
        );
        expect(
          screenRect.contains(cardRect.topLeft) &&
              screenRect.contains(cardRect.bottomRight),
          isTrue,
          reason:
              'Step "${expectedTitles[i]}" card $cardRect escaped screen $screenRect',
        );
        expectNoUnexpectedClipping(tester);

        if (i + 1 < expectedTitles.length) {
          await tester.tap(find.text('Next'));
          // Mid-transition: scrim must stay dimmed (no fade-out to black/0).
          await tester.pump(const Duration(milliseconds: 80));
          expect(overlayState.backdropOpacity, greaterThan(0.7));
          await tester.pumpAndSettle();
        }
      }

      // Stepping Back also keeps scrim continuous without fading out.
      await tester.tap(find.text('Back'));
      await tester.pump(const Duration(milliseconds: 80));
      expect(overlayState.backdropOpacity, greaterThan(0.7));
      await tester.pumpAndSettle();
      expect(find.text('Build your timetable'), findsOneWidget);
    },
  );

  testWidgets(
    'Rightmost tall panel target anchors explanation card cleanly to its left without going offscreen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final rightKey = GlobalKey();
      var skipped = false;
      var finished = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    key: rightKey,
                    width: 280,
                    height: double.infinity,
                    child: const ColoredBox(color: Colors.blueGrey),
                  ),
                ),
                TutorialOverlay(
                  steps: [
                    TutorialStep(
                      targetKey: rightKey,
                      title: 'Rightmost panel',
                      description: 'Details for the rightmost pane.',
                    ),
                  ],
                  onFinish: () => finished = true,
                  onSkip: () => skipped = true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final cardRect = tester.getRect(find.byKey(const ValueKey('tutorial-card')));
      final targetRect = tester.getRect(find.byKey(rightKey));
      final screenRect = Offset.zero & const Size(1280, 800);

      expect(screenRect.contains(cardRect.topLeft), isTrue);
      expect(screenRect.contains(cardRect.bottomRight), isTrue);
      expect(cardRect.right, lessThanOrEqualTo(targetRect.left));
      expectNoUnexpectedClipping(tester);

      // Escape dismisses via onSkip cleanly.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(skipped, isTrue);
      expect(finished, isFalse);
    },
  );

  testWidgets(
    'TutorialOverlay completes immediately under reduced motion',
    (tester) async {
      final keyA = GlobalKey();
      final keyB = GlobalKey();
      var finished = false;

      await tester.pumpWidget(
        MaterialApp(
          builder:
              (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              ),
          home: Scaffold(
            body: Stack(
              children: [
                Positioned(
                  left: 24,
                  top: 24,
                  child: SizedBox(key: keyA, width: 100, height: 40),
                ),
                Positioned(
                  right: 24,
                  bottom: 24,
                  child: SizedBox(key: keyB, width: 100, height: 40),
                ),
                TutorialOverlay(
                  steps: [
                    TutorialStep(
                      targetKey: keyA,
                      title: 'First step',
                      description: 'Step one',
                    ),
                    TutorialStep(
                      targetKey: keyB,
                      title: 'Second step',
                      description: 'Step two',
                    ),
                  ],
                  onFinish: () => finished = true,
                  onSkip: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('First step'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pump();
      expect(find.text('Second step'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pump();
      expect(finished, isTrue);
    },
  );
}
