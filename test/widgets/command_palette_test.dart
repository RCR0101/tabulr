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
import 'package:timetable_maker/screens/acad_drives_screen.dart';
import 'package:timetable_maker/widgets/app_tools.dart';
import 'package:timetable_maker/widgets/command_palette.dart';

import 'package:timetable_maker/models/course.dart';
import '../helpers/test_data.dart';
import '../helpers/layout_audit.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

void main() {
  tearDown(() {
    CommandPaletteActions.resetForTest();
    CoursesMasterService().resetForTest();
  });
  testWidgets('a viewed course appears without having to search again', (t) async {
    SharedPreferences.setMockInitialValues({});
    CoursesMasterService().seedForTest([
      CourseMasterEntry(courseCode:'CS F211',title:'Data Structures',credits:4,type:'Normal'),
    ]);
    await CommandPaletteActions.openedCourse('CS F211');
    await t.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(
      body: TextButton(onPressed: () => CommandPalette.show(context,
        onNavigate: (_) {}, currentScreen:null), child: const Text('Open')),
    ))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    expect(find.textContaining('RECENTLY VIEWED COURSES'), findsOneWidget);
    expect(find.text('CS F211 · Data Structures'), findsOneWidget);
  });

  testWidgets('a pinned tool survives closing the palette and can be unpinned', (t) async {
    SharedPreferences.setMockInitialValues({});
    CoursesMasterService().seedForTest([]);
    await t.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(
      body: TextButton(onPressed: () => CommandPalette.show(context, onNavigate: (_) {}, currentScreen:null),
          child: const Text('Open')),
    ))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField),'Service status');
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Pin Service status'));
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    CommandPaletteActions.resetForTest();
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Unpin Service status'), findsOneWidget);
    await t.tap(find.byTooltip('Unpin Service status'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Pin Service status'), findsOneWidget);
    await t.tap(find.byTooltip('Keyboard shortcuts'));
    await t.pumpAndSettle();
    expect(find.text('Also open with / outside text fields'), findsOneWidget);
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
            builder:
                (context) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed:
                          () => CommandPalette.show(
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
      expect(
        find.text('Ctrl+K'),
        size.width < 600 ? findsNothing : findsOneWidget,
      );
      expect(find.text('Unique Test Action'), findsOneWidget);

      if (size.width < 600) {
        await tester.tap(find.byTooltip('Search scope'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Plans & Courses').last);
        await tester.pumpAndSettle();
        expect(find.text('Lookup'), findsOneWidget);
        await tester.tap(find.byTooltip('Search scope'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('All').last);
        await tester.pumpAndSettle();
      }

      final origin = tester.getTopLeft(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'unique test');
      await tester.pumpAndSettle();
      expect(find.text('Unique Test Action'), findsOneWidget);
      expect(tester.getTopLeft(find.byType(TextField)), origin);
      expect(
        tester
            .getSize(find.byKey(const ValueKey('command-palette-surface')))
            .height,
        lessThan(410),
      );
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

  testWidgets(
    'past papers go through the page, so the editor can close first',
    (tester) async {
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
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder:
                (context) => TextButton(
                  onPressed:
                      () => CommandPalette.show(
                        context,
                        onNavigate: went.add,
                        currentScreen: null,
                      ),
                  child: const Text('go'),
                ),
          ),
        ),
      );
      for (final query in ['dsa pyq', 'pyq dsa', 'notes dsa', 'csf211 notes']) {
        final notes = query.contains('notes');
        await tester.tap(find.text('go'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), query);
        await tester.pumpAndSettle();
        expect(find.text(notes ? 'Notes and resources · CS F211' : 'Past papers: CS F211'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(went.single, DrawerScreen.acadDrives);
        expect(AcadDrivesScreen.requestedCourse.value, (
          code: 'CS F211',
          papers: !notes,
        ));
        AcadDrivesScreen.requestedCourse.value = null;
        went.clear();
      }
    },
  );

  test(
    'CommandPaletteActions registers and clears AppTool context entries',
    () {
      CommandPaletteActions.registerTool(
        AppTool.electives,
        () => [
          CommandPaletteEntry(
            label: 'Show Humanities Electives (HUEL)',
            icon: Icons.library_books_outlined,
            category: CommandCategory.context,
            onSelect: () {},
          ),
        ],
      );
      expect(
        CommandPaletteActions.entriesForTool(
          AppTool.electives,
        ).map((e) => e.label),
        ['Show Humanities Electives (HUEL)'],
      );
      CommandPaletteActions.unregisterTool(AppTool.electives);
      expect(CommandPaletteActions.entriesForTool(AppTool.electives), isEmpty);
    },
  );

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
      expect(
        find.text('CS F320 · Foundations of Data Science'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), '@morning ideal');
      await tester.pumpAndSettle();
      expect(find.text('Open Morning Ideal'), findsOneWidget);
      await tester.tap(find.text('Open Morning Ideal'));
      await tester.pumpAndSettle();
      expect(openedPlan, 'Morning Ideal');

      // Recent selection was recorded and persists in SharedPreferences.
      expect(CommandPaletteActions.recentIds, contains('plan/tt-fall'));
    },
  );

  testWidgets(
    'recent plans keep their scope and same-name plans remain distinct',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      var opened = '';
      CommandPaletteActions.setSavedTimetables([
        for (final id in ['first', 'second'])
          SavedTimetablePaletteItem(
            id: id,
            name: 'Morning',
            subtitle: id,
            onOpen: (_) => opened = id,
          ),
      ]);
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder:
                (context) => TextButton(
                  onPressed:
                      () => CommandPalette.show(
                        context,
                        onNavigate: (_) {},
                        currentScreen: null,
                      ),
                  child: const Text('Search'),
                ),
          ),
        ),
      );
      for (final id in ['second', 'first']) {
        await t.tap(find.text('Search'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField), '@morning');
        await t.pumpAndSettle();
        expect(find.text('Open Morning'), findsNWidgets(2));
        await t.tap(find.text(id));
        await t.pumpAndSettle();
        expect(opened, id);
      }
    },
  );

  testWidgets('LICS finds Logic in Computer Science', (t) async {
    CoursesMasterService().seedForTest([
      CourseMasterEntry(
        courseCode: 'CS F214',
        title: 'Logic in Computer Science',
        credits: 3,
        type: 'Normal',
      ),
    ]);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommandPalette(onNavigate: (_) {}, currentScreen: null),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'lics');
    await t.pumpAndSettle();
    expect(find.text('CS F214 · Logic in Computer Science'), findsOneWidget);
  });

  for (final width in [320.0, 390.0, 1200.0]) {
    testWidgets('review section, availability and exam commands at $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 760);
      if (width == 320) {
        t.platformDispatcher.textScaleFactorTestValue = 1.45;
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      if (width < 600) t.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(t.view.reset);
      final plan = makeTimetable(
        courses: [
          makeCourse(
            courseCode: 'CS F212',
            courseTitle: 'Database Systems',
            sections: [
              makeSection(
                sectionId: 'P1',
                type: SectionType.P,
                days: [DayOfWeek.Th],
                hours: [7, 8],
              ),
            ],
          ),
        ],
      );
      RepairTarget? selected;
      WeekHour? hour;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder:
                (context) => TextButton(
                  onPressed:
                      () => CommandPalette.show(
                        context,
                        onNavigate: (_) {},
                        currentScreen: null,
                        activePlan: plan,
                        onRepair: (target, _) => selected = target,
                        onFreeHour: (at) => hour = at,
                      ),
                  child: const Text('Search'),
                ),
          ),
        ),
      );
      await t.tap(find.text('Search'));
      await t.pumpAndSettle();
      for (final (q, label) in [
        ('free thu 2pm', 'CS F212 P1 · Thursday 2PM'),
        ('free tue 2', 'Free · Tuesday 2PM'),
        ('thu at 2pm', 'CS F212 P1 · Thursday 2PM'),
        ('my 8ams', '0 weekly 8 AM starts · Test'),
        ('next exam', 'No upcoming exam listed'),
        ('dbms p1 full', 'Replace CS F212 P1'),
      ]) {
        await t.enterText(find.byType(TextField), q);
        await t.pumpAndSettle();
        expect(find.text(label), findsOneWidget);
        expect(t.takeException(), isNull);
      }
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(selected, (code: 'CS F212', id: 'P1'));
      expect(plan.selectedSections.single.sectionId, 'P1');

      // A free hour opens what fits it, not the week's figures.
      for (final (q, at) in [('free tue 3pm', (DayOfWeek.T, 8)), ('free wed', (DayOfWeek.W, 1))]) {
        await t.tap(find.text('Search'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField), q);
        await t.pumpAndSettle();
        expect(find.textContaining('See classes that fit'), findsOneWidget);
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(hour, at);
      }
    });
  }

  group('scrolling', () {
    Future<void> pumpMany(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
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
        ),
      );
      await tester.pumpAndSettle();
    }

    ScrollPosition position(WidgetTester tester) =>
        tester
            .state<ScrollableState>(
              find.descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              ),
            )
            .position;

    testWidgets('the list is the same length scrolled down and back up', (
      tester,
    ) async {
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
      expect(
        list.contains(row.topLeft) && list.contains(row.bottomRight),
        isTrue,
      );
    });

    testWidgets('rows passing under a still cursor are not selected', (
      tester,
    ) async {
      await pumpMany(tester);
      bool selected(String label) =>
          tester
              .getSemantics(find.text(label))
              .getSemanticsData()
              .flagsCollection
              .isSelected
              .toBoolOrNull() ??
          false;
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
