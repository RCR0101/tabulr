import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/widgets/timetable_generator_widget.dart';
import 'package:timetable_maker/widgets/generator/constraint_controls.dart';
import '../helpers/test_data.dart';

final _courses = [
  makeCourse(courseCode: 'CS F111', courseTitle: 'Computer Programming'),
  makeCourse(courseCode: 'MATH F111', courseTitle: 'Mathematics I'),
  makeCourse(
    courseCode: 'PHY F111',
    courseTitle: 'Mechanics Oscillations and Waves',
    sections: [makeSection(sectionId: 'L1', days: [DayOfWeek.T], hours: [3])],
  ),
];

Widget _host({List<Course>? courses}) => MaterialApp(
      home: Scaffold(
        body: TimetableGeneratorWidget(
          availableCourses: courses ?? _courses,
          onTimetableSelected: (_) {},
        ),
      ),
    );

/// Types into the first course search field and taps the suggestion.
Future<void> _searchAndPick(WidgetTester tester, String query,
    {bool optional = false}) async {
  final kind = find.widgetWithText(ChoiceChip, optional ? 'Optional' : 'Must take');
  await tester.ensureVisible(kind);
  await tester.tap(kind);
  await tester.pumpAndSettle();
  final field = find.byType(TextField);
  await tester.enterText(field, query);
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
  // In the list under the field, not the course's own row behind it.
  await tester.tap(find.widgetWithText(ListTile, query).first);
  await tester.pumpAndSettle();
}

void main() {
  // Wide enough for the desktop layout, with both panels visible.
  late final TestWidgetsFlutterBinding binding =
      TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(2400, 2000)
      ..devicePixelRatio = 1.0;
  });

  tearDown(() {
    binding.platformDispatcher.views.first
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
  });

  group('course selection', () {
    testWidgets('one search, with an explicit destination', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await _searchAndPick(tester, 'CS F111', optional: true);
      expect(find.text('Optional (1)'), findsOneWidget);
      expect(find.text('Must take (0)'), findsOneWidget);
      await tester.tap(find.text('Options'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a required course'), findsOneWidget);
      expect(find.textContaining('1 optional ·'), findsOneWidget);
    });

    testWidgets('starts with both course lists empty', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();

      expect(find.text('No courses yet'), findsOneWidget);
      expect(find.text('No optional courses yet'), findsOneWidget);
    });

    testWidgets('picking a course from search adds it to mandatory',
        (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();

      await _searchAndPick(tester, 'CS F111');

      expect(find.text('No courses yet'), findsNothing);
      expect(find.text('CS F111'), findsWidgets);
    });

    testWidgets('picking a course empties the search and wakes the instructor '
        'choices', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      expect(find.text('Choose courses first'), findsNWidgets(2));

      await _searchAndPick(tester, 'CS F111');

      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, isEmpty);
      expect(find.text('Choose courses first'), findsNothing);
    });

    testWidgets('starts from the open timetable in one tap', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: TimetableGeneratorWidget(
            availableCourses: _courses,
            currentCourses: const {'CS F111', 'PHY F111', 'GONE F999'},
            onTimetableSelected: (_) {},
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Use my timetable's courses (2)"));
      await tester.pumpAndSettle();
      expect(find.text('CS F111'), findsOneWidget);
      expect(find.text('PHY F111'), findsOneWidget);
      expect(find.textContaining('Use my timetable'), findsNothing);
    });

    testWidgets('credits in the header track the selection', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();

      expect(find.text('0.0 units').first,
          findsOneWidget);

      await _searchAndPick(tester, 'CS F111');

      expect(find.text('4.0 units').first,
          findsOneWidget);
    });

    testWidgets('a course can change lists, and be removed', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      await _searchAndPick(tester, 'CS F111');
      await tester.tap(find.text('Make optional'));
      await tester.pumpAndSettle();
      expect(find.text('Optional (1)'), findsOneWidget);
      expect(find.text('Must take (0)'), findsOneWidget);
      await tester.tap(find.text('Make must take'));
      await tester.pumpAndSettle();
      expect(find.text('Must take (1)'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove CS F111'));
      await tester.pumpAndSettle();
      expect(find.text('No courses yet'), findsOneWidget);
    });

    testWidgets('a course already mandatory is not added again as optional',
        (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();

      await _searchAndPick(tester, 'CS F111');
      await _searchAndPick(tester, 'CS F111', optional: true);

      expect(find.text('No optional courses yet'), findsOneWidget);
    });
  });

  group('constraints', () {
    bool isOn(WidgetTester tester, String label) =>
        tester.widget<FilterChip>(find.widgetWithText(FilterChip, label)).selected;

    testWidgets('a wish is switched on and off', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      const label = 'No back-to-back classes';
      expect(isOn(tester, label), isFalse);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(isOn(tester, label), isTrue);
    });

    testWidgets('asking for lunch offers to require it', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      expect(find.text('Must have this'), findsNothing);
      await tester.tap(find.text('Lunch free, 12 to 2 PM'));
      await tester.pumpAndSettle();
      expect(find.text('Must have this'), findsOneWidget);
      await tester.tap(find.text('Lunch free, 12 to 2 PM'));
      await tester.pumpAndSettle();
      expect(find.text('Must have this'), findsNothing);
    });

    testWidgets('free days are numbered in the order they are wanted', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fri'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mon'));
      await tester.pumpAndSettle();
      expect(find.text('1. Fri'), findsOneWidget);
      expect(find.text('2. Mon'), findsOneWidget);
      await tester.tap(find.text('1. Fri'));
      await tester.pumpAndSettle();
      expect(isOn(tester, 'Mon'), isTrue);
      expect(isOn(tester, 'Fri'), isFalse);
    });

    testWidgets('the class hours start with no bound, and can be required', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      await _searchAndPick(tester, 'CS F111');
      expect(find.text('Must have this'), findsNothing);
      await tester.tap(find.text('8 AM'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('10 AM').last);
      await tester.pumpAndSettle();
      expect(find.text('Must have this'), findsOneWidget);
      expect(find.textContaining('Class times'), findsOneWidget, reason: 'said beside the button too');
    });
  });

  testWidgets('Set up is as it was left after a look at Options', (tester) async {
    tester.view.physicalSize = const Size(1200, 700);
    await tester.pumpWidget(_host());
    await tester.pumpAndSettle();
    final form = find.byKey(const PageStorageKey('generator-form'));
    await tester.drag(form, const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.tap(find.text('What matters most'));
    await tester.pumpAndSettle();
    await tester.drag(form, const Offset(0, -300));
    await tester.pumpAndSettle();
    for (final tab in ['Options', 'Set up']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.text('Normal'), findsWidgets, reason: 'still unfolded');
  });

  group('optional target selector', () {
    testWidgets('is hidden until there are two optionals', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      expect(find.textContaining('Include:'), findsNothing);

      await _searchAndPick(tester, 'CS F111', optional: true);
      expect(find.textContaining('Include:'), findsNothing);

      await _searchAndPick(tester, 'MATH F111', optional: true);
      expect(find.text('Include: as many as fit'), findsOneWidget);
    });

    testWidgets('stepping down narrows the target', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      await _searchAndPick(tester, 'CS F111', optional: true);
      await _searchAndPick(tester, 'MATH F111', optional: true);

      await tester.tap(find.byIcon(Icons.remove_circle_outline).first);
      await tester.pumpAndSettle();

      expect(find.text('Include: any 1 of 2'), findsOneWidget);
    });

    testWidgets('stepping back up returns to as-many-as-fit', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      await _searchAndPick(tester, 'CS F111', optional: true);
      await _searchAndPick(tester, 'MATH F111', optional: true);

      await tester.tap(find.byIcon(Icons.remove_circle_outline).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add_circle_outline).first);
      await tester.pumpAndSettle();

      expect(find.text('Include: as many as fit'), findsOneWidget);
    });
  });

  group('refine chips', () {
    /// Picks a mandatory course and generates, so the refine row exists.
    Future<void> generate(WidgetTester tester) async {
      await tester.enterText(find.byType(TextField).first, 'CS F111');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CS F111').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generate Timetables'));
      await tester.pumpAndSettle();
    }

    Future<void> to(WidgetTester tester, String tab) async {
      await tester.tap(find.textContaining(RegExp('^$tab')).first);
      await tester.pumpAndSettle();
    }

    /// Read on the other tab, then back.
    Future<int> currentMaxHours(WidgetTester tester) async {
      await to(tester, 'Set up');
      final row = find.ancestor(of: find.text('Most hours in a day'), matching: find.byType(ConstraintRow));
      final hours = int.parse(tester.widget<NumberStepper>(find.descendant(of: row, matching: find.byType(NumberStepper))).label);
      await to(tester, 'Options');
      return hours;
    }

    testWidgets('a chip reads as off until it is tapped', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      await generate(tester);

      expect(find.text('Less packed'), findsOneWidget);
      expect(find.text('Less packed, on'), findsNothing);
    });

    testWidgets('tapping applies the change and marks the chip on',
        (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      await generate(tester);
      final before = await currentMaxHours(tester);

      await tester.tap(find.text('Less packed'));
      await tester.pumpAndSettle();

      expect(find.text('Less packed, on'), findsOneWidget);
      expect(await currentMaxHours(tester), before - 1);
    });

    testWidgets('tapping again reverses the change and clears the chip',
        (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      await generate(tester);
      final before = await currentMaxHours(tester);

      await tester.tap(find.text('Less packed'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Less packed, on'));
      await tester.pumpAndSettle();

      expect(await currentMaxHours(tester), before,
          reason: 'the second tap must restore the original value');
      expect(find.text('Less packed'), findsOneWidget);
      expect(find.text('Less packed, on'), findsNothing);
    });

    testWidgets('editing the same setting by hand releases the chip',
        (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      await generate(tester);

      await tester.tap(find.text('Less packed'));
      await tester.pumpAndSettle();
      expect(find.text('Less packed, on'), findsOneWidget);

      // Change max hours/day directly; the chip no longer set this value, so
      // it must stop claiming it did.
      await to(tester, 'Set up');
      await tester.tap(find.byTooltip('More').last);
      await tester.pumpAndSettle();
      await to(tester, 'Options');

      expect(find.text('Less packed, on'), findsNothing);
      expect(find.text('Less packed'), findsOneWidget);
    });
  });

  group('results panel', () {
    testWidgets('shows the empty state before generating', (tester) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Options'));
      await tester.pumpAndSettle();
      expect(find.text('No timetables generated yet'), findsOneWidget);
      expect(
        find.text('Select courses and click Generate to see results'),
        findsOneWidget,
      );
    });
  });
}
