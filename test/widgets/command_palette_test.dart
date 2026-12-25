import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/widgets/app_destinations.dart';
import 'package:timetable_maker/widgets/app_tools.dart';
import 'package:timetable_maker/widgets/command_palette.dart';

import '../helpers/layout_audit.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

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
      expect(find.text('Ctrl+K'), findsOneWidget);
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

  testWidgets('searches Academic FAQs, campuses, and BITS course acronyms', (
    tester,
  ) async {
    CoursesMasterService().seedForTest([
      CourseMasterEntry(
        courseCode: 'CS F211',
        title: 'Data Structures and Algorithms',
        credits: 4,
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

    // Acronym search finds CS F211 via "dsa" plus quick sub-actions.
    await tester.enterText(find.byType(TextField), 'dsa');
    await tester.pumpAndSettle();
    expect(
      find.text('CS F211 · Data Structures and Algorithms'),
      findsOneWidget,
    );
    // Acad Drives is for signed-in students, so a guest isn't offered it.
    expect(find.text('Past papers: CS F211'), findsNothing);

    // Campus switching action.
    await tester.enterText(find.byType(TextField), '> pilani');
    await tester.pumpAndSettle();
    expect(find.text('Campus: Pilani'), findsOneWidget);

    // FAQ search under '?' scope.
    await tester.enterText(find.byType(TextField), '? how many electives');
    await tester.pumpAndSettle();
    expect(find.text('How many electives do I need?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('past papers go through the page, so the editor can close first', (tester) async {
    CoursesMasterService().seedForTest([
      CourseMasterEntry(
        courseCode: 'CS F211',
        title: 'Data Structures and Algorithms',
        credits: 4,
        type: 'Normal',
      ),
    ]);
    final auth = _Auth();
    when(() => auth.currentUser).thenReturn(_User());
    AuthService().authForTest = auth;
    addTearDown(() => AuthService().authForTest = null);
    final went = <DrawerScreen>[];
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => CommandPalette.show(context, onNavigate: went.add, currentScreen: null),
          child: const Text('go'),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    // Multi-word intent query ("dsa pyq") narrows to past papers.
    await tester.enterText(find.byType(TextField), 'dsa pyq');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Past papers: CS F211'));
    await tester.pumpAndSettle();
    expect(went, [DrawerScreen.acadDrives]);
  });

  test('CommandPaletteActions registers and clears AppTool context entries', () {
    CommandPaletteActions.registerTool(AppTool.electives, () => [
      CommandPaletteEntry(
        label: 'Show Humanities Electives (HUEL)',
        icon: Icons.library_books_outlined,
        category: CommandCategory.context,
        onSelect: () {},
      ),
    ]);
    expect(
      CommandPaletteActions.entriesForTool(AppTool.electives).map((e) => e.label),
      ['Show Humanities Electives (HUEL)'],
    );
    CommandPaletteActions.unregisterTool(AppTool.electives);
    expect(CommandPaletteActions.entriesForTool(AppTool.electives), isEmpty);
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
      expect(find.text('Dark mode'), findsNothing);

      // Mode prefix '>' scopes to actions only.
      await tester.enterText(find.byType(TextField), '> dark');
      await tester.pumpAndSettle();
      expect(find.text('Dark mode'), findsOneWidget);
      expect(find.text('Course catalog'), findsNothing);

      // '@' surfaces cached courses with spacing-insensitive matching & saved plans.
      await tester.enterText(find.byType(TextField), '@csf320');
      await tester.pumpAndSettle();
      expect(find.text('CS F320 · Foundations of Data Science'), findsOneWidget);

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

  group('scrolling', () {
    Future<void> pumpMany(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: CommandPalette(
            onNavigate: (_) {},
            currentScreen: null,
            contextEntries: [
              for (var i = 0; i < 40; i++)
                CommandPaletteEntry(
                  label: 'Entry $i',
                  subtitle: 'Number $i',
                  icon: Icons.circle,
                  category: CommandCategory.context,
                  onSelect: () {},
                ),
            ],
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    ScrollPosition position(WidgetTester tester) => tester
        .state<ScrollableState>(find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ))
        .position;

    testWidgets('the list is the same length scrolled down and back up', (tester) async {
      await pumpMany(tester);
      final extent = position(tester).maxScrollExtent;
      final first = tester.getRect(find.text('Entry 1'));
      for (final dy in [-900.0, -900.0, 700.0, 400.0, 900.0]) {
        await tester.drag(find.byType(ListView), Offset(0, dy));
        await tester.pumpAndSettle();
        expect(position(tester).maxScrollExtent, extent);
      }
      expect(tester.getRect(find.text('Entry 1')), first);
      expect(tester.takeException(), isNull);
    });

    testWidgets('arrow keys keep the selected row in view', (tester) async {
      await pumpMany(tester);
      for (final key in [
        for (var i = 0; i < 25; i++) LogicalKeyboardKey.arrowDown,
        for (var i = 0; i < 20; i++) LogicalKeyboardKey.arrowUp,
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }
      final list = tester.getRect(find.byType(ListView));
      final row = tester.getRect(find.text('Entry 5'));
      expect(list.contains(row.topLeft) && list.contains(row.bottomRight), isTrue);
    });

    testWidgets('rows passing under a still cursor are not selected', (tester) async {
      await pumpMany(tester);
      bool selected(String label) => tester
          .getSemantics(find.text(label))
          .getSemanticsData()
          .flagsCollection
          .isSelected
          .toBoolOrNull() ?? false;
      final semantics = tester.ensureSemantics();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('Entry 2')));
      await tester.pumpAndSettle();
      expect(selected('Entry 2'), isTrue);
      position(tester).jumpTo(62);
      await tester.pumpAndSettle();
      expect(selected('Entry 2'), isTrue);
      expect(selected('Entry 3'), isFalse);
      semantics.dispose();
    });
  });
}
