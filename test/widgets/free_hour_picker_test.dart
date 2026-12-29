import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/common/app_dialog.dart';
import 'package:timetable_maker/widgets/timetable/free_hour_picker.dart';
import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

void main() {
  setUpAll(loadPreviewFont);
  const pools = ElectivePools(
    huels: {'HSS F236'}, dels: {'CS F407'}, cdcs: {'CSF211', 'CS F301'});
  HourGroups groups(String? semester) => (pools: pools, semesters: ['2-1', '3-1'], semester: semester,
    cdcs: switch (semester) { '2-1' => {'CSF211'}, '3-1' => {'CS F301'}, _ => pools.cdcs });
  final rows = <HourMatch>[
    for (final (code, title, faculty, room) in [
      ('CS F211', 'Data Structures and Algorithms', 'Dr. R. Menon', 'F102'),
      ('CS F211', 'Data Structures and Algorithms', 'Dr. Kavya Rao', 'F201'),
      ('HSS F236', 'Introduction to Film Studies', 'Dr. S. Kapoor', 'A101'),
      ('CS F407', 'Artificial Intelligence', 'Dr. A. Bhat', 'F303'),
      ('ME F212', 'Fluid Mechanics', 'Dr. J. Thomas', 'A202'),
    ])
      (course: makeCourse(courseCode: code, courseTitle: title),
       section: makeSection(sectionId: room == 'F201' ? 'L2' : 'L1',
         days: code == 'CS F407' ? [DayOfWeek.M, DayOfWeek.Th] : [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F],
         hours: code == 'CS F407' ? [3,4] : [3], instructor: faculty, room: room)),
  ];
  for (final phone in [true, false]) {
    testWidgets('free hour groups courses and filters every pool on ${phone ? "phone" : "desktop"}', (t) async {
      usePreviewSurface(t, phone ? const Size(780, 1688) : const Size(1520, 1392));
      const frame = Key('hour');
      HourMatch? chosen;
      await t.pumpWidget(RepaintBoundary(key: frame, child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: phone ? ThemeService().getDarkThemeData(AppTheme.tabulr) :
            ThemeService().getLightThemeData(AppTheme.tabulr),
        home: Builder(builder: (context) => Scaffold(body: Center(child: TextButton(
          onPressed: () => AppDialog.open<void>(context: context, maxWidth: 600, builder: (_) => FreeHourPicker(
            day: DayOfWeek.M, hour: 3, matches: rows, selections: [makeSelectedSection(courseCode: 'CS F407')],
            avoided: false, branches: const ['A7'], loadGroups: (_, semester) async => groups(semester ?? '2-1'),
            onPick: (item) => chosen = item, onPreference: () {}, onEvent: () {},
          )), child: const Text('Open'),
        )))),
      )));
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      expect(find.text('Data Structures and Algorithms'), findsOneWidget);
      expect(find.text('L2'), findsOneWidget);
      await capturePreview(t, phone ? 'hour_phone' : 'hour_desktop', boundaryFinder: find.byKey(frame));
      for (final (group, code) in [('HUEL','HSS F236'), ('DEL','CS F407'), ('OPEL','ME F212'), ('CDC','CS F211')]) {
        await t.tap(find.text(group).first);
        await t.pumpAndSettle();
        for (final course in rows.map((item) => item.course.courseCode).toSet()) {
          expect(find.text(course), course == code ? findsOneWidget : findsNothing);
        }
      }
      // Another semester's compulsory courses are not compulsory now, nor open electives.
      await t.tap(find.text('CDC').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Sem 2-1'));
      await t.pumpAndSettle();
      await t.tap(find.text('Semester 3-1'));
      await t.pumpAndSettle();
      expect(find.text('CS F211'), findsNothing);
      await t.tap(find.text('OPEL').first);
      await t.pumpAndSettle();
      expect(find.text('CS F211'), findsNothing);
      await t.tap(find.text('All').first);
      await t.pumpAndSettle();
      final gap = t.getRect(find.byTooltip('Add weekly event')).left - t.getRect(find.byTooltip('Prefer this hour free')).right;
      expect(gap, greaterThanOrEqualTo(8));
      await t.enterText(find.byType(TextField), 'CS F211 Kavya L2');
      await t.pumpAndSettle();
      expect(find.text('L1'), findsNothing);
      await t.tap(find.text('L2'));
      expect(chosen?.section.room, 'F201');
    });
  }

  testWidgets('guest can choose a branch and find a section beyond forty', (t) async {
    usePreviewSurface(t, const Size(640, 1080));
    await t.pumpWidget(MaterialApp(home: Scaffold(body: FreeHourPicker(
      day: DayOfWeek.M, hour: 3, matches: [
        for (int i = 0; i < 45; i++) (course: makeCourse(courseCode:'TEST F$i'), section: makeSection()),
        ...rows,
      ], selections: const [], avoided: true, branches: const [],
      loadGroups: (codes, _) async => codes.single == 'A1' ? groups(null) : throw StateError('offline'),
      onPick: (_) {}, onPreference: () {},
    ))));
    expect(find.byTooltip('Remove time preference'), findsOneWidget);
    expect(find.text('OPEL'), findsNothing);
    await t.tap(find.byTooltip('Filter by branch'));
    await t.pumpAndSettle();
    await t.tap(find.text('A1 · Chemical'));
    await t.pumpAndSettle();
    await t.tap(find.text('HUEL').first);
    await t.pumpAndSettle();
    expect(find.text('HSS F236'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'CSF211');
    await t.pumpAndSettle();
    await t.tap(find.text('Clear filters'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('ME F212'), 500, scrollable: find.byType(Scrollable).first);
    expect(find.text('ME F212'), findsOneWidget);
  });
}
