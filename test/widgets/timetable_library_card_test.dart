import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable_stats.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/timetables/timetable_library_card.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

void main() {
  setUpAll(loadPreviewFont);

  testWidgets('the plan in use says so, and the others offer to be', (t) async {
    usePreviewSurface(t, const Size(780, 1688));
    var asked = 0;
    TimetableLibraryCard card(String name, {bool inUse = false, bool set = false}) {
      final plan = makeTimetable(id: name, name: name);
      return TimetableLibraryCard(
        timetable: plan,
        stats: TimetableStats.fromTimetable(plan),
        courseCodes: const ['CS F111'],
        totalCredits: 4,
        creditBasis: CreditBasis.units,
        accent: Colors.blue,
        index: 0,
        isCustomSort: false,
        canDelete: true,
        updatedLabel: 'Edited 1 Jan',
        onOpen: () {},
        onStats: () {},
        onRename: () {},
        onDuplicate: () {},
        onDelete: () {},
        isInUse: inUse,
        isDefault: set,
        onToggleDefault: () => asked++,
      );
    }

    Future<void> show(Widget a, Widget b) => t.pumpWidget(
      MaterialApp(theme: ThemeService().getLightThemeData(AppTheme.tabulr), home: Scaffold(body: ListView(children: [a, b]))),
    );

    await show(card('Main', inUse: true), card('Other'));
    expect(find.text('In use'), findsOneWidget);
    // Four to a phone's screen.
    for (final c in find.byType(TimetableLibraryCard).evaluate()) {
      expect(c.size!.height, lessThan(175));
    }
    expect(find.text('Shown in Exam Seating and Updates'), findsOneWidget);
    await t.tap(find.text('Use this one'));
    expect(asked, 1);

    // Tabulr's own pick can be kept, and a kept one handed back.
    await t.tap(find.byTooltip('Plan actions').first);
    await t.pumpAndSettle();
    expect(find.text('Always use this one'), findsOneWidget);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    await show(card('Main', inUse: true, set: true), card('Other'));
    expect(find.text('Shown in Calendar, Exam Seating and Updates'), findsOneWidget);
    await t.tap(find.byTooltip('Plan actions').first);
    await t.pumpAndSettle();
    expect(find.text('Let Tabulr choose'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
