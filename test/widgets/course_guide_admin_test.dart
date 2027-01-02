import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/admin/course_guide_management_screen.dart';
import 'package:timetable_maker/services/data/branch_structure_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/widgets/common/app_dropdown.dart';
import 'package:timetable_maker/widgets/common/app_toast.dart';

void main() {
  tearDown(() {
    CourseGuideManagementScreen.adminForTest = false;
    BranchStructureService()
      ..firestoreForTest = null
      ..clearCache();
    CoursesMasterService().resetForTest();
  });

  testWidgets('a batch semester is split off and handed back, the shared '
      'chart untouched', (tester) async {
    tester.view.physicalSize = const Size(1400, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    CoursesMasterService().seedForTest([
      CourseMasterEntry(
        courseCode: 'CS F211',
        title: 'Data Structures and Algorithms',
        credits: 4,
        type: 'Normal',
      ),
    ]);
    final db = FakeFirebaseFirestore();
    final branch = db
        .collection('reference')
        .doc('branches')
        .collection('data')
        .doc('A7');
    await branch.set({
      'branch_code': 'A7',
      'cdcs': {
        '2-1': ['CS F211'],
      },
      'dels': <String>[],
      'huels': <String>[],
      'by_batch': {
        '2026': {'2-1': <String>[]},
      },
    });
    CourseGuideManagementScreen.adminForTest = true;
    BranchStructureService().firestoreForTest = db;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            AppToast.init(context); // as AppShell does
            return const CourseGuideManagementScreen();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AppDropdown<String>));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'A7');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('A7 - ').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('CS F211'), findsWidgets);

    await tester.tap(find.text('Joined 2026 onwards'));
    await tester.pumpAndSettle();
    expect(find.textContaining('CS F211'), findsNothing);
    await tester.tap(find.text('Use shared'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Joined 2025'));
    await tester.pumpAndSettle();
    // 1-1, 1-2, 2-1: the third semester down.
    await tester.tap(find.text('Change for this batch').at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hyderabad only'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change for this campus').at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final saved = (await branch.get()).data()!;
    expect(saved['cdcs'], {
      '2-1': ['CS F211'],
    });
    expect(saved['by_batch'], {
      '2025': {
        '2-1': ['CS F211'],
      },
    });
    expect(saved['by_campus'], {
      'hyderabad': {
        '2-1': ['CS F211'],
      },
    });
    await tester.pump(const Duration(seconds: 5));
  });
}
