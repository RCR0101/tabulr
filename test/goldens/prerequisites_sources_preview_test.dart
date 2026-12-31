import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:timetable_maker/repositories/prerequisites_repository.dart';
import 'package:timetable_maker/screens/course_screen.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';

import '../helpers/fake_path_provider.dart';
import '../helpers/preview_harness.dart';

/// Opens a course whose published prerequisites and ERP entry disagree, checks
/// both are on screen, and writes a PNG of it.
void main() {
  late Directory tempDir;

  setUp(() {
    CourseScreen.signedInForTest = true;
    CourseScreen.offeredForTest = const [];
  });
  tearDown(() {
    CourseScreen.signedInForTest = null;
    CourseScreen.offeredForTest = null;
  });

  setUpAll(() async {
    await loadPreviewFont();
    tempDir = await Directory.systemTemp.createTemp('prereq_sources_test');
    PathProviderPlatform.instance = FakePathProvider(tempDir.path);
    CoursesMasterService().seedForTest([
      for (final (code, title) in [
        ('CE F243', 'Soil Mechanics'),
        ('CE F311', 'Design of Concrete Structures'),
        ('CE F313', 'Foundation Engineering'),
        ('CE F320', 'Design of Reinforced Concrete Structures'),
        ('CE F343', 'Design of Steel Structures'),
        ('CE F420', 'Introduction to Bridge Engineering'),
      ])
        CourseMasterEntry(
          courseCode: code,
          title: title,
          credits: 3,
          type: 'Normal',
        ),
    ]);
  });
  tearDownAll(() async {
    CoursesMasterService().resetForTest();
    PrerequisitesRepository()
      ..resetInMemoryCache()
      ..firestoreForTest = null;
    await tempDir.delete(recursive: true);
  });

  Map<String, dynamic> group(List<(String, String)> options) => {
        'options': [
          for (final (code, type) in options) {'course_code': code, 'type': type},
        ],
      };

  // The awkward pair: AND against OR, with options of different types.
  final differing = {
    'course_code': 'CE F420',
    'has_prerequisites': true,
    'groups': [
      group([('CE F311', 'co/pre')]),
      group([('CE F343', 'pre')]),
    ],
    'erp_groups': [
      group([('CE F311', 'co/pre'), ('CE F320', 'pre')]),
    ],
  };
  final agreeing = {
    'course_code': 'CE F313',
    'has_prerequisites': true,
    'groups': [
      group([('CE F243', 'pre')]),
    ],
  };

  final nested = {
    'course_code': 'CE F343',
    'has_prerequisites': true,
    'groups': [
      group([('CE F243', 'pre')]),
    ],
  };

  for (final (size, physical) in [
    ('phone', const Size(820, 2300)),
    ('desktop', const Size(2400, 1500)),
  ]) {
    for (final (name, brightness) in previewBrightnesses) {
      testWidgets('both sources are shown - $size $name', (tester) async {
        usePreviewSurface(tester, physical);
        final db = FakeFirebaseFirestore();
        final courses =
            db.collection('reference').doc('prerequisites').collection('courses');
        await tester.runAsync(() async {
          await courses.doc('CE_F420').set(differing);
          await courses.doc('CE_F313').set(agreeing);
          await courses.doc('CE_F343').set(nested);
          PrerequisitesRepository()
            ..resetInMemoryCache()
            ..firestoreForTest = db;
          // Warm the in-memory cache here: the disk tier is real I/O, which
          // never completes inside the fake-async test zone.
          await PrerequisitesRepository().getAllCourses();
        });

        await tester.pumpWidget(MaterialApp(
          theme: previewTheme(brightness),
          home: const CourseScreen(code: 'CE F420'),
        ));
        await tester.pumpAndSettle();
        // Narrow pages keep these in a tab.
        Future<void> openTab() async {
          final tab = find.text('Prerequisites');
          if (tab.evaluate().isEmpty) return;
          await tester.tap(tab.first);
          await tester.pumpAndSettle();
        }

        await openTab();
        // AUGSD's list is the one drawn; the ERP's is a note under it.
        expect(find.text('CE F343'), findsOneWidget);
        expect(find.text('CE F320'), findsNothing);
        expect(find.text('ERP: CE F311 (alongside) or CE F320'), findsOneWidget);
        // CE F343 has a requirement of its own, and opens into it.
        await tester.tap(find.text('Needs 1'));
        await tester.pumpAndSettle();
        expect(find.text('CE F243'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await capturePreview(tester, 'prerequisites_sources_${size}_$name');

        await tester.tap(find.text('CE F243'));
        await tester.pumpAndSettle();
        await openTab();
        expect(find.text('What it opens up'), findsOneWidget);
        expect(find.textContaining('CE F313'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.textContaining('ERP: '), findsOneWidget);
      });
    }
  }
}
