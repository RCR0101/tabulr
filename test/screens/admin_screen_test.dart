import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/admin_screen.dart';
import 'package:timetable_maker/services/data/acad_drives_service.dart';
import 'package:timetable_maker/services/data/admin_data_service.dart';
import 'package:timetable_maker/services/data/bug_report_service.dart';
import 'package:timetable_maker/services/data/data_freshness_service.dart';

void main() {
  setUp(() {
    final db = FakeFirebaseFirestore();
    AdminDataService().firestoreForTest = db;
    BugReportService().firestoreForTest = db;
    AcadDrivesService().firestoreForTest = db;
    DataFreshnessService.firestoreForTest = db;
  });
  tearDown(() {
    AdminDataService().firestoreForTest = null;
    BugReportService().firestoreForTest = null;
    AcadDrivesService().firestoreForTest = null;
    DataFreshnessService.firestoreForTest = null;
  });

  testWidgets('a half-filled form survives the window changing width', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1400, 6000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: AdminScreen()));
    await tester.pump(const Duration(seconds: 1));

    final year = find.widgetWithText(TextField, 'Academic Year');
    await tester.enterText(year, '2031-2032');
    tester.view.physicalSize = const Size(500, 9000);
    await tester.pump(const Duration(seconds: 1));

    expect(tester.widget<TextField>(year).controller!.text, '2031-2032');
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 6)); // the tour stops trying to start
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  });

  testWidgets('on a phone the forms start folded and open with a tap', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 5000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: AdminScreen()));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Upload Timetables'), findsNothing);
    await tester.tap(find.text('Timetable Upload'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Upload Timetables'), findsOneWidget);
    // A December or January upload is the second semester's booklet.
    final second = const [12, 1, 2, 3, 4, 5, 6].contains(DateTime.now().month);
    expect(find.textContaining(second ? 'Sem 2' : 'Sem 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 6));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  });
}
