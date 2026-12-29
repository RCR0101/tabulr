import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/timetable_storage_service.dart';

import '../helpers/test_data.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

/// A connection that delivers a save, then sends it again or loses the reply.
class _Shaky extends Fake implements FirebaseFirestore {
  _Shaky(this.db);
  final FakeFirebaseFirestore db;
  bool twice = false;
  int losesReplies = 0;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) => db.collection(path);

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> handler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    final first = await db.runTransaction(handler);
    if (losesReplies-- > 0) throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    return twice ? db.runTransaction(handler) : first;
  }
}

void main() {
  late _Shaky line;
  final storage = TimetableStorageService();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final auth = _Auth(), student = _User();
    when(() => student.uid).thenReturn('account');
    when(() => auth.currentUser).thenReturn(student);
    AuthService().authForTest = auth;
    storage.firestoreForTest = line = _Shaky(FakeFirebaseFirestore());
  });
  tearDown(() {
    storage.firestoreForTest = null;
    AuthService().authForTest = null;
  });

  test('a save delivered twice is not mistaken for another device', () async {
    final tt = makeTimetable(courses: [makeCourse()]);
    expect(await storage.saveTimetable(tt), isTrue);
    line.twice = true;
    final edited = tt.copyWith(name: 'Mine', updatedAt: tt.updatedAt.add(const Duration(minutes: 1)));
    expect(await storage.saveTimetable(edited), isTrue);
    // And the one after it still goes through.
    final again = edited.copyWith(name: 'Mine 2', updatedAt: tt.updatedAt.add(const Duration(minutes: 2)));
    expect(await storage.saveTimetable(again), isTrue);
    expect((await storage.getTimetableById(tt.id))!.name, 'Mine 2');
  });

  test('one dropped request is sent again by itself', () async {
    final tt = makeTimetable(courses: [makeCourse()]);
    expect(await storage.saveTimetable(tt), isTrue);
    line.losesReplies = 1;
    final edited = tt.copyWith(name: 'Mine', updatedAt: tt.updatedAt.add(const Duration(minutes: 1)));
    expect(await storage.saveTimetable(edited), isTrue);
    expect((await storage.getTimetableById(tt.id))!.name, 'Mine');
  });

  test('after a lost reply, saving again works', () async {
    final tt = makeTimetable(courses: [makeCourse()]);
    expect(await storage.saveTimetable(tt), isTrue);
    line.losesReplies = 2;
    final edited = tt.copyWith(name: 'Mine', updatedAt: tt.updatedAt.add(const Duration(minutes: 1)));
    expect(await storage.saveTimetable(edited), isFalse); // kept on the device
    final again = tt.copyWith(name: 'Mine 2', updatedAt: tt.updatedAt.add(const Duration(minutes: 2)));
    expect(await storage.saveTimetable(again), isTrue);
    expect((await storage.getTimetableById(tt.id))!.name, 'Mine 2');
  });

  test('a real change elsewhere after a lost reply is still caught', () async {
    final tt = makeTimetable(courses: [makeCourse()]);
    expect(await storage.saveTimetable(tt), isTrue);
    line.losesReplies = 2;
    expect(await storage.saveTimetable(
        tt.copyWith(name: 'Mine', updatedAt: tt.updatedAt.add(const Duration(minutes: 1)))), isFalse);
    final doc = line.db.collection('users').doc(AuthService().userDocId).collection('timetables').doc(tt.id);
    await doc.update({'timetableData.updatedAt': '2030-01-01T00:00:00.000'});
    await expectLater(
      storage.saveTimetable(tt.copyWith(name: 'Mine 2', updatedAt: tt.updatedAt.add(const Duration(minutes: 2)))),
      throwsA(isA<TimetableConflict>()),
    );
  });
}
