import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/services/data/student_batch.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/missing_parts.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

void main() {
  setUpAll(loadPreviewFont);

  Section at(String id, SectionType type, DayOfWeek day, int hour) =>
      makeSection(sectionId: id, type: type, days: [day], hours: [hour]);
  final physics = makeCourse(courseCode: 'PHY U101', courseTitle: 'Classical & Quantum Waves', sections: [
    at('L1', SectionType.L, DayOfWeek.M, 2),
    at('T1', SectionType.T, DayOfWeek.W, 1),
    at('T2', SectionType.T, DayOfWeek.F, 1),
  ]);
  final maths = makeCourse(courseCode: 'MATH U102', courseTitle: 'Linear Algebra', sections: [
    at('L1', SectionType.L, DayOfWeek.T, 2),
    at('P1', SectionType.P, DayOfWeek.W, 1),
  ]);
  final chosen = [
    for (final c in [physics, maths]) makeSelectedSection(courseCode: c.courseCode, section: c.sections.first),
  ];
  final parts = TimetableService.missingParts(chosen, [physics, maths]);

  test('each missing kind is named, and the tight one gets its hour first', () {
    expect(countParts(parts), '1 lab and 1 tutorial');
    // The maths lab has one choice, so physics moves off Wednesday for it.
    final filled = fillParts(chosen, parts)!;
    expect({for (final s in filled) '${s.courseCode} ${s.sectionId}'}, {'MATH U102 P1', 'PHY U101 T2'});
    final full = [...chosen, makeSelectedSection(courseCode: 'CS F111', section: at('L1', SectionType.L, DayOfWeek.W, 1))];
    expect(fillParts(full, parts), isNull);
  });

  test('an 8 AM is only picked when there is nothing later', () {
    final course = makeCourse(courseCode: 'PHY U101', sections: [
      at('L1', SectionType.L, DayOfWeek.M, 2),
      at('T1', SectionType.T, DayOfWeek.W, 1),
      at('T2', SectionType.T, DayOfWeek.W, 5),
    ]);
    final lecture = [makeSelectedSection(courseCode: 'PHY U101', section: course.sections.first)];
    expect(fillParts(lecture, TimetableService.missingParts(lecture, [course]))!.single.sectionId, 'T2');
  });

  testWidgets('picking says what clashes, and can be left to Tabulr', (tester) async {
    usePreviewSurface(tester, const Size(780, 1500));
    List<SelectedSection>? picked;
    await tester.pumpWidget(RepaintBoundary(child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeService().getLightThemeData(AppTheme.tabulr),
      home: Scaffold(
        body: Builder(builder: (context) => Column(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: MissingPartsBar(
              parts: parts,
              onPick: () async => picked = await pickMissingParts(context, chosen: chosen, parts: parts),
            ),
          ),
        ])),
      ),
    )));
    expect(find.text('Still to pick: 1 lab and 1 tutorial'), findsOneWidget);
    await tester.tap(find.text('Pick'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 2 picked'), findsOneWidget);
    await tester.tap(find.text('T1'));
    await tester.pumpAndSettle();
    // On to the lab, which now has nowhere to go.
    expect(find.text('1 of 2 picked'), findsOneWidget);
    expect(find.text('Clashes with PHY U101 T1'), findsOneWidget);
    expect(find.text('Nothing fits'), findsOneWidget);
    await tester.tap(find.text('Pick the others for me'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No set fits around'), findsOneWidget);
    await tester.tap(find.text('PHY U101 tutorial'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('T1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pick them for me'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Add 2'));
    await tester.pumpAndSettle();
    expect({for (final s in picked!) s.sectionId}, {'T2', 'P1'});
  });

  test('the semester follows from the joining year', () {
    expect(likelySemester(2026, '2026-2027_sem2'), '1-2');
    expect(likelySemester(2024, '2026-2027_sem1'), '3-1');
    for (final (batch, term) in [(null, '2026-2027_sem2'), (2026, ''), (2028, '2026-2027_sem2'), (2015, '2026-2027_sem2')]) {
      expect(likelySemester(batch, term), isNull);
    }
  });
}
