import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/models/cgpa_data.dart';
import 'package:timetable_maker/models/course_type.dart';
import 'package:timetable_maker/screens/cgpa_calculator_screen.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';

import '../helpers/mock_services.dart';
import '../helpers/preview_harness.dart';
import '../helpers/test_service_setup.dart';

SemesterData _semester(String name, List<String?> grades, {double units = 3}) => SemesterData(
  semesterName: name,
  courses: [
    for (final (i, g) in grades.indexed)
      CourseEntry(
        courseCode: 'CS F${name[0]}${name[2]}$i',
        courseTitle: 'Course $i of $name',
        credits: units,
        courseType: CourseType.normal,
        grade: g,
      ),
  ],
);

void main() {
  setUpAll(() {
    registerFallbackValues();
    return loadPreviewFont();
  });
  tearDown(() => CGPACalculatorScreen.controllerForTest = null);

  for (final (name, size) in [
    ('desktop', const Size(2400, 1700)),
    ('tablet', const Size(1500, 1700)),
    ('phone', const Size(780, 1688)),
    ('sideways phone', const Size(1480, 560)),
  ]) {
    testWidgets('semesters can be switched on $name', (tester) async {
      usePreviewSurface(tester, size);
      final cgpa = MockCGPAService();
      when(() => cgpa.listProfiles()).thenAnswer((_) async => const []);
      when(() => cgpa.prefetch()).thenAnswer((_) async {});
      when(() => cgpa.loadAllCGPAData()).thenAnswer(
        (_) async => CGPAData(
          semesters: {
            '1-1': _semester('1-1', ['A', 'B', 'A-', 'B-']),
            '1-2': _semester('1-2', ['B', 'B', 'A']),
          },
        ),
      );
      CGPACalculatorScreen.controllerForTest =
          () => createTestController(cgpaService: cgpa);
      await tester.pumpWidget(
        RepaintBoundary(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeService().getLightThemeData(AppTheme.githubDark),
            home: const CGPACalculatorScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await capturePreview(tester, 'cgpa_page_$name');
      expect(find.text('Course 0 of 1-2'), findsOneWidget); // the latest
      expect(find.text('Import').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      await capturePreview(tester, 'cgpa_import_$name');
      for (final way in ['Performance sheet', 'A timetable', 'Compulsory courses']) {
        expect(find.text(way), findsOneWidget);
      }
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      if (name.endsWith('phone')) {
        await tester.tap(find.byTooltip('Switch semester'));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining(RegExp('^1-1  ')));
      } else {
        await tester.tap(find.text('1-1'));
      }
      await tester.pumpAndSettle();
      expect(find.text('Course 0 of 1-1'), findsOneWidget);
      await tester.ensureVisible(find.text('Add course'));
      await tester.pumpAndSettle();
      expect(find.text('Add course').hitTestable(), findsOneWidget);
      if (!name.endsWith('phone')) {
        expect(find.byTooltip('Remove 1-1'), findsOneWidget);
      }
      // Lets the page's own timers finish.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
    });
  }

  testWidgets('the only semester left offers no delete', (tester) async {
    usePreviewSurface(tester, const Size(2400, 1700));
    final cgpa = MockCGPAService();
    when(() => cgpa.listProfiles()).thenAnswer((_) async => const []);
    when(() => cgpa.prefetch()).thenAnswer((_) async {});
    when(() => cgpa.loadAllCGPAData()).thenAnswer(
      (_) async => CGPAData(semesters: {'1-1': _semester('1-1', ['A'])}),
    );
    CGPACalculatorScreen.controllerForTest = () => createTestController(cgpaService: cgpa);
    await tester.pumpWidget(const MaterialApp(home: CGPACalculatorScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Course 0 of 1-1'), findsOneWidget);
    expect(find.byTooltip('Remove 1-1'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('a phone reaches any semester in one step, in the same order everywhere', (tester) async {
    usePreviewSurface(tester, const Size(780, 1688));
    final cgpa = MockCGPAService();
    when(() => cgpa.listProfiles()).thenAnswer((_) async => const []);
    when(() => cgpa.prefetch()).thenAnswer((_) async {});
    // As the server hands them over: by name, so summers come last.
    final stored = [...SemesterConstants.all]..sort();
    expect(stored.last, 'ST 3');
    when(() => cgpa.loadAllCGPAData()).thenAnswer((_) async => CGPAData(
      semesters: {for (final s in stored) s: _semester(s, ['A', 'B'])},
    ));
    CGPACalculatorScreen.controllerForTest = () => createTestController(cgpaService: cgpa);
    await tester.pumpWidget(RepaintBoundary(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeService().getLightThemeData(AppTheme.githubDark),
        home: const CGPACalculatorScreen(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Course 0 of 5-2'), findsOneWidget);

    await tester.tap(find.byTooltip('Switch semester'));
    await tester.pumpAndSettle();
    await capturePreview(tester, 'cgpa_semester_picker');
    final chips = [
      for (final e in find.byType(ChoiceChip).evaluate())
        ((e.widget as ChoiceChip).label as Text).textSpan!.toPlainText().split('  ').first,
    ];
    expect(chips, SemesterConstants.all);
    for (final chip in find.byType(ChoiceChip).evaluate()) {
      expect(find.byWidget(chip.widget).hitTestable(), findsOneWidget);
    }
    await tester.tap(find.textContaining(RegExp('^1-1  ')));
    await tester.pumpAndSettle();
    expect(find.text('Course 0 of 1-1'), findsOneWidget);

    await tester.tap(find.text('Analysis'));
    await tester.pumpAndSettle();
    expect(find.text('Trends'), findsOneWidget);
    expect(find.text('Reach a target'), findsOneWidget);
    await tester.tap(find.text('SGPA by semester'));
    await tester.pumpAndSettle();
    double y(String s) => tester.getTopLeft(find.text(s)).dy;
    expect(y('ST 1'), inExclusiveRange(y('2-2'), y('3-1')));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('Save keeps every changed semester, not only the one on screen', (tester) async {
    usePreviewSurface(tester, const Size(780, 1688));
    final cgpa = MockCGPAService();
    final saved = <String>[];
    when(() => cgpa.listProfiles()).thenAnswer((_) async => const []);
    when(() => cgpa.prefetch()).thenAnswer((_) async {});
    when(() => cgpa.loadAllCGPAData()).thenAnswer((_) async => CGPAData(
      semesters: {for (final s in ['1-1', '1-2']) s: _semester(s, ['A'])},
    ));
    when(() => cgpa.saveSemesterData(any(), any(), profileId: any(named: 'profileId')))
        .thenAnswer((call) async {
      saved.add(call.positionalArguments.first as String);
      return true;
    });
    final controller = createTestController(cgpaService: cgpa);
    CGPACalculatorScreen.controllerForTest = () => controller;
    await tester.pumpWidget(const MaterialApp(home: CGPACalculatorScreen()));
    await tester.pumpAndSettle();
    controller.updateGrade('1-1', 0, 'B');
    controller.updateGrade('1-2', 0, 'B');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved.toSet(), {'1-1', '1-2'});
    expect(controller.hasUnsavedChanges, isFalse);

    // Also with nothing to keep in the semester on screen.
    saved.clear();
    controller.updateGrade('1-1', 0, 'C');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved, contains('1-1'));
    expect(controller.hasUnsavedChanges, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('a failed load can be retried, and a missing semester opens', (
    tester,
  ) async {
    usePreviewSurface(tester, const Size(2400, 1700));
    final cgpa = MockCGPAService();
    var online = false;
    when(() => cgpa.listProfiles()).thenAnswer((_) async => const []);
    when(() => cgpa.prefetch()).thenAnswer((_) async {});
    when(() => cgpa.loadAllCGPAData()).thenAnswer((_) async {
      if (!online) throw Exception('offline');
      return CGPAData(
        semesters: {
          '1-1': _semester('1-1', ['A']),
          '2-1': _semester('2-1', ['B']),
          '2-2': _semester('2-2', ['B'], units: 1.5),
          '3-1': _semester('3-1', [null]),
        },
      );
    });
    CGPACalculatorScreen.controllerForTest =
        () => createTestController(cgpaService: cgpa);
    await tester.pumpWidget(const MaterialApp(home: CGPACalculatorScreen()));
    await tester.pumpAndSettle();
    online = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('See it by semester'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Units by semester'));
    await tester.pumpAndSettle();
    expect(find.textContaining('7.5 graded units'), findsWidgets);
    expect(find.text('1.5'), findsOneWidget);
    expect(find.text('1 course · 1 pending'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2-1'));
    await tester.pumpAndSettle();
    expect(find.text('Course 0 of 2-1'), findsOneWidget);

    await tester.tap(find.text('Add semester'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semester 1-2'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove 1-2'), findsOneWidget);

    // A semester with no grades has no average yet.
    await tester.tap(find.text('3-1'));
    await tester.pumpAndSettle();
    expect(find.text('—'), findsOneWidget);
    expect(find.text('SGPA —'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\b0\.00')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
