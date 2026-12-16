import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/account_button.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget button) => tester.pumpWidget(
    MaterialApp(home: Scaffold(appBar: AppBar(actions: [button]))),
  );

  testWidgets('signed in: the menu names the account and signs out', (
    tester,
  ) async {
    var signedOut = 0;
    await pump(
      tester,
      AccountButton.signedIn(
        name: 'Aarav',
        email: 'f20240123@hyderabad.bits-pilani.ac.in',
        onSignOut: () => signedOut++,
      ),
    );
    expect(find.text('Sign in'), findsNothing);
    await tester.tap(find.byType(CircleAvatar));
    await tester.pumpAndSettle();
    expect(find.text('f20240123@hyderabad.bits-pilani.ac.in'), findsOneWidget);
    // No profile callback, no Profile row: never a control that does nothing.
    expect(find.text('Profile'), findsNothing);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(signedOut, 1);
  });

  testWidgets('guest: one tap on Sign in', (tester) async {
    var signIn = 0;
    await pump(tester, AccountButton.guest(onSignIn: () => signIn++));
    expect(find.byType(CircleAvatar), findsNothing);
    await tester.tap(find.text('Sign in'));
    expect(signIn, 1);
  });
}
