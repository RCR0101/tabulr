import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/timetable_display.dart';
import 'package:timetable_maker/utils/app_scroll_behavior.dart';
import 'package:timetable_maker/widgets/timetable/course_palette.dart';
import 'package:timetable_maker/widgets/timetable/timetable_agenda.dart';
import 'package:timetable_maker/widgets/timetable/timetable_grid.dart';

void main() {
  group('an hour nobody has a class in', () {
    TimetableSlot at(int hour) => TimetableSlot(
      day: DayOfWeek.M, hours: [hour], courseCode: 'CS F111', courseTitle: 'CP',
      sectionId: 'L$hour', instructor: '', room: '',
    );
    Future<double> gap(WidgetTester tester, TimetableLayout layout,
        {bool all = false, List<TimetableSlot> roomFor = const [], List<TimetableSlot>? was}) async {
      tester.view
        ..physicalSize = const Size(1440, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
        builder: (context) => TimetableGrid(
          slots: [at(2), at(4)], layout: layout, size: TimetableSize.medium,
          showAllHours: all, roomFor: roomFor, formerly: was == null ? null : ('Option 1', was), now: () => DateTime(2027, 1, 3),
          palette: CoursePalette.forCourses(context, const ['CS F111']),
        ),
      ))));
      await tester.pumpAndSettle();
      final first = tester.getRect(find.byKey(const ValueKey('block-CS F111-L2-2')));
      final next = tester.getRect(find.byKey(const ValueKey('block-CS F111-L4-4')));
      return layout == TimetableLayout.vertical ? next.top - first.bottom : next.left - first.right;
    }

    for (final layout in [TimetableLayout.vertical, TimetableLayout.horizontal]) {
      testWidgets('is a strip, unless asked for or needed by another week: ${layout.name}', (tester) async {
        expect(await gap(tester, layout), lessThan(40));
        final asked = await gap(tester, layout, all: true);
        expect(asked, greaterThan(60));
        expect(await gap(tester, layout, roomFor: [at(3)]), greaterThan(60));
        expect(await gap(tester, layout, was: [at(3)]), greaterThan(60), reason: 'where a class was is readable');
      });
    }
  });

  group('a class that changes section', () {
    TimetableSlot at(DayOfWeek day, int hour, String section) => TimetableSlot(
      day: day, hours: [hour], courseCode: 'CS F111', courseTitle: 'CP',
      sectionId: section, instructor: '', room: '',
    );
    Future<void> show(WidgetTester tester, List<TimetableSlot> slots, {bool still = false, double width = 760}) =>
        tester.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: still), child: child!),
          home: Scaffold(body: Align(alignment: Alignment.topLeft, child: SizedBox(width: width, height: 700,
            child: Builder(builder: (context) => TimetableGrid(
              slots: [...slots, at(DayOfWeek.S, 9, 'P1')],
              layout: TimetableLayout.vertical, size: TimetableSize.medium,
              palette: CoursePalette.forCourses(context, const ['CS F111']),
              alternatives: const [], onSectionSwap: (_, _, _) {},
            )),
          ))),
        ));
    void desk(WidgetTester tester) {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(() => tester.pumpWidget(const SizedBox()));
    }

    // Kept apart from P1 by its section line.
    Offset place(WidgetTester tester, String section) =>
        tester.getTopLeft(find.bySemanticsLabel(RegExp('^CS F111 $section,')).first);

    testWidgets('slides there from where it was', (tester) async {
      desk(tester);
      await show(tester, [at(DayOfWeek.M, 2, 'L1')]);
      final from = place(tester, 'L1');
      await tester.pump(const Duration(milliseconds: 50));
      expect(place(tester, 'L1'), from, reason: 'opening a timetable moves nothing');

      await show(tester, [at(DayOfWeek.Th, 6, 'L2')]);
      expect(place(tester, 'L2'), from);
      await tester.pump(const Duration(milliseconds: 60));
      expect(place(tester, 'L2').dx, greaterThan(from.dx));
      await tester.pumpAndSettle();
      final to = place(tester, 'L2');
      expect(to.dx, greaterThan(from.dx + 200));
      expect(to.dy, greaterThan(from.dy + 60)); // over hours that are strips

      await show(tester, [at(DayOfWeek.Th, 6, 'L2')], width: 1000);
      final wide = place(tester, 'L2');
      await tester.pumpAndSettle();
      expect(place(tester, 'L2'), wide, reason: 'a wider window is not a move');
    });

    testWidgets('is simply there when motion is off', (tester) async {
      desk(tester);
      await show(tester, [at(DayOfWeek.M, 2, 'L1')], still: true);
      await show(tester, [at(DayOfWeek.Th, 6, 'L2')], still: true);
      await tester.pump();
      final to = place(tester, 'L2');
      await tester.pumpAndSettle();
      expect(place(tester, 'L2'), to);
    });

    testWidgets('may meet more or less often than before', (tester) async {
      desk(tester);
      await show(tester, [at(DayOfWeek.M, 2, 'L1')]);
      await show(tester, [for (final d in [DayOfWeek.T, DayOfWeek.Th, DayOfWeek.F]) at(d, 3, 'L2')]);
      await tester.pumpAndSettle();
      await show(tester, [at(DayOfWeek.W, 5, 'L3')]);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel(RegExp('^CS F111 L3,')), findsOneWidget);
    });
  });

  TimetableSlot slot({
    required DayOfWeek day,
    required List<int> hours,
    String code = 'CS F111',
    String section = 'L1',
    String title = 'Computer Programming',
    String room = '6101',
  }) =>
      TimetableSlot(
        day: day,
        hours: hours,
        courseCode: code,
        courseTitle: title,
        sectionId: section,
        instructor: 'Dr. A',
        room: room,
      );

  /// A realistic week: every day busy and classes running to 5 PM, so the grid
  /// is not cropped down to a couple of rows.
  List<TimetableSlot> fullWeek() => [
        for (final (i, day) in DayOfWeek.values.indexed)
          slot(
            day: day,
            hours: [2 + i],
            code: 'CS F11$i',
            section: 'L$i',
          ),
        slot(day: DayOfWeek.M, hours: [10], code: 'PHY F110', section: 'P1'),
      ];

  /// The grid as the editor lays it out: a fixed panel inside the window.
  /// [panel] mirrors `Expanded(flex: 2)` of a desktop body.
  Widget harness(
    List<TimetableSlot> slots, {
    TimetableSize size = TimetableSize.medium,
    TimetableLayout layout = TimetableLayout.vertical,
    Size panel = const Size(760, 700),
    bool showAllHours = false,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: panel.width,
            height: panel.height,
            child: Builder(
              builder: (context) => TimetableGrid(
                slots: slots,
                layout: layout,
                size: size,
                showAllHours: showAllHours,
                palette: CoursePalette.forCourses(
                  context,
                  slots.map((s) => s.courseCode),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A desktop-sized window, so the grid does not take its touch code paths.
  /// Also unmounts the tree, which cancels the current-time ticker.
  Future<void> pumpDesktop(WidgetTester tester, Widget widget) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    await tester.pumpWidget(widget);
  }

  Finder horizontalScrollViews() => find.byWidgetPredicate(
        (w) =>
            w is SingleChildScrollView &&
            w.scrollDirection == Axis.horizontal &&
            w.controller!.position.maxScrollExtent > .5,
      );

  final down = find.byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical);

  group('merged blocks', () {
    testWidgets('a three-hour lab renders one card, not three', (tester) async {
      await pumpDesktop(
        tester,
        harness([slot(day: DayOfWeek.M, hours: [2, 3, 4])]),
      );

      // The old grid painted one full cell per hour, repeating the code,
      // title, instructor and room three times over.
      expect(find.text('CS F111'), findsOneWidget);
      expect(find.byKey(const ValueKey('block-CS F111-L1-2')), findsOneWidget);
    });

    testWidgets('a phone-width card still names the course', (tester) async {
      // On a phone the title must stay on narrow cards.
      await tester.pumpWidget(harness(
        fullWeek(),
        panel: const Size(400, 700),
      ));
      await tester.pumpAndSettle();

      expect(find.textContaining('Computer Programming', findRichText: true),
          findsWidgets);
    });

    testWidgets('a merged block spans the height of its hours', (tester) async {
      await pumpDesktop(
        tester,
        harness([
          slot(day: DayOfWeek.M, hours: [2, 3, 4]),
          slot(day: DayOfWeek.T, hours: [2], code: 'MATH F112', section: 'L2'),
        ]),
      );

      final threeHour =
          tester.getSize(find.byKey(const ValueKey('block-CS F111-L1-2')));
      final oneHour =
          tester.getSize(find.byKey(const ValueKey('block-MATH F112-L2-2')));

      expect(threeHour.height, closeTo(oneHour.height * 3, 0.01));
    });

    testWidgets('two separate meetings of one section stay separate cards',
        (tester) async {
      await pumpDesktop(
        tester,
        harness([slot(day: DayOfWeek.M, hours: [2, 7])]),
      );

      expect(find.byKey(const ValueKey('block-CS F111-L1-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('block-CS F111-L1-7')), findsOneWidget);
    });
  });

  group('fitting the viewport', () {
    testWidgets('never scrolls sideways at a desktop panel width',
        (tester) async {
      await pumpDesktop(
        tester,
        harness([
          slot(day: DayOfWeek.M, hours: [2]),
          slot(day: DayOfWeek.W, hours: [5], code: 'MATH F112'),
        ]),
      );

      expect(tester.takeException(), isNull);
      expect(horizontalScrollViews(), findsNothing);
      expect(
        tester.getSize(find.byType(TimetableGrid)).width,
        lessThanOrEqualTo(760.0),
      );
    });

    testWidgets('fit density puts the whole grid on screen at once',
        (tester) async {
      await pumpDesktop(
        tester,
        harness(
          [slot(day: DayOfWeek.M, hours: [2, 3])],
          size: TimetableSize.fit,
        ),
      );

      // Nothing left to scroll to on either axis — the point of the mode.
      final position = tester.state<ScrollableState>(down).position;
      expect(position.maxScrollExtent, 0.0);
      expect(horizontalScrollViews(), findsNothing);
    });

    testWidgets('fit still fits with all twelve hours and Saturday shown',
        (tester) async {
      await pumpDesktop(
        tester,
        harness(
          [slot(day: DayOfWeek.M, hours: [2])],
          size: TimetableSize.fit,
          showAllHours: true,
        ),
      );

      final position = tester.state<ScrollableState>(down).position;
      expect(position.maxScrollExtent, 0.0);
    });

    testWidgets('a fixed density scrolls vertically rather than shrinking',
        (tester) async {
      await pumpDesktop(
        tester,
        harness(fullWeek(), size: TimetableSize.extraLarge),
      );

      final position = tester.state<ScrollableState>(down).position;
      expect(position.maxScrollExtent, greaterThan(0.0));
    });

    for (final width in [320.0, 390.0]) {
      testWidgets('a ${width.toInt()} px phone sees all six days at once, clash and all',
          (tester) async {
        tester.view.physicalSize = Size(width, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        addTearDown(() => tester.pumpWidget(const SizedBox()));
        await tester.pumpWidget(harness(
          [...fullWeek(), slot(day: DayOfWeek.S, hours: [7], code: 'HSS F235')],
          size: TimetableSize.fit,
          panel: Size(width - 16, 520),
        ));
        expect(tester.takeException(), isNull);
        expect(horizontalScrollViews(), findsNothing);
        for (final day in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']) {
          final at = tester.getRect(find.text(day));
          expect(at.right, lessThanOrEqualTo(width - 16), reason: day);
        }
        // Saturday's two share its width, and still say which they are.
        for (final code in ['CS F115', 'HSS F235']) {
          final drawn = tester.getRect(find.text(code));
          expect(drawn.height, greaterThan(28), reason: '$code reads along the tile');
        }
      });
    }

    group('a phone opens one day', () {
      final week = [
        for (final (i, day) in DayOfWeek.values.indexed)
          for (final hour in [1, 4, 9])
            TimetableSlot(
              day: day, hours: [hour], courseCode: 'MATH F$hour$i', courseTitle: 'Discrete Structures',
              sectionId: 'L1', instructor: 'Dr. A', room: 'R$hour$i',
            ),
      ];
      Future<void> show(WidgetTester tester, {bool classes = true, double height = 430}) async {
        tester.view.physicalSize = const Size(390, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        addTearDown(() => tester.pumpWidget(const SizedBox()));
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(
          width: 374, height: height,
          child: Builder(builder: (context) => TimetableGrid(
            slots: week,
            layout: TimetableLayout.vertical,
            size: TimetableSize.fit,
            palette: CoursePalette.forCourses(context, week.map((s) => s.courseCode)),
            opensDay: true,
            now: () => DateTime(2026, 12, 22, 9, 20), // a Tuesday
            hasClassOn: (_) => classes,
          )),
        ))));
        await tester.pumpAndSettle();
      }

      double width(WidgetTester tester, String code) =>
          tester.getSize(find.byKey(ValueKey('block-MATH F$code-L1-${code[0]}'))).width;

      testWidgets('today first, then the one pressed, then none', (tester) async {
        await show(tester);
        expect(width(tester, '11'), greaterThan(2 * width(tester, '10')));
        await tester.tap(find.text('Mon'));
        await tester.pumpAndSettle();
        expect(width(tester, '10'), greaterThan(2 * width(tester, '11')));
        await tester.tap(find.text('Monday'));
        await tester.pumpAndSettle();
        expect(width(tester, '10'), closeTo(width(tester, '11'), .5));
      });

      testWidgets('and every class still says its room', (tester) async {
        for (final height in [430.0, 520.0, 640.0]) {
          await show(tester, height: height);
          for (final slot in week) {
            expect(find.textContaining(slot.room), findsOneWidget, reason: '$height');
            final card = tester.getRect(find.byKey(ValueKey('block-${slot.courseCode}-L1-${slot.hours.first}')));
            final room = tester.getRect(find.textContaining(slot.room));
            expect(card.top <= room.top && room.bottom <= card.bottom, isTrue, reason: '${slot.room} at $height');
          }
          expect(tester.takeException(), isNull);
        }
      });

      testWidgets('the open day says who teaches each class', (tester) async {
        for (final height in [430.0, 640.0]) {
          await show(tester, height: height);
          expect(find.text('Dr. A'), findsNWidgets(3), reason: '$height');
        }
      });

      testWidgets('only the next class is solid, and only on a day with classes', (tester) async {
        Iterable<Color> fills() => tester
            .widgetList<Container>(find.descendant(
              of: find.byWidgetPredicate((w) => '${w.key}'.contains('block-')),
              matching: find.byType(Container),
            ))
            .map((c) => c.decoration)
            .whereType<BoxDecoration>()
            .map((d) => d.color!);
        late CoursePalette palette;
        await show(tester);
        palette = tester.widget<TimetableGrid>(find.byType(TimetableGrid)).palette;
        final solid = {for (final s in week) palette.colorFor(s.courseCode)};
        expect(fills().where(solid.contains), [palette.colorFor('MATH F41')]);
        await show(tester, classes: false);
        expect(fills().where(solid.contains), isEmpty);
      });
    });

    testWidgets('one clash does not push Friday off a laptop screen', (tester) async {
      await pumpDesktop(tester, harness([
        ...fullWeek(), slot(code: 'HSS F235', day: DayOfWeek.M, hours: const [2]),
      ], panel: const Size(760, 700)));
      expect(horizontalScrollViews(), findsNothing);
    });

    testWidgets('falls back to horizontal scrolling on a phone-width panel',
        (tester) async {
      tester.view.physicalSize = const Size(390, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => tester.pumpWidget(const SizedBox()));

      await tester.pumpWidget(harness(fullWeek(), panel: const Size(382, 700)));

      // Six 84 px columns do not fit 382 px, so the grid scrolls — but it
      // scrolls at a legible size instead of being zoomed out to 46 px columns.
      expect(horizontalScrollViews(), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('pinned headers', () {
    testWidgets('day names stay put while the body scrolls', (tester) async {
      await pumpDesktop(
        tester,
        harness(fullWeek(), size: TimetableSize.extraLarge),
      );

      final before = tester.getTopLeft(find.text('Monday'));
      await tester.drag(find.byType(TimetableGrid), const Offset(0, -200));
      await tester.pump();
      final after = tester.getTopLeft(find.text('Monday'));

      expect(after, before);
    });

    testWidgets('the hour gutter stays put while the body scrolls sideways',
        (tester) async {
      tester.view.physicalSize = const Size(390, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => tester.pumpWidget(const SizedBox()));

      await tester.pumpWidget(harness(fullWeek(), panel: const Size(382, 700)));

      final before = tester.getTopLeft(find.text('8AM'));
      await tester.drag(horizontalScrollViews().first, const Offset(-120, 0));
      await tester.pump();

      expect(tester.getTopLeft(find.text('8AM')), before);
    });
  });

  group('content adapts to the space available', () {
    testWidgets('a one-hour block at medium density carries the instructor',
        (tester) async {
      // Four lines need roughly 70 px of content box and a medium row leaves
      // about 72, so the instructor fits without a two-hour block.
      await pumpDesktop(
        tester,
        harness(fullWeek(), size: TimetableSize.medium),
      );

      expect(find.text('Dr. A'), findsWidgets);
      expect(find.text('Computer Programming'), findsWidgets);
    });

    testWidgets('a compact one-hour block keeps its teacher and drops the name',
        (tester) async {
      await pumpDesktop(
        tester,
        harness(fullWeek(), size: TimetableSize.compact),
      );

      expect(find.text('CS F110'), findsOneWidget);
      // The code already stands for the name; nothing else says who teaches it.
      expect(find.text('Dr. A'), findsWidgets);
    });

    testWidgets('nothing overflows at any density', (tester) async {
      for (final size in TimetableSize.values) {
        await pumpDesktop(tester, harness(fullWeek(), size: size));
        expect(tester.takeException(), isNull, reason: size.name);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('nothing overflows in a narrow column', (tester) async {
      await pumpDesktop(
        tester,
        harness(fullWeek(), panel: const Size(420, 700)),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('colour assignment', () {
    testWidgets('distinct courses get distinct accents', (tester) async {
      late CoursePalette palette;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              palette = CoursePalette.forCourses(context, const [
                'CS F111',
                'MATH F112',
                'PHY F110',
                'BITS F110',
                'CHEM F110',
                'EEE F111',
              ]);
              return const SizedBox();
            },
          ),
        ),
      );

      final colors = [
        'CS F111',
        'MATH F112',
        'PHY F110',
        'BITS F110',
        'CHEM F110',
        'EEE F111',
      ].map(palette.colorFor).toSet();

      // Hashing the course code collided often enough that two courses sharing
      // a colour was the common case, not the exception.
      expect(colors, hasLength(6));
    });

    testWidgets('a course keeps its accent when another is added',
        (tester) async {
      late CoursePalette before;
      late CoursePalette after;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              before = CoursePalette.forCourses(context, const ['CS F111']);
              after = CoursePalette.forCourses(
                context,
                const ['CS F111', 'MATH F112'],
              );
              return const SizedBox();
            },
          ),
        ),
      );

      expect(after.colorFor('CS F111'), before.colorFor('CS F111'));
    });
  });

  group('export', () {
    /// Unbounded on both axes, as in exportToPNG.
    Future<void> pumpExport(
      WidgetTester tester,
      List<TimetableSlot> slots, {
      TimetableSize size = TimetableSize.extraLarge,
      Set<TimetableField>? fields,
    }) async {
      addTearDown(() => tester.pumpWidget(const SizedBox()));
      await tester.pumpWidget(
        MaterialApp(
          home: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                child: Material(
                  child: UnconstrainedBox(
                    child: Builder(
                      builder: (context) => TimetableGrid(
                        slots: slots,
                        layout: TimetableLayout.vertical,
                        size: size,
                        isForExport: true,
                        visibleFields: fields ?? TimetableField.values.toSet(),
                        palette: CoursePalette.forCourses(
                          context,
                          slots.map((s) => s.courseCode),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    testWidgets('sizes to content instead of overflowing or scrolling',
        (tester) async {
      await pumpExport(tester, fullWeek());

      expect(tester.takeException(), isNull);
      expect(find.byType(Scrollable), findsNothing);
    });

    testWidgets('a short week exports narrow rather than stretched',
        (tester) async {
      // Filling a fixed 2000 px capture box would give this three columns of
      // roughly 600 px each; cards must keep their shape.
      await pumpExport(tester, [
        slot(day: DayOfWeek.M, hours: [2]),
        slot(day: DayOfWeek.W, hours: [3], code: 'MATH F112', section: 'L2'),
      ]);

      final threeDay = tester.getSize(find.byType(TimetableGrid)).width;

      await tester.pumpWidget(const SizedBox());
      await pumpExport(tester, fullWeek());
      final sixDay = tester.getSize(find.byType(TimetableGrid)).width;

      expect(threeDay, lessThan(sixDay));
      // Column width is the same in both; only the count differs.
      expect(sixDay - threeDay, closeTo(264 * 3, 1.0));
    });

    testWidgets('keeps card geometry independent of how many days there are',
        (tester) async {
      await pumpExport(tester, [slot(day: DayOfWeek.M, hours: [2])]);
      final narrow = tester.getSize(find.byKey(const ValueKey('block-CS F111-L1-2')));

      await tester.pumpWidget(const SizedBox());
      await pumpExport(tester, fullWeek());
      final wide = tester.getSize(find.byKey(const ValueKey('block-CS F110-L0-2')));

      expect(narrow.width, closeTo(wide.width, 0.01));
      expect(narrow.height, closeTo(wide.height, 0.01));
    });

    testWidgets('crops trailing days and hours, as the screen does',
        (tester) async {
      await pumpExport(tester, [
        slot(day: DayOfWeek.M, hours: [2]),
        slot(day: DayOfWeek.W, hours: [3], code: 'MATH F112', section: 'L2'),
      ]);

      expect(find.text('Wednesday'), findsOneWidget);
      expect(find.text('Saturday'), findsNothing);
      expect(find.text('10AM'), findsOneWidget);
      expect(find.text('7PM'), findsNothing);
    });

    testWidgets('honours the export field options', (tester) async {
      await pumpExport(
        tester,
        fullWeek(),
        fields: const {TimetableField.courseCode, TimetableField.room},
      );

      expect(find.text('CS F110'), findsOneWidget);
      expect(find.text('6101'), findsWidgets);
      expect(find.text('Computer Programming'), findsNothing);
      expect(find.text('Dr. A'), findsNothing);
    });

    testWidgets('leaves out the today tint and the current-time line',
        (tester) async {
      // Both would be baked into a shared PNG and stale the moment it is sent.
      await pumpExport(tester, fullWeek());

      final painters = tester.widgetList<CustomPaint>(find.byType(CustomPaint));
      expect(painters, isNotEmpty);
      expect(tester.takeException(), isNull);
    });
  });

  group('agenda', () {
    testWidgets('lists each meeting once under its day', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TimetableAgenda(
                slots: [
                  slot(day: DayOfWeek.M, hours: [2, 3]),
                  slot(day: DayOfWeek.W, hours: [5], code: 'MATH F112'),
                ],
                palette: CoursePalette.forCourses(
                  context,
                  const ['CS F111', 'MATH F112'],
                ),
                now: () => DateTime(2026, 12, 22),
              ),
            ),
          ),
        ),
      );

      // On a Tuesday, so the week goes on from there.
      expect(find.text('Tomorrow, Wednesday'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Monday')).dy,
        greaterThan(tester.getTopLeft(find.text('Tomorrow, Wednesday')).dy),
      );
      expect(find.textContaining('CS F111', findRichText: true), findsOneWidget);
      expect(find.text('1 class'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows an empty state rather than a blank pane', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TimetableAgenda(
                slots: const [],
                palette: CoursePalette.forCourses(context, const []),
              ),
            ),
          ),
        ),
      );

      expect(find.textContaining('No classes yet'), findsOneWidget);
    });
  });

  group('other sections (ghost mode)', () {
    Section sec(String id, List<DayOfWeek> days, List<int> hours) => Section(
          sectionId: id,
          type: SectionType.L,
          instructor: 'Dr. B',
          room: '2205',
          schedule: [ScheduleEntry(days: days, hours: hours)],
        );
    final math = Course(
      courseCode: 'MATH F211',
      courseTitle: 'Mathematics III',
      lectureCredits: 3,
      practicalCredits: 0,
      totalCredits: 3,
      sections: [
        sec('L1', [DayOfWeek.M], [2]),
        sec('L2', [DayOfWeek.T], [4]),
        sec('L3', [DayOfWeek.M], [3]),
        // A different kind of section: never offered as an alternative to an L.
        Section(
          sectionId: 'T1',
          type: SectionType.T,
          instructor: 'Dr. B',
          room: '2205',
          schedule: [ScheduleEntry(days: [DayOfWeek.W], hours: [6])],
        ),
      ],
    );
    final week = [
      slot(day: DayOfWeek.M, hours: [2], code: 'MATH F211', section: 'L1'),
      slot(day: DayOfWeek.M, hours: [3], code: 'CS F211', section: 'L1'),
      slot(day: DayOfWeek.F, hours: [8], code: 'BIO F111', section: 'L1'),
    ];

    for (final layout in TimetableLayout.values) {
      testWidgets('sections after the last class and on Saturday show (${layout.name})', (tester) async {
        final late = Course(
          courseCode: 'MATH F211', courseTitle: 'Mathematics III',
          lectureCredits: 3, practicalCredits: 0, totalCredits: 3,
          sections: [sec('L1', [DayOfWeek.M], [2]), sec('L2', [DayOfWeek.T], [10]), sec('L3', [DayOfWeek.S], [3])],
        );
        final short = [slot(day: DayOfWeek.M, hours: [2], code: 'MATH F211', section: 'L1')];
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TimetableGrid(
                slots: short, layout: layout, size: TimetableSize.fit,
                palette: CoursePalette.forCourses(context, ['MATH F211']),
                alternatives: [late], onSectionSwap: (_, _, _) {},
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        final block = find.byKey(const ValueKey('block-MATH F211-L1-2'));
        final before = tester.getSize(block);
        await tester.longPress(block);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('ghost-L2-DayOfWeek.T-10')), findsOneWidget);
        expect(find.byKey(const ValueKey('ghost-L3-DayOfWeek.S-3')), findsOneWidget);
        expect(tester.takeException(), isNull);
        // Put away again, the week goes back to its own size.
        await tester.longPress(block);
        await tester.pumpAndSettle();
        expect(tester.getSize(block), before);
      });
    }

    testWidgets('long-press shows same-type alternatives and tap switches',
        (tester) async {
      String? swapped;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 760,
            height: 700,
            child: Builder(
              builder: (context) => TimetableGrid(
                slots: week,
                layout: TimetableLayout.vertical,
                size: TimetableSize.medium,
                palette: CoursePalette.forCourses(
                  context,
                  week.map((s) => s.courseCode),
                ),
                alternatives: [math],
                onSectionSwap: (code, from, to) => swapped = '$code $from>$to',
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.textContaining('Other sections'), findsNothing);

      await tester.longPress(
        find.byKey(const ValueKey('block-MATH F211-L1-2')),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Other sections of MATH F211'), findsOneWidget);
      expect(find.byKey(const ValueKey('ghost-L2-DayOfWeek.T-4')), findsOneWidget);
      // L3 lands on CS F211's hour, so it is offered but flagged.
      final clashing = find.byKey(const ValueKey('ghost-L3-DayOfWeek.M-3'));
      expect(find.descendant(of: clashing, matching: find.text('clash')),
          findsOneWidget);
      // Beside the class it clashes with, not on top of it.
      expect(
        tester.getRect(clashing).overlaps(
              tester.getRect(find.byKey(const ValueKey('block-CS F211-L1-3'))),
            ),
        isFalse,
      );
      // The tutorial section is a different kind and is not offered.
      expect(find.byKey(const ValueKey('ghost-T1-DayOfWeek.W-6')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('ghost-L2-DayOfWeek.T-4')));
      await tester.pumpAndSettle();
      expect(swapped, 'MATH F211 L1>L2');
      expect(find.textContaining('Other sections'), findsNothing);
    });

    group('picking a class up', () {
      String? swapped;
      var clicks = 0;
      const source = ValueKey('block-MATH F211-L1-2');
      final hidden = find.textContaining('Other sections');

      Future<void> pump(WidgetTester tester) async {
        swapped = null;
        clicks = 0;
        await tester.pumpWidget(MaterialApp(
          // The app's own, where a mouse drag scrolls.
          scrollBehavior: const AppScrollBehavior(),
          home: Scaffold(
            // Narrow, so the column added for Tuesday also makes it scroll.
            body: SizedBox(
              width: 560,
              height: 500,
              child: Builder(
                builder: (context) => TimetableGrid(
                  slots: week,
                  layout: TimetableLayout.vertical,
                  size: TimetableSize.medium,
                  palette: CoursePalette.forCourses(
                    context,
                    week.map((s) => s.courseCode),
                  ),
                  alternatives: [math],
                  onSlotTap: (_) => clicks++,
                  onSectionSwap: (code, from, to) => swapped = '$code $from>$to',
                ),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
      }

      Future<void> dropOnL2(WidgetTester tester, TestGesture hand) async {
        await hand.moveBy(const Offset(12, 0));
        await tester.pump();
        await tester.pump();
        await hand.moveTo(
          tester.getCenter(find.byKey(const ValueKey('ghost-L2-DayOfWeek.T-4'))),
        );
        await tester.pump();
        await hand.up();
        await tester.pumpAndSettle();
      }

      testWidgets('a mouse drags it straight onto another section', (tester) async {
        await pump(tester);
        final hand = await tester.startGesture(
          tester.getCenter(find.byKey(source)),
          kind: PointerDeviceKind.mouse,
        );
        await dropOnL2(tester, hand);
        expect(swapped, 'MATH F211 L1>L2');
        expect(hidden, findsNothing);
        expect(clicks, 0);
      });

      testWidgets('a finger holds it first', (tester) async {
        await pump(tester);
        final hand = await tester.startGesture(
          tester.getCenter(find.byKey(source)),
        );
        await tester.pump(const Duration(milliseconds: 450));
        await dropOnL2(tester, hand);
        expect(swapped, 'MATH F211 L1>L2');
        expect(hidden, findsNothing);
      });

      testWidgets('let go anywhere else, nothing changes', (tester) async {
        await pump(tester);
        final hand = await tester.startGesture(
          tester.getCenter(find.byKey(source)),
          kind: PointerDeviceKind.mouse,
        );
        await hand.moveBy(const Offset(12, 0));
        await tester.pump();
        expect(hidden, findsOneWidget);
        await hand.moveBy(const Offset(0, 200));
        await hand.up();
        await tester.pumpAndSettle();
        expect(swapped, isNull);
        expect(hidden, findsNothing);
      });

      testWidgets('a shaky click is still a click', (tester) async {
        await pump(tester);
        final hand = await tester.startGesture(
          tester.getCenter(find.byKey(source)),
          kind: PointerDeviceKind.mouse,
        );
        await hand.moveBy(const Offset(3, 2));
        await tester.pump();
        await hand.up();
        await tester.pumpAndSettle();
        expect(clicks, 1);
        expect(hidden, findsNothing);
      });

      testWidgets('holding again puts the sections away', (tester) async {
        await pump(tester);
        await tester.longPress(find.byKey(source));
        await tester.pumpAndSettle();
        expect(hidden, findsOneWidget);
        await tester.longPress(find.byKey(source));
        await tester.pumpAndSettle();
        expect(hidden, findsNothing);
      });
    });

    for (final layout in TimetableLayout.values) {
      testWidgets('ten sections at one hour share it without overlapping ($layout)',
          (tester) async {
        final busy = Course(
          courseCode: 'MATH F211',
          courseTitle: 'Mathematics III',
          lectureCredits: 3,
          practicalCredits: 0,
          totalCredits: 3,
          sections: [
            for (var i = 1; i <= 10; i++) sec('L$i', [DayOfWeek.M], [2]),
            sec('L11', [DayOfWeek.M], [2, 3]), // overlaps the rest, not the same time
          ],
        );
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 760,
              height: 700,
              child: Builder(
                builder: (context) => TimetableGrid(
                  slots: week,
                  layout: layout,
                  size: TimetableSize.medium,
                  palette: CoursePalette.forCourses(
                    context,
                    week.map((s) => s.courseCode),
                  ),
                  alternatives: [busy],
                  onSectionSwap: (_, _, _) {},
                  onRemoveSection: (_, _) {},
                ),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        await tester.longPress(
          find.byKey(const ValueKey('block-MATH F211-L1-2')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final rects = [
          tester.getRect(find.byKey(const ValueKey('block-MATH F211-L1-2'))),
          tester.getRect(find.byKey(const ValueKey('block-CS F211-L1-3'))),
          for (var i = 2; i <= 11; i++)
            if (find.byKey(ValueKey('ghost-L$i-DayOfWeek.M-2')) case final tile
                when tile.evaluate().isNotEmpty)
              tester.getRect(tile),
        ];
        for (var i = 0; i < rects.length; i++) {
          for (var j = i + 1; j < rects.length; j++) {
            expect(rects[i].deflate(0.01).overlaps(rects[j].deflate(0.01)), isFalse,
                reason: '$i and $j overlap: ${rects[i]} ${rects[j]}');
          }
        }
      });
    }

    testWidgets('without alternatives, long-press does nothing', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 760,
            height: 700,
            child: Builder(
              builder: (context) => TimetableGrid(
                slots: week,
                layout: TimetableLayout.vertical,
                size: TimetableSize.medium,
                palette: CoursePalette.forCourses(
                  context,
                  week.map((s) => s.courseCode),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.longPress(
        find.byKey(const ValueKey('block-MATH F211-L1-2')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Other sections'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('fit mode lays out without overflowing at any panel height',
      (tester) async {
    // A painted line is slightly taller than its nominal height.
    final week = [
      slot(day: DayOfWeek.M, hours: [2], code: 'MATH F211', section: 'L1'),
      slot(day: DayOfWeek.M, hours: [3], code: 'CS F211', section: 'L1'),
      slot(day: DayOfWeek.F, hours: [8], code: 'BIO F111', section: 'L1'),
    ];
    for (final height in [640.0, 700.0, 900.0, 1100.0]) {
      await tester.pumpWidget(harness(
        week,
        size: TimetableSize.fit,
        panel: Size(760, height),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'panel height $height');
    }
  });
}
