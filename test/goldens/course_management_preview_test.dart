import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/admin/course_management_screen.dart';
import 'package:timetable_maker/services/data/admin_data_service.dart';
import 'package:timetable_maker/services/data/campus_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';

import '../helpers/preview_harness.dart';

/// The admin's switch between the shared timetable and one curriculum's own.
void main() {
  setUpAll(loadPreviewFont);
  tearDown(() => AdminDataService()
    ..firestoreForTest = null
    ..invalidateAll());

  for (final (name, size) in [
    ('desktop', const Size(1100, 700)),
    ('phone', const Size(390, 700)),
  ]) {
    testWidgets('makes a separate timetable, $name', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final db = FakeFirebaseFirestore();
      AdminDataService()
        ..firestoreForTest = db
        ..invalidateAll();
      final campus = CampusService.campusId;
      await CampusService.metadataDocRef(db, campus).set({'version': 'v1'});
      for (final id in ['CS_F211', 'CS_F212', 'HSS_F222']) {
        await CampusService.timetableRef(db, campus)
            .doc(id)
            .set({'sections': <Object>[], 'total_credits': 3});
      }

      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeService().getLightThemeData(AppTheme.githubDark),
        home: const CourseManagementScreen(isAdminForTest: true),
      ));
      await tester.pumpAndSettle();
      expect(find.text('CS F211'), findsOneWidget);

      await tester.tap(find.text('Everyone (shared)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Joined 2026 onwards').last);
      await tester.pumpAndSettle();
      expect(find.text('Using the shared timetable'), findsOneWidget);
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('course_management_shared_$name.png'));

      await tester.tap(find.text('Make a separate timetable'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Make a copy'));
      await tester.pumpAndSettle();
      expect(find.text('CS F211'), findsOneWidget);
      expect(find.text('Use the shared one'), findsOneWidget);
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('course_management_own_$name.png'));
    });
  }
}
