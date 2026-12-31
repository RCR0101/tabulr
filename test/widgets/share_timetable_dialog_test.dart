import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:timetable_maker/services/data/shared_links.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/widgets/availability_dialog.dart';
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
class _User extends Mock implements User {}

void main() {
  final service = TimetableSharingService();
  setUp(() => AuthService().authForTest = _Auth());
  tearDown(() {
    AuthService().authForTest = null;
    service.firestoreForTest = null;
  });

  test('shared links lists only active owned links including legacy shares', () async {
    final db = FakeFirebaseFirestore();
    final user = _User();
    when(() => user.uid).thenReturn('me');
    when(() => user.email).thenReturn('abc@pilani.bits-pilani.ac.in');
    when(() => AuthService().authForTest!.currentUser).thenReturn(user);
    for (final owner in ['me','abcP','other']) {
      await db.collection('shared_timetables').doc(owner).set({'ownerId':owner, 'name':'A'});
    }
    await db.collection('shared_timetables').doc('gone').set({'revoked':true});
    for (final days in [-1,1]) {
      await db.collection('availability').doc('a-$days').set({'ownerId':'me',
        'expiresAt': Timestamp.fromDate(DateTime.now().add(Duration(days:days)))});
    }
    await db.collection('calendar_feeds').doc('token').set({'owner':'abcP','timetableId':'a'});
    final rows = await SharedLink.load({'a':'Week A'},database:db);
    expect(rows.map((r) => r.id),unorderedEquals(['me','abcP','a-1','token']));
    expect(rows.last.title,'Week A');
    expect(rows.last.url,endsWith('/token.ics'));
  });

  testWidgets('invalid share URLs explain how to fix the input', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: ImportTimetableDialog(),
    )));
    final input = find.byType(TextField);
    await tester.enterText(input, 'https://example.test/wrong/path');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Find it'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a Tabulr timetable link or code.'), findsOneWidget);
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
    await tester.enterText(input, 'new');
    await tester.pumpAndSettle();
    expect(find.text('Enter a Tabulr timetable link or code.'), findsNothing);
  });

  testWidgets('privacy choice comes before publishing on a small phone', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320,640);
    addTearDown(tester.view.reset);
    final week = makeTimetable(courses:[makeCourse()]);
    bool? decision;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (ctx) => TextButton(onPressed: () async {
        decision = await chooseShare(ctx, week);
      }, child: const Text('Share')),
    ))));
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(find.text('Link for signed-in students'), findsOneWidget);
    expect(decision,isNull);
    await tester.ensureVisible(find.text('Full timetable'));
    await tester.tap(find.text('Full timetable'));
    await tester.pumpAndSettle();
    expect(find.text('Link for signed-in students'),findsNothing);
    await tester.tap(find.text('Share full week'));
    await tester.pumpAndSettle();
    expect(decision,isTrue);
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
        [for (final d in (await db.collection('shared_timetables').get()).docs)
          if (d.data()['revoked'] != true) d.id];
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
      final old = i == 1 ? 'first' : saved[i - 2];
      expect((await db.collection('shared_timetables').doc(old).get()).data(), {'revoked': true});
      expect(find.text(AppRoutes.shareUrl(saved.last)), findsOneWidget);
    }
    // Another device still has the original link recorded in the editor.
    final fresh = await service.publish(makeTimetable().copyWith(shareId: () => 'first'));
    expect(fresh, isNot('first'));
    expect((await db.collection('shared_timetables').doc('first').get()).data(), {'revoked': true});
  });
}
