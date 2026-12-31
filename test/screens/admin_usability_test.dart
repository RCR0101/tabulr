import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/admin/bug_tracker_screen.dart';
import 'package:timetable_maker/screens/admin/drive_submissions_screen.dart';
import 'package:timetable_maker/services/data/acad_drives_service.dart';
import 'package:timetable_maker/services/data/bug_report_service.dart';
import 'package:timetable_maker/services/data/config_service.dart';
import 'package:timetable_maker/widgets/admin/semester_dates_section.dart';
import 'package:timetable_maker/widgets/common/app_button.dart';

void main() {
  testWidgets('review actions apply only to explicitly selected drives', (tester) async {
    final db = FakeFirebaseFirestore();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);
    AcadDrivesService().firestoreForTest = db;
    addTearDown(() => AcadDrivesService().firestoreForTest = null);
    for (final i in [1, 2]) {
      await db.doc('acad_drives_submissions/$i').set({
        'title': 'Notes $i',
        'status': 'pending',
        'contributorName': 'Student',
        'submittedBy': 'student@example.org',
      });
    }
    await db.doc('acad_drives_reports/1').set({'status': 'open', 'fileName': 'Physics notes'});
    await tester.pumpWidget(const MaterialApp(home: DriveSubmissionsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Approve selected'), findsNothing);
    await tester.tap(find.text('Reject').first);
    await tester.pumpAndSettle();
    expect(find.text('Reject this drive?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 2 selected'), findsOneWidget);
    await tester.tap(find.text('Select submission').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approve selected'));
    await tester.pumpAndSettle();
    expect(find.text('Approve 1 selected drive?'), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('File Reports'));
    await tester.pumpAndSettle();
    expect(find.text('Physics notes'), findsOneWidget);
    expect(find.text('Mark selected fixed'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final width in [360.0, 320.0]) {
    testWidgets('hidden reports reset attention filter at $width', (tester) async {
      final db = FakeFirebaseFirestore();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, width == 320 ? 640 : 740);
      addTearDown(tester.view.reset);
      BugReportService().firestoreForTest = db;
      addTearDown(() => BugReportService().firestoreForTest = null);
      for (final hidden in [true, false]) {
        await db.doc('bug_reports/$hidden').set({
          'category': 'Courses & Data',
          'subCategory': 'Wrong section timing',
          'description': hidden ? 'Previously hidden' : 'New report',
          'authorEmail': 'student@hyderabad.bits-pilani.ac.in',
          'status': 'pending',
          'hidden': hidden,
          'createdAt': DateTime.now(),
        });
      }
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 640),
              textScaler: TextScaler.linear(width == 320 ? 1.35 : 1),
            ),
            child: const BugTrackerScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Needs a look (1)'));
      await tester.pumpAndSettle();
      expect(find.text('New report'), findsOneWidget);
      await tester.ensureVisible(find.text('Hidden (1)'));
      await tester.tap(find.text('Hidden (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Previously hidden'), findsOneWidget);
      expect(find.text('Needs a look (1)'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('unverified dates stay locked and setup requires review', (tester) async {
    final db = FakeFirebaseFirestore();
    final config = ConfigService()..firestoreForTest = db;
    addTearDown(() => config.firestoreForTest = null);
    final doc = db.doc('reference/app_config');
    Future<void> show() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SemesterDatesSection(key: UniqueKey(), config: Future.value()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    AppButton save() => tester.widget(find.widgetWithText(AppButton, 'Save Dates'));
    await show();
    expect(save().onTap, isNull);
    await doc.set({'current_term': '2026-2027_sem2'});
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(save().onTap, isNull);
    await tester.tap(find.text('I checked all six dates'));
    await tester.pumpAndSettle();
    expect(save().onTap, isNotNull);
    await doc.set({
      'semester_dates': {'semesterStart': '2027-01-01'},
    });
    await show();
    expect(save().onTap, isNull);
    await doc.set({
      'semester_dates': {for (final k in ConfigService.dateKeys) k: '2027-01-02'},
    });
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(save().onTap, isNotNull);
    expect(find.text('I checked all six dates'), findsNothing);
  });
}
