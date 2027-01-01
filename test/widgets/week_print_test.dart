import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/widgets/week_print.dart';

import '../helpers/test_data.dart';

void main() {
  SelectedSection pick(
    String code,
    String id,
    List<DayOfWeek> days,
    List<int> hours,
  ) => SelectedSection(
    courseCode: code,
    sectionId: id,
    section: makeSection(sectionId: id, days: days, hours: hours),
  );
  const own = Color(0xFF0000FF),
      other = Color(0xFF00FF00),
      red = Color(0xFFFF0000);

  List<PrintTile> busy(
    List<SelectedSection> sections, [
    List<SelectedSection> candidates = const [],
  ]) =>
      WeekPrint.tilesOf(
        sections,
        candidates: candidates,
        clash: red,
        colorOf: (s) => candidates.contains(s) ? other : own,
      ).where((t) => t.fill != null).toList();

  test('hours in a row are one tile, a clash is its own', () {
    expect(
      busy([
        pick('A', 'L1', [DayOfWeek.M], [2, 3, 4]),
      ]),
      [(day: 0, start: 2, end: 4, fill: own)],
    );
    expect(
      busy([
        pick('A', 'L1', [DayOfWeek.M], [2, 3]),
        pick('B', 'L1', [DayOfWeek.M], [3, 4]),
      ]).map((t) => (t.start, t.end, t.fill)),
      [(2, 2, own), (3, 3, red), (4, 4, own)],
    );
  });

  test('a section being considered takes the place of the one it replaces', () {
    final l2 = pick('A', 'L2', [DayOfWeek.T], [5]);
    expect(
      busy(
        [
          pick('A', 'L1', [DayOfWeek.M], [2]),
        ],
        [l2],
      ),
      [(day: 1, start: 5, end: 5, fill: other)],
    );
  });

  test('an evening class makes the print longer', () {
    expect(WeekPrint.rowsFor([]), 10);
    expect(
      WeekPrint.rowsFor([
        pick('A', 'L1', [DayOfWeek.M], [12]).section,
      ]),
      12,
    );
  });

  testWidgets('shrinks to fit a list row, and is full size elsewhere', (tester) async {
    // To 8 PM: twelve hours, each six high.
    final late = WeekPrint(
      sections: [pick('A', 'L1', [DayOfWeek.M], [12])],
      tile: const Size(9, 6),
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: ListTile(dense: true, leading: late, title: const Text('View sections')),
    )));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: late))));
    expect(tester.getSize(find.byType(WeekPrint)), const Size(54, 72));
  });
}
