import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/main.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/user_settings_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/services/data/server_reads.dart';
import 'package:timetable_maker/utils/app_routes.dart';

import '../helpers/fake_path_provider.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

void main() {
  // ignore: close_sinks (closed in tearDown)
  late StreamController<User?> events;
  late _Auth auth;
  final user = _User();

  setUp(() {
    installFakePathProvider('auth_wrapper');
    SharedPreferences.setMockInitialValues({StorageKeys.isAuthenticated: true});
    when(() => user.email).thenReturn('x@hyderabad.bits-pilani.ac.in');
    when(() => user.uid).thenReturn('u');
    events = StreamController<User?>.broadcast();
    auth = _Auth();
    when(() => auth.currentUser).thenReturn(null);
    when(auth.authStateChanges).thenAnswer((_) => events.stream);
    AuthService().authForTest = auth;
  });
  tearDown(() {
    events.close();
    AuthService().authForTest = null;
    AuthService.onSignedOut = null;
    UserSettingsService().firestoreForTest = null;
  });

  // No pumping: the signed-in app itself is not what these are about.
  Future<void> wait(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.idle();
    }
  }

  testWidgets('signing out in another tab clears this one', (tester) async {
    var cleared = 0;
    AuthService.onSignedOut = () => cleared++;
    await tester.pumpWidget(const MaterialApp(home: AuthWrapper()));
    await wait(tester);
    events.add(user);
    await wait(tester);
    events.add(null);
    await wait(tester);
    expect(cleared, 1);

    // Nobody was signed in yet: nothing to forget.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const MaterialApp(home: AuthWrapper()));
    await wait(tester);
    events.add(null);
    await wait(tester);
    expect(cleared, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('pages of the last account close when it leaves, or another takes over', (tester) async {
    final other = _User();
    when(() => other.email).thenReturn('y@hyderabad.bits-pilani.ac.in');
    when(() => other.uid).thenReturn('v');
    for (final next in [null, other]) {
      await tester.pumpWidget(MaterialApp(navigatorKey: AppRoutes.navigatorKey, home: const AuthWrapper()));
      await wait(tester);
      events.add(user);
      await wait(tester);
      final navigator = AppRoutes.navigatorKey.currentState!;
      navigator.push(MaterialPageRoute<void>(builder: (_) => const Text('My timetable')));
      expect(navigator.canPop(), isTrue);
      events.add(user); // the same account again closes nothing
      await wait(tester);
      expect(navigator.canPop(), isTrue);
      events.add(next);
      await wait(tester);
      expect(navigator.canPop(), isFalse, reason: 'next: $next');
      await tester.pumpWidget(const SizedBox());
    }
  });

  // On a shaky connection, "Create new timetable" was left with dead buttons.
  testWidgets('a recovered connection waits for an open pop-up', (tester) async {
    await tester.pumpWidget(MaterialApp(navigatorKey: AppRoutes.navigatorKey, home: const AuthWrapper()));
    await wait(tester);
    // Signed in only while asking which page would be shown, so it never builds.
    Key? page() {
      when(() => auth.currentUser).thenReturn(user);
      final element = tester.element<StatefulElement>(find.byType(AuthWrapper, skipOffstage: false));
      // ignore: invalid_use_of_protected_member
      final key = element.state.build(element).key;
      when(() => auth.currentUser).thenReturn(null);
      return key;
    }

    final before = page();
    final navigator = AppRoutes.navigatorKey.currentState!;
    showDialog<void>(context: navigator.context, builder: (_) => const Text('Create new timetable'));
    await tester.pump(const Duration(seconds: 1));
    ConnectionWatch.recovered.value++;
    await wait(tester);
    await tester.pump(const Duration(seconds: 5));
    await wait(tester);
    expect(page(), before);
    navigator.pop();
    await tester.pump(const Duration(seconds: 1));
    await wait(tester);
    expect(page(), isNot(before));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("settings that didn't load don't reset the theme", (tester) async {
    UserSettingsService().firestoreForTest = FakeFirebaseFirestore(
      securityRules: 'service cloud.firestore {\n  match /databases/{database}/documents {\n  }\n}',
    );
    final chosen = AppTheme.values.firstWhere((t) => t != AppTheme.githubDark);
    await ThemeService().setTheme(chosen);
    await tester.pumpWidget(const MaterialApp(home: AuthWrapper()));
    await wait(tester);
    when(() => auth.currentUser).thenReturn(user);
    events.add(user);
    await wait(tester);
    expect(UserSettingsService().userSettings, isNotNull); // the stand-in
    expect(UserSettingsService().isReady, isFalse);
    expect(ThemeService().currentTheme, chosen);
    when(() => auth.currentUser).thenReturn(null);
    await tester.pumpWidget(const SizedBox());
    await UserSettingsService().clearSettings();
  });
}
