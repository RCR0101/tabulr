import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:timetable_maker/screens/course_guide_screen.dart';
import 'package:timetable_maker/services/data/branch_structure_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/data/student_batch.dart';

import '../helpers/fake_path_provider.dart';
import 'package:timetable_maker/widgets/common/app_dropdown.dart';
import '../helpers/preview_harness.dart';

/// Opens the Course Guide as students of different batches, checks each sees
/// their own first year, and writes a PNG of it.
void main() {
  late Directory tempDir;

  setUpAll(() async {
    await loadPreviewFont();
    tempDir = await Directory.systemTemp.createTemp('course_guide_batch');
    PathProviderPlatform.instance = FakePathProvider(tempDir.path);
    CoursesMasterService().seedForTest([
      for (final (code, title, units, hours) in [
        ('MATH U101', 'Multivariable Calculus', 0.0, 10.0),
        ('CS U111', 'Computational Thinking and Programming', 0.0, 12.0),
        ('MATH F111', 'Mathematics I', 3.0, 0.0),
        ('BIO F110', 'Biology Laboratory', 1.0, 0.0),
        ('CS F213', 'Object Oriented Programming', 4.0, 0.0),
      ])
        CourseMasterEntry(
          courseCode: code,
          title: title,
          credits: units,
          creditHours: hours,
          type: 'Normal',
        ),
    ]);
  });

  tearDown(() => studentBatchForTest = null);
  tearDownAll(() async {
    CoursesMasterService().resetForTest();
    BranchStructureService()
      ..clearCache()
      ..firestoreForTest = null;
    await tempDir.delete(recursive: true);
  });

  Future<void> open(WidgetTester tester, Brightness brightness) async {
    final db = FakeFirebaseFirestore();
    final branches =
        db.collection('reference').doc('branches').collection('data');
    await tester.runAsync(() async {
      await branches.doc('_metadata').set({
        'branches': ['A7'],
        'lastUpdated': '2026-12-18T00:00:00Z',
      });
      await branches.doc('A7').set({
        'branch_code': 'A7',
        'cdcs': {
          '1-1': ['MATH U101', 'CS U111'],
          '2-1': ['CS F213'],
        },
        'by_batch': {
          '2024': {
            '1-1': ['MATH F111', 'BIO F110'],
          },
          '2026': {'2-1': <String>[]},
        },
      });
      BranchStructureService()
        ..clearCache()
        ..firestoreForTest = db;
      // The disk cache is real I/O, which never completes in fake async.
      await BranchStructureService().getAvailableBranches();
    });
    await tester.pumpWidget(MaterialApp(
      theme: previewTheme(brightness),
      home: const CourseGuideScreen(),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, Type dropdown, String option) async {
    await tester.tap(find.byType(dropdown));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(option).last);
    await tester.pumpAndSettle();
  }

  for (final (size, physical) in [
    ('phone', const Size(820, 1800)),
    ('desktop', const Size(2200, 1600)),
  ]) {
    for (final (name, brightness) in previewBrightnesses) {
      testWidgets('each batch sees its own first year - $size $name',
          (tester) async {
        usePreviewSurface(tester, physical);
        studentBatchForTest = 2026;
        await open(tester, brightness);
        await pick(tester, AppDropdown<String>, 'Computer Science');

        // 2026: first year, and a word about the rest instead of old courses.
        expect(find.textContaining('Year 1'), findsWidgets);
        expect(find.text('Year 2 · Semester 1'), findsNothing);
        expect(find.textContaining('once departments publish'), findsOneWidget);
        expect(find.text('2 courses · 22 credit hours'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await capturePreview(tester, 'course_guide_2026_${size}_$name');
      });
    }
  }

  testWidgets('the year from a BITS email picks the chart', (tester) async {
    usePreviewSurface(tester, const Size(2200, 1600));
    studentBatchForTest = 2022;
    await open(tester, Brightness.light);
    expect(find.text('2024 and earlier'), findsOneWidget);
    await pick(tester, AppDropdown<String>, 'Computer Science');

    expect(find.text('Year 2 · Semester 1'), findsOneWidget);
    expect(find.textContaining('once departments publish'), findsNothing);
    await tester.tap(find.text('Year 1 · Semester 1'));
    await tester.pumpAndSettle();
    expect(find.text('MATH F111'), findsOneWidget);
    expect(find.text('2 courses · 4 units'), findsOneWidget);
    expect(find.text('MATH U101'), findsNothing);
    await capturePreview(tester, 'course_guide_2022_desktop_light');

    // Someone checking another batch can switch.
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await pick(tester, AppDropdown<int>, '2026 onwards');
    expect(find.text('Year 2 · Semester 1'), findsNothing);
  });
}
