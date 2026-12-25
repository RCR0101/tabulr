import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timetable_maker/models/cgpa_data.dart';
import 'package:timetable_maker/models/course_type.dart';
import 'package:timetable_maker/screens/cgpa_calculator_screen.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';

import '../helpers/mock_services.dart';
import '../helpers/preview_harness.dart';
import '../helpers/test_service_setup.dart';

SemesterData _semester(String name, List<String> grades) => SemesterData(
  semesterName: name,
  courses: [
    for (final (i, g) in grades.indexed)
      CourseEntry(
        courseCode: 'CS F${name[0]}${name[2]}$i',
        courseTitle: 'Course $i of $name',
        credits: 3,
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
      expect(find.text('Course 0 of 1-1'), findsOneWidget);
      if (name == 'phone') {
        await tester.tap(find.byTooltip('Switch semester'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('1-2'));
      await tester.pumpAndSettle();
      expect(find.text('Course 0 of 1-2'), findsOneWidget);
      if (name != 'phone') {
        expect(find.byTooltip('Remove 1-2'), findsOneWidget);
      }
      // Lets the page's own timers finish.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
    });
  }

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
          '2-2': _semester('2-2', ['B']),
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
    await tester.tap(find.text('2-1'));
    await tester.pumpAndSettle();
    expect(find.text('Course 0 of 2-1'), findsOneWidget);

    await tester.tap(find.text('Add semester'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semester 1-2'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove 1-2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
