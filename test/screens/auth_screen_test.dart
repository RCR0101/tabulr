import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/screens/auth_screen.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/app_routes.dart';

void main() {
  Future<void> pumpAuth(
    WidgetTester tester, {
    required Future<AuthSignInResult> Function() signIn,
    required Future<void> Function() guest,
    Size size = const Size(390, 844),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeService().getLightThemeData(AppTheme.githubDark),
        home: AuthScreen(signInWithGoogle: signIn, continueAsGuest: guest),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a returning guest is told their timetable is still here', (tester) async {
    Future<void> visit() => pumpAuth(tester,
        signIn: () async => AuthSignInResult.signedIn, guest: () async {});
    SharedPreferences.setMockInitialValues({});
    await visit();
    expect(find.textContaining('still saved'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    SharedPreferences.setMockInitialValues({StorageKeys.userTimetablesList: ['1']});
    await visit();
    expect(find.textContaining('still saved'), findsOneWidget);
  });

  for (final size in [const Size(320, 640), const Size(1200, 800)]) {
    testWidgets('auth layout is usable at ${size.width}', (tester) async {
      await pumpAuth(
        tester,
        size: size,
        signIn: () async => AuthSignInResult.signedIn,
        guest: () async {},
      );

      expect(find.text('Sign in with Google'), findsOneWidget);
      expect(find.text('Continue as Guest'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [const Size(320, 640), const Size(1200, 800)]) {
    testWidgets('a shared link says how to open it at ${size.width}',
        (tester) async {
      addTearDown(() => AppRoutes.pendingShareCode = null);
      // Positive control: an ordinary visit has no notice.
      AppRoutes.pendingShareCode = null;
      await pumpAuth(tester,
          size: size,
          signIn: () async => AuthSignInResult.signedIn,
          guest: () async {});
      expect(find.byKey(const ValueKey('shared-link-notice')), findsNothing);

      AppRoutes.pendingShareCode = 'b3c1d2e4-0000-4000-8000-000000000000';
      await tester.pumpWidget(const SizedBox());
      await pumpAuth(tester,
          size: size,
          signIn: () async => AuthSignInResult.signedIn,
          guest: () async {});
      expect(find.text('Sign in to open this timetable'), findsOneWidget);
      expect(find.text('Explore without opening this link'), findsOneWidget);
      expect(find.text('Continue to Tabulr'), findsNothing);
      expect(find.textContaining("Guest mode can't open"), findsOneWidget);
      expect(find.text('Sign in with Google'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('guest progress does not make Google appear to be signing in', (
    tester,
  ) async {
    final guest = Completer<void>();
    await pumpAuth(
      tester,
      signIn: () async => AuthSignInResult.signedIn,
      guest: () => guest.future,
    );

    await tester.tap(find.byKey(const ValueKey('guest-sign-in-button')));
    await tester.pump();

    expect(find.text('Opening Tabulr…'), findsOneWidget);
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(find.text('Signing in…'), findsNothing);

    guest.complete();
    await tester.pumpAndSettle();
    expect(find.text('Continue as Guest'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Google progress leaves the guest action accurately labelled', (
    tester,
  ) async {
    final signIn = Completer<AuthSignInResult>();
    await pumpAuth(tester, signIn: () => signIn.future, guest: () async {});

    await tester.tap(find.byKey(const ValueKey('google-sign-in-button')));
    await tester.pump();

    expect(find.text('Signing in…'), findsOneWidget);
    expect(find.text('Continue as Guest'), findsOneWidget);
    expect(find.text('Opening Tabulr…'), findsNothing);

    signIn.complete(AuthSignInResult.signedIn);
    await tester.pumpAndSettle();
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
