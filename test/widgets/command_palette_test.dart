import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/widgets/command_palette.dart';

import '../helpers/layout_audit.dart';

void main() {
  tearDown(() {
    CommandPaletteActions.resetForTest();
    CoursesMasterService().resetForTest();
  });
  for (final size in [const Size(1200, 800), const Size(390, 844)]) {
    testWidgets('command palette is usable at ${size.width}', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      var selections = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => CommandPalette.show(
                    context,
                    onNavigate: (_) {},
                    currentScreen: null,
                    contextEntries: [
                      CommandPaletteEntry(
                        label: 'Unique Test Action',
                        subtitle: 'A context command used by this test',
                        icon: Icons.bolt_rounded,
                        category: CommandCategory.context,
                        onSelect: () => selections++,
                      ),
                    ],
                  ),
                  child: const Text('Open palette'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open palette'));
      await tester.pumpAndSettle();
      expect(find.text('Search Tabulr'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('command-palette-surface')),
        findsOneWidget,
      );
      expect(find.text('Ctrl K'), findsOneWidget);
      expect(find.text('Unique Test Action'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'unique test');
      await tester.pumpAndSettle();
      expect(find.text('Unique Test Action'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(selections, 1);
      expect(
        find.byKey(const ValueKey('command-palette-surface')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('empty search explains how to recover', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CommandPalette(onNavigate: (_) {}, currentScreen: null),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'zzzz-no-command');
    await tester.pumpAndSettle();

    expect(find.text('Nothing matches "zzzz-no-command"'), findsOneWidget);
    expect(find.byTooltip('Clear search'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'supports guide keywords, mode prefixes, saved plans, cached courses, and persisted recents',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      CommandPaletteActions.resetForTest();

      var openedPlan = '';
      CommandPaletteActions.setSavedTimetables([
        SavedTimetablePaletteItem(
          id: 'tt-fall',
          name: 'Morning Ideal',
          subtitle: 'Hyderabad · 5 courses',
          onOpen: (_) => openedPlan = 'Morning Ideal',
        ),
      ]);
      CoursesMasterService().seedForTest([
        CourseMasterEntry(
          courseCode: 'CS F320',
          title: 'Foundations of Data Science',
          credits: 3,
          type: 'Normal',
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CommandPalette(onNavigate: (_) {}, currentScreen: null),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expectNoUnexpectedClipping(tester);

      // Guide keyword match ("unoffered" only appears in Course catalog keywords).
      await tester.enterText(find.byType(TextField), '? unoffered');
      await tester.pumpAndSettle();
      expect(find.text('Course catalog'), findsOneWidget);
      // Scope '?' filters out action commands such as Dark Mode.
      expect(find.text('Dark Mode'), findsNothing);

      // Mode prefix '>' scopes to actions only.
      await tester.enterText(find.byType(TextField), '> dark');
      await tester.pumpAndSettle();
      expect(find.text('Dark Mode'), findsOneWidget);
      expect(find.text('Course catalog'), findsNothing);

      // '@' surfaces cached courses with spacing-insensitive matching & saved plans.
      await tester.enterText(find.byType(TextField), '@csf320');
      await tester.pumpAndSettle();
      expect(find.text('CS F320 — Foundations of Data Science'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '@morning ideal');
      await tester.pumpAndSettle();
      expect(find.text('Open Morning Ideal'), findsOneWidget);
      await tester.tap(find.text('Open Morning Ideal'));
      await tester.pumpAndSettle();
      expect(openedPlan, 'Morning Ideal');

      // Recent selection was recorded and persists in SharedPreferences.
      expect(
        CommandPaletteActions.recentLabels,
        contains('Open Morning Ideal'),
      );
    },
  );
}
