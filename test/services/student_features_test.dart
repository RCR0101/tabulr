import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/data/config_service.dart';
import 'package:timetable_maker/services/data/student_features.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';
import 'package:timetable_maker/widgets/admin/student_feature_switches.dart';

void main() {
  test('all enabled by default, emergency stops also apply to admins', () {
    final access = StudentFeatures();
    for (final feature in StudentFeature.values) {
      expect(access.allows(feature), isTrue);
    }
    access.apply({
      'shared_links_off': true,
      'drive_files_off': true,
      'drive_submissions_off': true,
    });
    for (final admin in [false, true]) {
      access.setAdmin(admin);
      for (final f in [
        StudentFeature.links,
        StudentFeature.sharing,
        StudentFeature.files,
        StudentFeature.zip,
      ]) {
        expect(access.allows(f), isFalse);
      }
      expect(access.allows(StudentFeature.driveSubmissions), admin);
      expect(access.allows(StudentFeature.chamberSuggestions), isTrue);
    }
    access.setAdmin(false);
    access.apply({'sharing_off': true, 'drive_zip_off': true});
    expect(access.allows(StudentFeature.links), isTrue);
    expect(access.allows(StudentFeature.files), isTrue);
    expect(access.allows(StudentFeature.sharing), isFalse);
    expect(access.allows(StudentFeature.zip), isFalse);
  });

  test(
    'campus changes are independent, cached pauses survive a disconnect',
    () {
      final access = StudentFeatures();
      access.apply({
        'updates_pilani_off': true,
        'seating_goa_off': true,
        'degree_audit_hyderabad_off': true,
      }, fromCache: true);
      expect(access.confirmed, isFalse);
      expect(access.allows(StudentFeature.audit, 'hyderabad'), isFalse);
      expect(access.allows(StudentFeature.seating, 'hyderabad'), isTrue);
      expect(access.allows(StudentFeature.updates, 'pilani'), isFalse);
      expect(access.allows(StudentFeature.seating, 'goa'), isFalse);
      access.setAdmin(true);
      expect(access.allows(StudentFeature.audit, 'hyderabad'), isTrue);
      expect(access.paused(StudentFeature.audit, 'hyderabad'), isTrue);
      access.setAdmin(false);
      access.apply({'updates_pilani_off': true});
      access.unavailable();
      expect(access.allows(StudentFeature.updates, 'pilani'), isFalse);
    },
  );

  testWidgets(
    'admin chooses the campus, confirms a pause and restores only that setting',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 2500);
      addTearDown(t.view.reset);
      final db = FakeFirebaseFirestore();
      final config = ConfigService()..firestoreForTest = db;
      final access = StudentFeatures.instance;
      final doc = db.doc('reference/app_config');
      await doc.set({
        'current_term': '2026-2027_sem2',
        'seating_pilani_off': true,
      });
      final sub = config.studentSettings.listen(
        (snapshot) => access.apply(snapshot.data()),
      );
      ToastService.presenter =
          ({required message, required type, actionLabel, onAction, onNever}) {};
      addTearDown(() async {
        await sub.cancel();
        config.firestoreForTest = null;
        ToastService.presenter = null;
        access.apply(null, fromCache: true);
      });
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: StudentFeatureSwitches()),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(Switch), findsNWidgets(9));
      await t.tap(find.text('Goa'));
      await t.pumpAndSettle();
      final seating = find.descendant(
        of: find.byKey(const ValueKey('seating_goa_off')),
        matching: find.byType(Switch),
      );
      await t.tap(seating);
      await t.pumpAndSettle();
      expect(find.text('Turn off Exam seating for Goa?'), findsOneWidget);
      await t.tap(find.text('Turn off'));
      await t.pumpAndSettle();
      expect(access.paused(StudentFeature.seating, 'goa'), isTrue);
      expect(access.paused(StudentFeature.seating, 'hyderabad'), isFalse);
      await t.tap(seating);
      await t.pumpAndSettle();
      final data = (await doc.get()).data()!;
      expect(data['seating_goa_off'], isFalse);
      expect(data['seating_pilani_off'], isTrue);
      expect(data['current_term'], '2026-2027_sem2');
      expect(t.takeException(), isNull);
    },
  );
}
