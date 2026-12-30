import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course_history.dart';
import 'package:timetable_maker/screens/course_screen.dart';
import 'package:timetable_maker/screens/professors_screen.dart';
import 'package:timetable_maker/services/data/course_history_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/data/professor_service.dart';
import 'package:timetable_maker/utils/name_utils.dart';

import '../helpers/preview_harness.dart';

/// Faculty lists the directory, then everyone else on record as teaching here.
void main() {
  setUpAll(loadPreviewFont);

  Map<String, dynamic> term(String id, Map<String, List<String>> courses) => {
    'term': id,
    'courses': {
      for (final MapEntry(:key, :value) in courses.entries)
        key: {'ic': [value.first], 'instructors': value, 'sections': 2},
    },
  };

  setUp(() {
    CourseHistoryService().seedForTest(
      CourseHistory.fromBundle([
        term('2025-26-2', {
          'CS F211': ['ASHA RAO', 'VIKRAM SEN'],
          'CS F241': ['ASHA RAO'],
          'EEE F241': ['ASHA RAO'],
          'INSTR F241': ['ASHA RAO'],
        }),
        term('2026-27-1', {
          'CS F215': ['ASHA RAO'],
          'ECE F215': ['ASHA RAO'],
          'EEE F215': ['ASHA RAO'],
          'CS F364': ['ASHA RAO'],
        }),
      ]),
    );
    CoursesMasterService().seedForTest([
      for (final (code, title) in [
        ('CS F211', 'DATA STRUCTURES & ALGO'),
        ('CS F215', 'DIGITAL DESIGN'),
        ('ECE F215', 'DIGITAL DESIGN'),
        ('EEE F215', 'DIGITAL DESIGN'),
        ('CS F241', 'MICROPROC & INTERFACING'),
        ('EEE F241', 'MICROPROCESSORS & INTERFACING'),
        ('INSTR F241', 'MICROPROC & INTERFACING'),
        ('CS F364', 'DESIGN & ANALYSIS OF ALGO'),
      ])
        CourseMasterEntry(
          courseCode: code,
          title: readableTitle(title),
          credits: 3,
          type: 'Normal',
        ),
    ]);
    ProfessorScheduleEntry lecture(String code, List<int> hours, List<String> d) =>
        ProfessorScheduleEntry(
          courseCode: code,
          courseTitle: '',
          sectionId: 'L1',
          room: 'F102',
          days: d,
          hours: hours,
        );
    final now = DateTime(2026);
    ProfessorService().seedForTest([
      Professor(
        id: 'p1',
        name: 'Dr. Asha Rao',
        chamber: 'D-207',
        email: 'asha@example.com',
        schedule: [
          lecture('CS F215', const [2], const ['M', 'W', 'F']),
          lecture('ECE F215', const [2], const ['M', 'W', 'F']),
          lecture('EEE F215', const [2], const ['M', 'W', 'F']),
          lecture('CS F364', const [4], const ['T', 'Th']),
        ],
        createdAt: now,
        updatedAt: now,
      ),
    ]);
  });
  tearDown(() {
    CourseHistoryService().seedForTest(CourseHistory.empty);
    ProfessorService().seedForTest(const []);
  });

  test('one person written two ways is one person', () {
    expect(personKey('Dr. Asha Rao'), personKey('RAO  ASHA'));
    expect(personKey('Asha Rao'), isNot(personKey('Asha Sen')));
  });

  for (final (name, brightness) in previewBrightnesses) {
    for (final (device, size) in [
      ('phone', const Size(820, 1500)),
      ('desktop', const Size(2400, 1300)),
    ]) {
      testWidgets('faculty - $device $name', (tester) async {
        usePreviewSurface(tester, size);
        await tester.pumpWidget(
          RepaintBoundary(
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: previewTheme(brightness),
              home: const ProfessorsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        // In the directory once, though the record has them too.
        expect(find.textContaining('Asha Rao'), findsOneWidget);
        // No chamber, so listed only when asked for.
        expect(find.text('Vikram Sen'), findsNothing);
        await tester.ensureVisible(find.text('Everyone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everyone'));
        await tester.pumpAndSettle();
        expect(find.text('Vikram Sen'), findsOneWidget);
        expect(find.text('2 people'), findsOneWidget);
        await capturePreview(tester, 'faculty_${device}_$name');

        await tester.tap(find.text('Dr. Asha Rao'));
        await tester.pumpAndSettle();
        expect(find.text('asha@example.com'), findsOneWidget);
        // Eight codes, but four courses.
        expect(find.text('4 courses over 2 semesters on record'), findsOneWidget);
        expect(find.textContaining('CS, EEE, INSTR F241'), findsOneWidget);
        expect(find.textContaining('CS, ECE, EEE F215  ·  F102'), findsNWidgets(3));
        expect(tester.takeException(), isNull);
        await capturePreview(tester, 'faculty_person_${device}_$name');
      });
    }
  }

  testWidgets('searches by course, and following one can be undone', (
    tester,
  ) async {
    CourseScreen.signedInForTest = false;
    CourseScreen.offeredForTest = const [];
    addTearDown(() {
      CourseScreen.signedInForTest = null;
      CourseScreen.offeredForTest = null;
    });
    usePreviewSurface(tester, const Size(2400, 1300));
    await tester.pumpWidget(const MaterialApp(home: ProfessorsScreen()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'data struct');
    await tester.pump(const Duration(milliseconds: 300));
    // The other has no chamber, and the page says so.
    expect(find.text('1 person'), findsOneWidget);
    await tester.tap(find.text('Show 1 more'));
    await tester.pumpAndSettle();
    expect(find.text('2 people'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'f241');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1 person'), findsOneWidget);

    await tester.tap(find.text('Dr. Asha Rao'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Data Structures & Algorithms'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Data Structures & Algorithms'));
    await tester.pumpAndSettle();
    expect(find.text('Not running this semester.'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Find them'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Find them'), findsNothing);
  });

  testWidgets('a campus with no directory still lists who teaches there', (
    tester,
  ) async {
    ProfessorService().seedForTest(const []);
    usePreviewSurface(tester, const Size(820, 1500));
    await tester.pumpWidget(const MaterialApp(home: ProfessorsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Has a chamber'), findsNothing);
    expect(find.text('Asha Rao'), findsOneWidget);
    expect(find.text('Vikram Sen'), findsNothing);
    await tester.ensureVisible(find.text('Everyone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everyone'));
    await tester.pumpAndSettle();
    expect(find.text('Vikram Sen'), findsOneWidget);
  });
}
