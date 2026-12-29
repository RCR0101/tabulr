import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/timetable_sharing_service.dart';

import '../helpers/test_data.dart';

class _Auth extends Mock implements FirebaseAuth {
  @override
  User? get currentUser => null;
}

/// The rules refuse any write to a link that has ended (test/rules), so asking
/// for a new one must leave it alone.
void main() {
  test('a new link ends the old one, unless it has ended already', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AuthService().authForTest = _Auth();
    final db = FakeFirebaseFirestore();
    final sharing = TimetableSharingService()..firestoreForTest = db;
    addTearDown(() {
      sharing.firestoreForTest = null;
      AuthService().authForTest = null;
    });
    final shares = db.collection('shared_timetables');
    await shares.doc('live').set({'ownerId': 'me'});
    await shares.doc('ended').set({'revoked': true, 'mark': 1});

    for (final old in ['live', 'ended', 'gone']) {
      final code = await sharing.revokeAndReshare(makeTimetable().copyWith(shareId: () => old));
      expect((await shares.doc(code).get()).data()!['sections'], isNotNull);
    }
    expect((await shares.doc('live').get()).data(), {'revoked': true});
    expect((await shares.doc('ended').get()).data(), {'revoked': true, 'mark': 1});
    expect((await shares.doc('gone').get()).exists, isFalse);
  });
}
