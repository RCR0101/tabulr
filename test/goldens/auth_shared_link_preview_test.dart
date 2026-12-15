import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/auth_screen.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/utils/app_routes.dart';

import '../helpers/preview_harness.dart';

/// Renders the sign-in page as someone who opened a shared timetable link sees
/// it. Writing the PNG is the point; nothing is asserted here.
void main() {
  setUpAll(loadPreviewFont);
  tearDown(() => AppRoutes.pendingShareCode = null);

  for (final (name, brightness) in previewBrightnesses) {
    for (final (layout, size) in [
      ('phone', const Size(820, 1700)),
      ('desktop', const Size(2400, 1600)),
    ]) {
      testWidgets('auth shared link $layout — $name', (tester) async {
        usePreviewSurface(tester, size);
        AppRoutes.pendingShareCode = 'b3c1d2e4-0000-4000-8000-000000000000';
        await tester.pumpWidget(RepaintBoundary(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: previewTheme(brightness),
            home: AuthScreen(
              signInWithGoogle: () async => AuthSignInResult.signedIn,
              continueAsGuest: () async {},
            ),
          ),
        ));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'auth_shared_link_${layout}_$name');
      });
    }
  }
}
