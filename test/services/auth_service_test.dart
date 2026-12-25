import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:mocktail/mocktail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/firebase_bootstrap_options.dart';

void main() {
  group('Firebase bootstrap options', () {
    const configured = FirebaseOptions(
      apiKey: 'key',
      appId: 'app',
      messagingSenderId: 'sender',
      projectId: 'project',
      authDomain: 'project.firebaseapp.com',
    );

    test('uses the same-origin auth domain on web', () {
      final resolved = resolveFirebaseOptions(
        configured,
        isWeb: true,
        authDomain: ' tabulr.net ',
        currentHost: 'TABULR.NET',
      );
      expect(resolved.authDomain, 'tabulr.net');
    });

    test('does not modify native, preview, or unconfigured builds', () {
      expect(
        resolveFirebaseOptions(
          configured,
          isWeb: false,
          authDomain: 'tabulr.net',
        ),
        same(configured),
      );
      expect(
        resolveFirebaseOptions(
          configured,
          isWeb: true,
          authDomain: 'tabulr.net',
          currentHost: 'preview.web.app',
        ),
        same(configured),
      );
      expect(
        resolveFirebaseOptions(configured, isWeb: true, authDomain: ''),
        same(configured),
      );
    });
  });

  test('web sign-in redirects only when the auth domain is this host', () {
    expect(webAuthUsesRedirect('tabulr.net', 'TABULR.NET'), isTrue);
    expect(
      webAuthUsesRedirect('timetable-maker-3c8e0.firebaseapp.com', 'localhost'),
      isFalse,
    );
    expect(webAuthUsesRedirect('tabulr.net', 'project.web.app'), isFalse);
    expect(webAuthUsesRedirect(null, 'tabulr.net'), isFalse);
  });

  test('signing out clears what the page remembers, but only once it worked', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      '${StorageKeys.cgpaDraftPrefix}x': 'draft',
      '${StorageKeys.cgpaTargetPrefix}main': 9.1,
      'keep': 1,
    });
    final auth = _MockAuth();
    var cleared = 0;
    AuthService().authForTest = auth;
    AuthService.onSignedOut = () => cleared++;
    addTearDown(() {
      AuthService().authForTest = null;
      AuthService.onSignedOut = null;
    });

    when(auth.signOut).thenThrow(Exception('offline'));
    await expectLater(AuthService().signOut(), throwsA(isA<AuthFlowException>()));
    expect(cleared, 0);

    when(auth.signOut).thenAnswer((_) async {});
    await AuthService().signOut();
    expect(cleared, 1);
    expect((await SharedPreferences.getInstance()).getKeys(), {'keep'});
  });

  test('campus user ids are derived only for supported BITS domains', () {
    expect(
      AuthService.deriveUserDocId('f20220001@hyderabad.bits-pilani.ac.in'),
      'f20220001H',
    );
    expect(
      AuthService.deriveUserDocId('f20220001@pilani.bits-pilani.ac.in'),
      'f20220001P',
    );
    expect(AuthService.deriveUserDocId('student@example.com'), isNull);
  });

  test('a non-BITS Google account gets an ext_ id keyed on its uid', () {
    User user(String email) {
      final u = _MockUser();
      when(() => u.email).thenReturn(email);
      when(() => u.uid).thenReturn('abc123');
      return u;
    }

    expect(AuthService.docIdFor(user('jane@gmail.com')), 'ext_abc123');
    expect(
      AuthService.docIdFor(user('f20220001@goa.bits-pilani.ac.in')),
      'f20220001G',
    );
    expect(AuthService.docIdFor(null), isNull);
  });
}

class _MockUser extends Mock implements User {}

class _MockAuth extends Mock implements FirebaseAuth {}
