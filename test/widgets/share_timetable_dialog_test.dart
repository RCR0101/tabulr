import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/timetable_sharing_service.dart';
import 'package:timetable_maker/utils/app_routes.dart';
import 'package:timetable_maker/widgets/share_timetable_dialog.dart';

import '../helpers/test_data.dart';

class _Auth extends Mock implements FirebaseAuth {}

void main() {
  final service = TimetableSharingService();
  setUp(() => AuthService().authForTest = _Auth());
  tearDown(() {
    AuthService().authForTest = null;
    service.firestoreForTest = null;
  });

  testWidgets('a link shows only once it works, and a new one is saved at once', (tester) async {
    final saved = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ShareTimetableDialog(
          timetable: makeTimetable(courses: [makeCourse()]).copyWith(shareId: () => 'first'),
          onNewCode: (code) async => saved.add(code),
        ),
      ),
    ));
    expect(find.text('Copy link'), findsNothing); // still uploading
    // No Firebase yet, so the upload fails.
    await tester.pumpAndSettle();
    expect(find.text('Copy link'), findsNothing);
    expect(find.textContaining('Could not share'), findsOneWidget);

    final db = service.firestoreForTest = FakeFirebaseFirestore();
    Future<List<String>> live() async =>
        [for (final d in (await db.collection('shared_timetables').get()).docs) d.id];
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text(AppRoutes.shareUrl('first')), findsOneWidget);
    expect(find.text('Copy link'), findsOneWidget);
    expect(await live(), ['first']);

    // Twice: the second has to end the link the first one made.
    for (var i = 1; i <= 2; i++) {
      await tester.tap(find.text('Make a new link'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Make a new link').last);
      await tester.pumpAndSettle();
      expect(saved, hasLength(i));
      expect(await live(), [saved.last]);
      expect(find.text(AppRoutes.shareUrl(saved.last)), findsOneWidget);
    }
  });
}
