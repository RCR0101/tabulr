import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/admin_screen.dart';
import 'package:timetable_maker/services/data/acad_drives_service.dart';
import 'package:timetable_maker/services/data/admin_data_service.dart';
import 'package:timetable_maker/services/data/bug_report_service.dart';
import 'package:timetable_maker/services/data/data_freshness_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import '../helpers/preview_harness.dart';
/// The whole admin dashboard on a computer, a tablet and a phone.
void main() {
  setUpAll(loadPreviewFont);
  for (final (n, size) in [('pc', const Size(2400, 3400)), ('phone', const Size(780, 4600)), ('tablet', const Size(1700, 4600))]) {
    testWidgets('render admin dashboard - $n', (t) async {
    final db = FakeFirebaseFirestore();
    await db.doc('campuses/hyderabad/metadata/current').set({'uploadedAt': '2026-12-24T09:04:11Z'});
    for (final c in ['pilani', 'goa']) {
      await db.doc('campuses/$c/metadata/current').set({'uploadedAt': '2026-07-30T09:04:11Z'});
    }
    AdminDataService().firestoreForTest = db; BugReportService().firestoreForTest = db; AcadDrivesService().firestoreForTest = db; DataFreshnessService.firestoreForTest = db;
    usePreviewSurface(t, size);
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: ThemeService().getLightThemeData(AppTheme.githubDark), home: const AdminScreen()));
    await t.pump(const Duration(seconds: 2)); await t.pump(const Duration(seconds: 2));
    await capturePreview(t, 'admin_dashboard_$n', boundaryFinder: find.byType(RepaintBoundary).first);
    await t.pump(const Duration(seconds: 8)); for (var i = 0; i < 30; i++) { await t.pump(const Duration(milliseconds: 200)); }
    });
  }
}
