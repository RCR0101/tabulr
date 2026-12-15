// Writes PNGs of the login screen at real viewport sizes; asserts nothing.
// Material icons render as boxes here (no icon font in flutter test).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/auth_screen.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';

void main() {
  setUpAll(() async {
    final data = File('assets/fonts/Inter.ttf').readAsBytesSync();
    await (FontLoader('Inter')..addFont(Future.value(ByteData.view(data.buffer))))
        .load();
  });

  const sizes = {
    'phone': Size(390, 844),
    'laptop': Size(1366, 768),
    'desktop': Size(1440, 900),
  };
  for (final entry in sizes.entries) {
    for (final (mode, brightness) in [
      ('light', Brightness.light),
      ('dark', Brightness.dark),
    ]) {
      testWidgets('auth ${entry.key} $mode', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = entry.value;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final base = brightness == Brightness.light
            ? ThemeService().getLightThemeData(AppTheme.githubDark)
            : ThemeService().getDarkThemeData(AppTheme.githubDark);
        await tester.pumpWidget(RepaintBoundary(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: base.copyWith(
                textTheme: base.textTheme.apply(fontFamily: 'Inter')),
            home: AuthScreen(
              signInWithGoogle: () async => AuthSignInResult.signedIn,
              continueAsGuest: () async {},
            ),
          ),
        ));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final boundary =
              tester.firstRenderObject(find.byType(RepaintBoundary));
          final image = await (boundary as dynamic).toImage(pixelRatio: 1.0);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File('test/goldens/auth_${entry.key}_$mode.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      });
    }
  }
}
