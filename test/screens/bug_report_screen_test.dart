import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/screens/bug_report_screen.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/bug_report_service.dart';
import 'package:timetable_maker/services/ui/page_leave_warning_service.dart';
import 'package:timetable_maker/widgets/bug_thread.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

void main() {
  late FakeFirebaseFirestore db;

  Future<void> add(int day, {bool replied = false}) =>
      db.collection(FirestoreCollections.bugReports).doc('r$day').set({
        'authorUid': 'xH',
        'category': 'Other',
        'subCategory': 'r$day',
        'description': 'about $day',
        'status': 'pending',
        'createdAt': Timestamp.fromDate(DateTime(2026, 1, day)),
        if (replied) 'lastAdminReplyAt': Timestamp.fromDate(DateTime(2026, 2)),
      });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const MaterialApp(home: BugReportScreen()));
    await settle(tester);
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final user = _User();
    when(() => user.email).thenReturn('x@hyderabad.bits-pilani.ac.in');
    when(() => user.uid).thenReturn('u');
    final auth = _Auth();
    when(() => auth.currentUser).thenReturn(user);
    AuthService().authForTest = auth;
    BugReportService().firestoreForTest = db = FakeFirebaseFirestore();
  });
  tearDown(() {
    AuthService().authForTest = null;
    BugReportService().firestoreForTest = null;
  });

  final reply = find.descendant(
    of: find.byType(BugThread),
    matching: find.byType(EditableText),
  );

  testWidgets('a half-typed reply stays with its own report', (tester) async {
    addTearDown(tester.view.reset);
    for (var day = 1; day <= 8; day++) {
      await add(day);
    }
    await open(tester);
    await tester.tap(find.text('Conversation').first);
    await settle(tester);
    await tester.enterText(reply, 'for r8');

    await add(9); // sent from another device, so it goes on top
    await settle(tester);
    expect(tester.widget<BugThread>(find.byType(BugThread)).reportId, 'r8');
    expect(tester.widget<EditableText>(reply).controller.text, 'for r8');

    // The first report of the next page takes the same place on screen.
    await tester.tap(find.text('Conversation').first);
    await settle(tester);
    await tester.enterText(reply.first, 'for r9');
    await tester.tap(find.byTooltip('Next'));
    await settle(tester);
    await tester.tap(find.text('Conversation').first);
    await settle(tester);
    expect(tester.widget<EditableText>(reply).controller.text, isEmpty);
    await tester.enterText(reply, 'for r4');
    await tester.tap(find.byTooltip('Previous'));
    await settle(tester);
    expect(find.text('for r4'), findsNothing);
  });

  testWidgets('reading a reply clears its label, here and next time', (tester) async {
    addTearDown(tester.view.reset);
    await add(1, replied: true);
    await open(tester);
    expect(find.text('New reply'), findsOneWidget);
    await tester.tap(find.text('Conversation'));
    await settle(tester);
    await tester.tap(find.text('Hide'));
    await settle(tester);
    expect(find.text('New reply'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(find.text('New reply'), findsNothing);
  });

  testWidgets('a typed report counts as unsaved until it is sent or closed', (tester) async {
    addTearDown(tester.view.reset);
    await open(tester);
    final description = find.byType(TextField).last;
    await tester.enterText(description, 'broken');
    expect(PageLeaveWarningService().hasUnsavedChanges, isTrue);
    await tester.enterText(description, '');
    expect(PageLeaveWarningService().hasUnsavedChanges, isFalse);
    await tester.enterText(description, 'broken');
    await tester.pumpWidget(const SizedBox());
    expect(PageLeaveWarningService().hasUnsavedChanges, isFalse);
  });

  testWidgets('reports that did not load are not called missing', (tester) async {
    addTearDown(tester.view.reset);
    BugReportService().firestoreForTest = _BrokenDb();
    await open(tester);
    expect(find.text("Couldn't load your reports"), findsOneWidget);
    expect(find.text('No reports yet'), findsNothing);
  });
}

class _BrokenDb extends Mock implements FirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) => _Reports();
}

// ignore: subtype_of_sealed_class
class _Reports extends Mock implements CollectionReference<Map<String, dynamic>> {
  @override
  Query<Map<String, dynamic>> where(Object field, {Object? isEqualTo, Object? isNotEqualTo, Object? isLessThan, Object? isLessThanOrEqualTo, Object? isGreaterThan, Object? isGreaterThanOrEqualTo, Object? arrayContains, Iterable<Object?>? arrayContainsAny, Iterable<Object?>? whereIn, Iterable<Object?>? whereNotIn, bool? isNull}) => this;
  @override
  Query<Map<String, dynamic>> orderBy(Object field, {bool descending = false}) => this;
  @override
  Query<Map<String, dynamic>> limit(int limit) => this;
  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({bool includeMetadataChanges = false, ListenSource source = ListenSource.defaultSource}) => Stream.error('offline');
}
