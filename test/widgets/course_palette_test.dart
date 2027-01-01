import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/timetable_editor_controller.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/services/core/plan_journal.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/colour_distance.dart';
import 'package:timetable_maker/utils/demo_data.dart';
import 'package:timetable_maker/widgets/timetable/course_palette.dart';
import 'package:timetable_maker/widgets/timetable/course_colour_scope.dart';
import 'package:timetable_maker/widgets/timetable/week_tools.dart';
import 'package:timetable_maker/widgets/timetable/timetable_grid.dart';
import 'package:timetable_maker/widgets/timetable_widget.dart';

import '../helpers/test_data.dart';

class _Editor extends Mock implements TimetableEditorController {
  @override
  final avoidHours = ValueNotifier(const <String>{});
}

void main() {
  testWidgets('adding a colliding course keeps existing automatic colours through undo and reload', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final week = makeTimetable(courses: [
      makeCourse(courseCode: 'PHY F110'),
      makeCourse(courseCode: 'BIO F111', sections: [makeSection(hours: [2])]),
      makeCourse(courseCode: 'CS F211', sections: [makeSection(hours: [3])]),
    ], selectedSections: [makeSelectedSection(courseCode: 'PHY F110')]);
    late BuildContext page;
    await tester.pumpWidget(Theme(
      data: ThemeService().getDarkThemeData(AppTheme.tabulr),
      child: WeekStyle(colors: const {'CS F211': 1}, child: Builder(builder: (context) {
        page = context;
        return const SizedBox();
      })),
    ));
    final editor = TimetableEditorController(
      service: TimetableService(),
      onUnsavedChanged: (_) {},
      onCourseAdded: (_) {},
      onError: fail,
      onSelectionEdited: (before, after) => CoursePalette.preserveOnEdit(page, before, after),
    )..currentTimetable = week;
    addTearDown(editor.dispose);
    CoursePalette view(Timetable tt) => CoursePalette.forSections(page, tt.selectedSections);
    final physics = view(week).colorFor('PHY F110');
    final preview = view(week).previewColorFor('BIO F111');
    editor.addSection('BIO F111', 'L1');
    expect(week.selectedSections, hasLength(2));
    expect(view(week).colorFor('PHY F110'), physics);
    expect(view(week).colorFor('BIO F111'), preview);
    editor.addSection('CS F211', 'L1');
    expect(week.selectedSections, hasLength(3));
    final cs = view(week).colorFor('CS F211');
    expect({physics, preview, cs}, hasLength(3));
    editor.undo();
    expect(week.selectedSections, hasLength(2));
    editor.redo();
    for (final tt in [week, Timetable.fromJson(week.toJson()), Timetable.fromJson(week.toFirestoreJson())]) {
      expect(view(tt).colorFor('PHY F110'), physics);
      expect(view(tt).colorFor('BIO F111'), preview);
      expect(view(tt).colorFor('CS F211'), cs);
    }
    expect(week.selectedSections.first.toJson(), isNot(contains('swatch')));
    editor.removeSection('PHY F110', 'L1');
    expect(view(week).colorFor('BIO F111'), preview);
    expect(view(week).colorFor('CS F211'), cs);
    await tester.pumpAndSettle();
  });

  testWidgets('large weeks allocate once, including generated slots', (tester) async {
    final data = ThemeService().getLightThemeData(AppTheme.forest);
    await tester.pumpWidget(Theme(data: data, child: Builder(builder: (context) {
      var sections = <SelectedSection>[];
      final seen = <String, Color>{};
      for (var i = 24; i > 0; i--) {
        final code = 'CS F${300 + i}';
        final next = [makeSelectedSection(courseCode: code), ...sections.reversed];
        CoursePalette.preserveOnEdit(context, sections, next);
        final palette = CoursePalette.forSections(context, next);
        for (final entry in seen.entries) {
          expect(palette.colorFor(entry.key), entry.value);
        }
        seen[code] = palette.colorFor(code);
        expect(seen.values.toSet(), hasLength(next.length));
        sections = next;
      }
      return const SizedBox();
    })));
  });

  testWidgets('duplicate defaults leave unrelated colours alone in either order', (tester) async {
    const codes = ['PHY F110', 'BIO F111', 'CS F211', 'CS F212'];
    final theme = ThemeService().getDarkThemeData(AppTheme.tabulr);
    await tester.pumpWidget(Theme(data: theme, child: Builder(builder: (context) {
      final alone = CoursePalette.of(context).colorFor('PHY F110');
      expect(CoursePalette.of(context).colorFor('BIO F111'), alone);
      final preview = CoursePalette.forCourses(context, ['CS F211']);
      expect(preview.previewColorFor('PHY F110'), alone);
      expect(preview.previewColorFor('BIO F111'), alone);
      expect(preview.colorFor('BIO F111'), alone);
      expect(preview.previewColorFor('PHY F110'), isNot(alone));
      final a = CoursePalette.forCourses(context, [...codes, '  phyf110 ']);
      final b = CoursePalette.forCourses(context, codes.reversed);
      expect(codes.map(a.colorFor).toSet(), hasLength(codes.length));
      expect(a.colorFor('PHY F110'), a.colorFor('phyf110'));
      for (final code in codes) {
        expect(a.colorFor(code), b.colorFor(code));
      }
      for (final code in ['CS F211', 'CS F212']) {
        expect(a.colorFor(code), CoursePalette.of(context).colorFor(code));
      }
      final chosen = CoursePalette.forCourses(context, codes, choices: const {'phyf110': 1});
      expect(chosen.colorFor('PHY F110'), alone);
      expect(chosen.colorFor('BIO F111'), isNot(alone));
      return const SizedBox();
    })));
  });

  testWidgets('the grid reserves saved swatches before painting earlier classes', (tester) async {
    final theme = ThemeService().getLightThemeData(AppTheme.tabulr);
    final accents = theme.extension<TimetableTheme>()!.accents;
    final codes = DemoData.selections.map((s) => s.courseCode).toSet();
    final saved = {'mathf211': 3, 'EEE F111': 3};
    for (final reverse in [false, true]) {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(body: WeekStyle(colors: saved, child: TimetableWidget(
          readOnly: true,
          size: TimetableSize.fit,
          timetableSlots: reverse ? DemoData.slots.reversed.toList() : DemoData.slots,
          selectedSections: DemoData.selections,
        ))),
      ));
      final grid = tester.widget<TimetableGrid>(find.byType(TimetableGrid));
      final palette = grid.palette;
      expect(codes.map(palette.colorFor).toSet(), hasLength(codes.length));
      expect(palette.colorFor('EEE F111'), accents[3]);
      expect(palette.colorFor('MATH F211'), accents[4]);
      expect(palette.colorFor('CS F211'), isNot(accents[3]));
      final compare = CoursePalette.comparison(
          tester.element(find.byType(TimetableGrid)), DemoData.selections.reversed);
      expect(codes.map(compare.colorFor), codes.map(palette.colorFor));
    }
    expect(saved, {'mathf211': 3, 'EEE F111': 3});
  });

  testWidgets('large weeks and comparisons stay distinct in every theme and mode', (tester) async {
    final codes = List.generate(24, (i) => 'CS F${200 + i}');
    final service = ThemeService();
    for (final theme in AppTheme.values) {
      List<Color>? light;
      for (final data in [service.getLightThemeData(theme), service.getDarkThemeData(theme)]) {
        await tester.pumpWidget(Theme(data: data, child: Builder(builder: (context) {
          final week = CoursePalette.forCourses(context, codes, choices: {
            for (final code in codes.take(6)) code: 4,
          });
          final colors = codes.map(week.colorFor).toList();
          expect(colors.map((c) => c.toARGB32()).toSet(), hasLength(codes.length),
              reason: theme.name);
          expect(colors, containsAll(data.extension<TimetableTheme>()!.accents));
          for (final (i, color) in colors.indexed) {
            final a = color.computeLuminance() + .05;
            final b = data.colorScheme.surface.computeLuminance() + .05;
            expect(a > b ? a / b : b / a, greaterThanOrEqualTo(4.5));
            if (light != null) {
              final delta = (HSLColor.fromColor(color).hue - HSLColor.fromColor(light![i]).hue).abs();
              expect(delta < 3 || delta > 357, isTrue, reason: '${theme.name} ${codes[i]}');
            }
          }
          light ??= colors;
          return const SizedBox();
        })));
      }
    }
  });

  testWidgets('automatic colours and saved choices keep their slots across modes', (tester) async {
    final service = ThemeService();
    final light = service.getLightThemeData(AppTheme.forest);
    final dark = service.getDarkThemeData(AppTheme.forest);
    for (final data in [light, dark, light]) {
      late CoursePalette palette;
      await tester.pumpWidget(Theme(
        data: data,
        child: WeekStyle(
          colors: const {'BIO F111': 8},
          avoid: const {},
          child: Builder(builder: (context) {
            palette = CoursePalette.forCourses(context, ['CS F111', 'BIO F111', 'CS F111', 'MATH F111']);
            return const SizedBox();
          }),
        ),
      ));
      final accents = data.extension<TimetableTheme>()!.accents;
      // Pin the default slots so changing the algorithm cannot silently
      // recolour existing timetables.
      expect(palette.colorFor('CS F111'), accents[2]);
      expect(palette.colorFor('BIO F111'), accents[8]);
      expect(palette.colorFor('MATH F111'), accents[9]);
    }
  });

  testWidgets('course identity survives edits, comparison and missing grid slots', (tester) async {
    final data = ThemeService().getDarkThemeData(AppTheme.tabulr);
    final sections = DemoData.selections;
    final codes = sections.map((s) => s.courseCode).toSet();
    await tester.pumpWidget(Theme(data: data, child: Builder(builder: (context) {
      final week = CoursePalette.forSections(context, sections);
      final other = CoursePalette.forCourses(context, ['PHY F110', ...codes.toList().reversed, 'CS F211']);
      final compare = CoursePalette.comparison(context, sections.reversed);
      final empty = CoursePalette.forCourses(context, const []);
      for (final code in codes) {
        final colour = week.colorFor(code);
        expect(other.colorFor(code), colour);
        expect(compare.colorFor(code), colour);
        expect(empty.colorFor(code.toLowerCase().replaceAll(' ', '')), colour);
        expect(CoursePalette.forCourses(context, [code]).colorFor(code), colour);
      }
      expect(codes.map(week.colorFor).toSet(), hasLength(codes.length));
      return const SizedBox();
    })));
  });

  testWidgets('campus choices reach overlays, refresh on reset and stay scoped', (tester) async {
    SharedPreferences.setMockInitialValues({
      'one.goa.colors': <String>['cs  F211|8'],
      'one.pilani.colors': <String>['CS F211|6'],
    });
    final data = ThemeService().getLightThemeData(AppTheme.forest);
    final accents = data.extension<TimetableTheme>()!.accents;
    late BuildContext page;
    late Color visible;
    Widget app(StudentStore store) => MaterialApp(
      theme: data,
      builder: (_, child) => CourseColourScope(store: store, child: child!),
      home: Builder(builder: (context) {
        page = context;
        visible = CoursePalette.of(context).colorFor('CS F211');
        return const SizedBox();
      }),
    );
    final goa = StudentStore('one.goa.');
    await tester.pumpWidget(app(goa));
    await tester.pumpAndSettle();
    expect(visible, accents[8]);
    late Color exported;
    final overlay = OverlayEntry(builder: (context) {
      exported = CoursePalette.forCourses(context, const []).colorFor('CSF211');
      return const SizedBox();
    });
    Overlay.of(page).insert(overlay);
    await tester.pumpAndSettle();
    expect(exported, visible);
    await goa.put('colors', const []);
    await WeekStyle.of(page)!.refresh!();
    await tester.pumpAndSettle();
    expect(visible, accents[3]);
    expect(exported, visible);
    await tester.pumpWidget(app(StudentStore('one.pilani.')));
    await tester.pumpAndSettle();
    expect(visible, accents[6]);
    await tester.pumpWidget(app(StudentStore('two.pilani.')));
    await tester.pumpAndSettle();
    expect(visible, accents[3]);
    expect(exported, visible);
    overlay.remove();
    overlay.dispose();
  });

  testWidgets('the picker shows conflicts without changing existing saved picks', (tester) async {
    const rows = ['MATH F211|3', 'EEE F111|3'];
    SharedPreferences.setMockInitialValues({'guest.hyderabad.colors': <String>[...rows]});
    final store = StudentStore('guest.hyderabad.');
    final editor = _Editor();
    final journal = PlanJournal(store, DemoData.timetable.id);
    when(() => editor.currentTimetable).thenReturn(DemoData.timetable);
    when(() => editor.journal).thenReturn(journal);
    final key = GlobalKey<WeekToolsState>();
    await tester.pumpWidget(MaterialApp(
      theme: ThemeService().getDarkThemeData(AppTheme.tabulr),
      builder: (_, child) => CourseColourScope(store: store, child: child!),
      home: Scaffold(body: WeekTools(key: key, editor: editor, child: const SizedBox())),
    ));
    await tester.pumpAndSettle();
    final dialog = key.currentState!.customize();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Adjusted for this week'), 180,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    final reserved = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == 'Reserved for EEE F111',
    );
    expect(tester.widget<IconButton>(reserved.first).onPressed, isNull);
    final adjusted = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == 'MATH F211 colour 5',
    );
    expect(tester.widget<IconButton>(adjusted).isSelected, isTrue);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await dialog;
    expect(await store.list('colors'), rows);
  });

  testWidgets('saving and resetting a colour updates other timetables', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = StudentStore('guest.hyderabad.');
    final editor = _Editor();
    final journal = PlanJournal(store, DemoData.timetable.id);
    when(() => editor.currentTimetable).thenReturn(DemoData.timetable);
    when(() => editor.journal).thenReturn(journal);
    final key = GlobalKey<WeekToolsState>();
    final data = ThemeService().getLightThemeData(AppTheme.tabulr);
    final accents = data.extension<TimetableTheme>()!.accents;
    late Color grid, preview;
    await tester.pumpWidget(MaterialApp(
      theme: data,
      builder: (_, child) => CourseColourScope(store: store, child: child!),
      home: Scaffold(body: Column(children: [
        WeekTools(key: key, editor: editor, child: Builder(builder: (context) {
          grid = CoursePalette.of(context).colorFor('CS F211');
          return const SizedBox();
        })),
        Builder(builder: (context) {
          preview = CoursePalette.of(context).colorFor('csf211');
          return const SizedBox();
        }),
      ])),
    ));
    await tester.pumpAndSettle();
    expect(grid, accents[3]);
    for (final reset in [false, true]) {
      final dialog = key.currentState!.customize();
      await tester.pumpAndSettle();
      final swatch = find.byWidgetPredicate(
        (w) => w is IconButton && w.tooltip == 'CS F211 colour 9',
      );
      await tester.scrollUntilVisible(swatch, 180, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(swatch).isSelected, reset);
      final target = reset ? find.byTooltip('Default colour').first : swatch;
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await dialog;
      expect(grid, accents[reset ? 3 : 8]);
      expect(preview, grid);
    }
  });

  testWidgets('a course has the same colour off the week as on it', (
    tester,
  ) async {
    late CoursePalette week, elsewhere;
    final sections = DemoData.selections;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeService().getLightThemeData(AppTheme.sunset),
        home: Builder(
          builder: (context) {
            week = CoursePalette.forCourses(context, [
              for (final s in sections)
                if (s.section.schedule.isNotEmpty) s.courseCode,
            ]);
            elsewhere = CoursePalette.forSections(context, sections);
            return const SizedBox();
          },
        ),
      ),
    );
    for (final s in sections) {
      if (s.section.schedule.isEmpty) continue;
      expect(elsewhere.colorFor(s.courseCode), week.colorFor(s.courseCode));
    }
  });

  testWidgets('a new week never gives two courses colours that pass for one another', (tester) async {
    final codes = ['CS F211', 'CS F212', 'CS F241', 'ECON F211', 'MATH F243'];
    final service = ThemeService();
    for (final theme in AppTheme.values) {
      for (final data in [service.getLightThemeData(theme), service.getDarkThemeData(theme)]) {
        await tester.pumpWidget(Theme(data: data, child: Builder(builder: (context) {
          double closest(CoursePalette week) => [
            for (final (i, a) in codes.indexed)
              for (final b in codes.skip(i + 1)) coloursApart(week.colorFor(a), week.colorFor(b)),
          ].reduce(min);
          final sections = [for (final code in codes) makeSelectedSection(courseCode: code)];
          final saved = CoursePalette.forSections(context, sections);
          final fresh = CoursePalette.forSections(context, CoursePalette.coloured(context, sections));
          expect(closest(fresh), greaterThan(7.5), reason: '${theme.name} ${data.brightness.name}');
          expect(closest(fresh), greaterThanOrEqualTo(closest(saved)));
          // A week saved before this keeps the colours its owner knows, and so
          // do its courses when one is added.
          final more = [...sections, makeSelectedSection(courseCode: 'PHY F110')];
          CoursePalette.preserveOnEdit(context, sections, more);
          final edited = CoursePalette.forSections(context, more);
          expect(codes.map(edited.colorFor), codes.map(saved.colorFor));
          expect(edited.colorFor('PHY F110'), saved.previewColorFor('PHY F110'));
          return const SizedBox();
        })));
      }
    }
  });
}
