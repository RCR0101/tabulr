import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/screens/elective_finder_screen.dart';
import 'package:timetable_maker/screens/elective_shortlist_screen.dart';
import 'package:timetable_maker/services/core/elective_fit.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/common/app_dropdown.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

void main() {
  setUpAll(loadPreviewFont);

  Course course(String code, String title, List<DayOfWeek> days, int hour,
          {int exam = 0, List<Section> more = const []}) =>
      makeCourse(
        courseCode: code,
        courseTitle: title,
        practicalCredits: 0,
        sections: [makeSection(days: days, hours: [hour]), ...more],
        midSemExam: exam == 0
            ? null
            : makeExam(date: DateTime(2026, 3, exam), timeSlot: TimeSlot.MS2),
        endSemExam: exam == 0 ? null : makeExam(date: DateTime(2026, 5, exam)),
      );
  const mwf = [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F];
  const tth = [DayOfWeek.T, DayOfWeek.Th];

  final dsa = course('CS F211', 'Data Structures and Algorithms', mwf, 2, exam: 10, more: [
    makeSection(sectionId: 'T1', type: SectionType.T, days: [DayOfWeek.T], hours: [1]),
    makeSection(sectionId: 'T2', type: SectionType.T, days: [DayOfWeek.Th], hours: [1]),
  ]);
  final dbms = course('CS F212', 'Database Systems', mwf, 3, exam: 12);
  final ml = course('BITS F464', 'Machine Learning', tth, 4, exam: 14);
  final nn = course('BITS F312', 'Neural Networks and Fuzzy Logic', mwf, 9, exam: 15);
  final writing = course('HSS F222', 'Linguistics', tth, 5, exam: 9);
  final film = course('GS F241', 'Creative Thinking', mwf, 5, exam: 8);
  final clash = course('HSS F235', 'Introductory Philosophy', mwf, 3, exam: 7);
  final catalog = [dsa, dbms, ml, nn, writing, film, clash];
  final fit = ElectiveFit(
    core: [[dsa], [dbms]],
    selected: const [],
    catalog: catalog,
  );
  Future<List<Course>> pool(ElectivePool p) async => switch (p) {
    ElectivePool.discipline => [ml, nn],
    ElectivePool.humanities => [writing, film, clash],
    ElectivePool.open => const [],
  };

  Widget host(Widget page, [ThemeData? theme]) => RepaintBoundary(
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: page,
    ),
  );
  Widget finder(void Function(List<SelectedSection>) used) => ElectiveFinderScreen(
    fit: fit,
    catalog: catalog,
    loadPool: pool,
    basis: CreditBasis.units,
    shortlist: const {'HSS F222'},
    useLabel: 'Use this week',
    onUse: (sections, name) async {
      used(sections);
      return false;
    },
  );
  Widget shortlist({void Function(String)? removed}) => ElectiveShortlistScreen(
    courses: [ml, writing, clash],
    notRunning: const ['GS F232'],
    poolOf: (c) => c == ml ? ElectivePool.discipline : ElectivePool.humanities,
    blockedBy: fit.blockedBy,
    onRemove: removed ?? (_) {},
    onFind: () async {},
  );

  testWidgets('finds weeks, re-sorts by wish and hands over the picked one',
      (tester) async {
    usePreviewSurface(tester, const Size(2600, 3400));
    List<SelectedSection>? used;
    await tester.pumpWidget(host(finder((s) => used = s)));
    await tester.pumpAndSettle();
    expect(find.text('4 weeks to choose from'), findsOneWidget);
    expect(find.text('Introductory Philosophy'), findsNothing);

    await tester.tap(find.text('Free days'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use this week'));
    await tester.pumpAndSettle();
    expect(
      {for (final s in used!) s.courseCode},
      containsAll(['CS F211', 'CS F212']),
    );

    await tester.tap(find.text('Only from my shortlist'));
    await tester.pumpAndSettle();
    expect(find.text('No DEL courses are on your shortlist this semester.'), findsOneWidget);
    expect(find.text('Search all'), findsOneWidget);
    await tester.tap(find.text('Set DEL to 0'));
    await tester.pumpAndSettle();
    expect(find.text('1 week to choose from'), findsOneWidget);
  });

  testWidgets('the shortlist compares courses and drops one', (tester) async {
    usePreviewSurface(tester, const Size(2600, 2000));
    String? removed;
    await tester.pumpWidget(host(shortlist(removed: (c) => removed = c)));
    await tester.pumpAndSettle();
    expect(find.text('Fits'), findsNWidgets(2));
    expect(find.text('Its only lecture clashes with every lecture of CS F212'),
        findsOneWidget);
    await tester.tap(find.byTooltip('Remove HSS F235 from shortlist'));
    await tester.pumpAndSettle();
    expect(removed, 'HSS F235');
    expect(find.text('Introductory Philosophy'), findsNothing);
  });

  testWidgets(
    'narrow shortlist swaps a course and keeps both criteria visible at large type',
    (t) async {
      usePreviewSurface(t, const Size(640, 1560));
      await t.pumpWidget(
        host(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 780),
              textScaler: TextScaler.linear(1.4),
            ),
            child: shortlist(),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Your week'), findsOneWidget);
      expect(find.text('Fits'), findsNWidgets(2));
      await t.tap(find.byType(AppDropdown<Course>).first);
      await t.pumpAndSettle();
      await t.tap(find.text('HSS F235').last);
      await t.pumpAndSettle();
      expect(find.text('Introductory Philosophy'), findsOneWidget);
      expect(find.text('Linguistics'), findsOneWidget);
      expect(
        find.text('Its only lecture clashes with every lecture of CS F212'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );

  for (final (name, brightness) in previewBrightnesses) {
    for (final (kind, size) in [
      ('desktop', const Size(2600, 1700)),
      ('phone', const Size(820, 1700)),
    ]) {
      testWidgets('elective finder and shortlist, $kind $name', (tester) async {
        usePreviewSurface(tester, size);
        final theme = brightness == Brightness.dark
            ? ThemeService().getDarkThemeData(AppTheme.githubDark)
            : ThemeService().getLightThemeData(AppTheme.githubDark);
        await tester.pumpWidget(host(finder((_) {}), theme));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'elective_finder_${kind}_$name');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(host(shortlist(), theme));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'elective_shortlist_${kind}_$name');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
