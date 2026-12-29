import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/guide_screen.dart';
import 'package:timetable_maker/utils/guide_content.dart';

void main() {
  Future<void> pumpGuide(
    WidgetTester tester,
    double width, {
    String? anchor,
  }) async {
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: GuideScreen(initialAnchor: anchor),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('renders on a phone', (tester) async {
    await pumpGuide(tester, 390);
    expect(tester.takeException(), isNull);
    expect(find.text(guideSections.first.title), findsWidgets);
  });

  testWidgets('renders with the rail on a wide screen', (tester) async {
    await pumpGuide(tester, 1200);
    expect(tester.takeException(), isNull);
    expect(find.text(guideTopics.first.title), findsNWidgets(2));
  });

  testWidgets('every topic ends up on the page', (tester) async {
    await pumpGuide(tester, 1200);
    for (final topic in guideTopics) {
      expect(find.text(topic.lead), findsWidgets, reason: topic.anchor);
    }
  });

  testWidgets('leaving before the page has filled is safe', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: GuideScreen(initialAnchor: 'acad-drives')),
    );
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('search narrows to matching topics', (tester) async {
    await pumpGuide(tester, 1200);
    await tester.enterText(find.byType(TextField).first, 'amoled');
    await tester.pumpAndSettle();
    expect(find.text('1 topic for "amoled"'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search with no match offers a way out', (tester) async {
    await pumpGuide(tester, 1200);
    await tester.enterText(find.byType(TextField).first, 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text('Clear search'), findsOneWidget);
  });

  testWidgets('opens scrolled to a deep anchor', (tester) async {
    const anchor = 'acad-drives';
    final topic = guideTopicAt(anchor)!;
    await pumpGuide(tester, 1200, anchor: anchor);

    expect(tester.takeException(), isNull);
    expect(find.text(topic.lead), findsOneWidget);
  });

  Future<void> tapRailTopic(WidgetTester tester, GuideTopic topic) async {
    final tile = find.byKey(ValueKey('guide-rail-${topic.anchor}'));
    await tester.scrollUntilVisible(tile, 300, scrollable: find.descendant(
      of: find.byType(ListView), matching: find.byType(Scrollable),
    ).first);
    await tester.pumpAndSettle();
    await tester.tap(tile);
  }

  testWidgets('the rail scrolls the body to a far-off topic', (tester) async {
    await pumpGuide(tester, 1200);
    final topic = guideTopicAt('cgpa')!;
    final lead = find.text(topic.lead);
    expect(lead, findsOneWidget);
    expect(tester.getTopLeft(lead).dy, greaterThan(1400));

    await tapRailTopic(tester, topic);
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(lead).dy, lessThan(400));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the clicked rail topic stays selected while the body scrolls', (
    tester,
  ) async {
    await pumpGuide(tester, 1200);
    final topic = guideTopicAt('cgpa')!;

    await tapRailTopic(tester, topic);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));

    final tile = tester.widget<Container>(
      find.byKey(ValueKey('guide-rail-${topic.anchor}')),
    );
    final decoration = tile.decoration! as BoxDecoration;
    expect(decoration.color, isNot(Colors.transparent));

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('filtered phone chips still jump to matching sections', (tester) async {
    await pumpGuide(tester, 390);
    await tester.enterText(find.byType(TextField).first, 'checkpoint');
    await tester.pumpAndSettle();
    final section = guideSections[1];
    final chip = find.widgetWithText(ActionChip, section.title);
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text(section.title).last).dy, inInclusiveRange(0, 200));
  });

  testWidgets('a phone chip scrolls to its section', (tester) async {
    await pumpGuide(tester, 390);
    final section = guideSections[1];
    final chip = find.widgetWithText(ActionChip, section.title);
    await tester.tapAt(tester.getTopLeft(chip) + const Offset(20, 19));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(chip).dy, lessThan(0));
    expect(
      tester.getTopLeft(find.text(section.title).last).dy,
      inInclusiveRange(0, 200),
    );
  });
}
