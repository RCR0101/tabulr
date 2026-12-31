import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/models/user_profile.dart';
import 'package:timetable_maker/screens/profile_screen.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/profile_service.dart';
import 'package:timetable_maker/services/data/student_batch.dart';
import 'package:timetable_maker/widgets/auto_load_cdc_dialog.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

void main() {
  testWidgets('a profile that did not load is not shown as an empty form', (tester) async {
    final user = _User();
    when(() => user.email).thenReturn('x@hyderabad.bits-pilani.ac.in');
    when(() => user.uid).thenReturn('u');
    final auth = _Auth();
    when(() => auth.currentUser).thenReturn(user);
    AuthService().authForTest = auth;
    final service = ProfileService()..invalidateCache();
    addTearDown(() {
      AuthService().authForTest = null;
      service.firestoreForTest = null;
      service.invalidateCache();
    });
    service.firestoreForTest = FakeFirebaseFirestore(
      securityRules: 'service cloud.firestore {\n  match /databases/{database}/documents {\n  }\n}',
    );
    // Everything else that reads the profile still gets an empty one.
    expect(await service.load(), same(UserProfile.empty));

    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
    await settle();
    expect(find.text('Save profile'), findsNothing);
    expect(find.text("Couldn't load your profile"), findsOneWidget);

    final db = FakeFirebaseFirestore();
    final DocumentReference<Map<String, dynamic>> doc = db
        .collection(FirestoreCollections.users)
        .doc('xH')
        .collection(FirestoreCollections.profile)
        .doc(FirestoreCollections.data);
    await doc.set({'studentId': '2023A7PS0100H'});
    service.firestoreForTest = db;
    await tester.tap(find.text('Try again'));
    await settle();
    expect(find.text('2023A7PS0100H'), findsOneWidget);
    expect(find.text('Dual degree'), findsOneWidget);
    expect(find.text('Curriculum batch'), findsOneWidget);
    expect(find.text('Save profile'), findsOneWidget);

    // The year comes from the ID until another is picked, and pages follow it.
    expect(find.text('2024 and earlier'), findsOneWidget);
    expect(currentStudentBatch(), 2023);
    Future<void> save() async {
      await tester.ensureVisible(find.text('Save profile'));
      await tester.tap(find.text('Save profile'));
      await settle();
    }

    await save();
    expect((await doc.get()).data()!['joinYear'], isNull);
    await tester.ensureVisible(find.text('2024 and earlier'));
    await tester.tapAt(tester.getCenter(find.text('2024 and earlier')));
    await settle();
    await tester.tap(find.text('2025').last);
    await settle();
    await save();
    expect((await doc.get()).data()!['joinYear'], 2025);
    expect(clampedStudentBatch(), 2025);

    // With a degree saved, adding compulsory courses only asks for a semester.
    await service.save(const UserProfile(primaryBranch: 'A7', joinYear: 2025));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: AutoLoadCDCSelector(onSelected: (_) {}))),
    ));
    await settle();
    expect(find.text('Joined 2025'), findsOneWidget);
    expect(find.text('Semester'), findsOneWidget);
    expect(find.text('Second branch and joining year'), findsNothing);
    await tester.tap(find.text('Change'));
    await settle();
    expect(find.text('Second branch (optional)'), findsNothing);
    await tester.tap(find.text('Second branch and joining year'));
    await settle();
    expect(find.text('Second branch (optional)'), findsOneWidget);
  });
}
