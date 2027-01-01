import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/models/user_settings.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/user_settings_service.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = UserSettingsService();
  late FakeFirebaseFirestore db;
  late DocumentReference<Map<String, dynamic>> doc;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final user = _User();
    when(() => user.email).thenReturn('x@hyderabad.bits-pilani.ac.in');
    when(() => user.uid).thenReturn('u');
    final auth = _Auth();
    when(() => auth.currentUser).thenReturn(user);
    AuthService().authForTest = auth;
    db = FakeFirebaseFirestore();
    service.firestoreForTest = db;
    doc = db
        .collection(FirestoreCollections.users)
        .doc('xH')
        .collection(FirestoreCollections.settings)
        .doc(FirestoreCollections.preferences);
    await service.clearSettings();
  });
  tearDown(() {
    AuthService().authForTest = null;
    service.firestoreForTest = null;
    ToastService.presenter = null;
  });

  /// A Firestore that fails every 'read' or 'write'.
  FakeFirebaseFirestore refusing(String what) => FakeFirebaseFirestore(
    securityRules: '''
service cloud.firestore {
  match /databases/{database}/documents {
    match /{document=**} {
      allow ${what == 'read' ? 'write' : 'read'};
    }
  }
}''',
  );

  Future<Map<String, dynamic>> stored() async => (await doc.get()).data()!;

  test("a save leaves another device's changes alone", () async {
    await service.initializeSettings(force: true); // first time: writes it all
    expect((await stored())['acadDriveBookmarks'], isEmpty);
    await doc.update({'acadDriveBookmarks': ['from-phone']});

    await service.updateSortOrder(TimetableListSortOrder.alphabeticalAsc);
    expect(await stored(), containsPair('acadDriveBookmarks', ['from-phone']));
    expect((await stored())['sortOrder'], '${TimetableListSortOrder.alphabeticalAsc}');
  });

  test('named themes and selection survive an account reload', () async {
    await service.initializeSettings(force: true);
    const themes = [
      (id: '2', name: 'Dawn', seeds: ThemeService.defaultSeeds),
      (id: '1', name: 'Dusk', seeds: ThemeService.defaultSeeds),
    ];
    await service.updateThemeVariant(AppTheme.custom, themes: themes);
    await service.clearSettings();
    await service.initializeSettings(force: true);
    expect(service.userSettings!.savedThemes, themes);
    expect(service.themeVariant, AppTheme.custom);
    await service.updateThemeVariant(AppTheme.tabulr, themes: []);
    expect((await stored())['savedThemes'], isEmpty);
  });

  test('clearing the main timetable reaches the account', () async {
    await service.initializeSettings(force: true);
    await service.setDefaultTimetable('t1');
    expect((await stored())['defaultTimetableId'], 't1');
    await service.setDefaultTimetable('');
    expect((await stored()).containsKey('defaultTimetableId'), isFalse);
  });

  test('a change that failed to save goes up with the next one', () async {
    await service.initializeSettings(force: true);
    service.firestoreForTest = refusing('write');
    await service.toggleStarredCourse('CS F211');
    service.firestoreForTest = db;
    await service.updateThemeMode(AppThemeMode.dark);
    expect((await stored())['starredCourses'], ['CS F211']);
  });

  test('a bookmark is refused, not faked, while the settings are missing', () async {
    service.firestoreForTest = refusing('read');
    final said = <String>[];
    ToastService.presenter =
        ({required message, required type, actionLabel, onAction, onNever}) => said.add(message);
    await service.toggleAcadDriveBookmark('f1');
    expect(service.isAcadDriveBookmarked('f1'), isFalse);
    expect(said, hasLength(1));
  });
}
