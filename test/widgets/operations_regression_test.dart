import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/service_status_screen.dart';
import 'package:timetable_maker/services/data/data_freshness_service.dart';
import 'package:timetable_maker/widgets/admin/archive_section.dart';
import 'package:timetable_maker/widgets/common/app_button.dart';

void main() {
  testWidgets('only consecutive academic years reach archive confirmation', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ArchiveSection(config: Future.value()),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    if (find.byType(TextField).evaluate().isEmpty) {
      await t.tap(find.text('Archive Timetables'));
      await t.pumpAndSettle();
    }
    final action = find.widgetWithText(AppButton, 'Archive timetables');
    for (final year in ['2026', '2026-2026', '2026-2028', '2026-2025']) {
      await t.enterText(find.byType(TextField), year);
      await t.pump();
      expect(t.widget<AppButton>(action).onTap, isNull);
      expect(find.textContaining('Enter consecutive years'), findsOneWidget);
    }
    await t.enterText(find.byType(TextField), '2026-2027');
    await t.pump();
    expect(t.widget<AppButton>(action).onTap, isNotNull);
    await t.ensureVisible(action);
    await t.tap(action);
    await t.pumpAndSettle();
    expect(find.text('Archive Semester 1 of 2026-2027?'), findsOneWidget);
    expect(find.textContaining('including undated ones'), findsOneWidget);
    expect(find.textContaining('Opens Semester 2 of 2026-2027'), findsWidgets);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
  });

  testWidgets('service status can retry after unavailable checks', (t) async {
    DataFreshnessService.firestoreForTest = FakeFirebaseFirestore();
    addTearDown(() => DataFreshnessService.firestoreForTest = null);
    await t.pumpWidget(const MaterialApp(home: ServiceStatusScreen()));
    await t.pumpAndSettle();
    expect(find.textContaining('Last checked'), findsOneWidget);
    final retry = find.text('Check again');
    await t.scrollUntilVisible(retry, 180);
    await t.tap(retry);
    await t.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await t.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await t.drag(find.byType(ListView), const Offset(0, 650));
    await t.pumpAndSettle();
    expect(find.textContaining('Last checked'), findsOneWidget);
  });
}
