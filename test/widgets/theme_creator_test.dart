import 'package:timetable_maker/constants/app_constants.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/user_settings.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/theme_selector_widget.dart';

class _Guest extends Mock implements FirebaseAuth {}

void main() {
  final service = ThemeService();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await service.initialize();
  });

  test(
    'edits refresh both modes and survive restart and account round trip',
    () async {
      const pair = (primary: Color(0xff1866ab), accent: Color(0xfff55217));
      const first = (
        id: 'a',
        name: 'Aurora 🌙',
        seeds: ThemeService.defaultSeeds,
      );
      const second = (id: 'b', name: 'Aurora 🌙', seeds: pair);
      await service.applyCustom(first);
      final old = service.getDarkThemeData(AppTheme.custom);
      await service.applyCustom(second);
      expect(service.getDarkThemeData(AppTheme.custom), isNot(same(old)));
      await service.initialize();
      expect(service.activeCustom, second);
      expect(service.savedThemes, [second, first]);
      final user = UserSettings.defaultSettings('test').copyWith(
        savedThemes: service.savedThemes,
        themeVariant: AppTheme.custom,
      );
      expect(UserSettings.fromJson(user.toJson()).savedThemes, [second, first]);
      await service.applyCustom((id: 'a', name: 'Sunrise', seeds: pair));
      expect(service.savedThemes, hasLength(2));
      expect(service.currentName, 'Sunrise');
      await service.removeCustom('b');
      expect(service.currentName, 'Sunrise');
      await service.removeCustom('a');
      await service.initialize();
      expect(service.currentTheme, AppTheme.tabulr);
      expect(service.savedThemes, isEmpty);
    },
  );

  test('legacy pair survives local and account migration', () async {
    const legacy = '006644,EEDA88';
    SharedPreferences.setMockInitialValues({
      StorageKeys.themeSeeds: legacy,
      StorageKeys.selectedThemeName: 'custom',
    });
    await service.initialize();
    expect(service.currentName, 'My theme');
    final data =
        UserSettings.defaultSettings('test').toJson()
          ..remove('savedThemes')
          ..['themeSeeds'] = legacy;
    expect(UserSettings.fromJson(data).savedThemes, service.savedThemes);
    await service.removeCustom('original');
    await service.initialize();
    expect(service.savedThemes, isEmpty);
  });

  testWidgets('phone previews both colours and cancels without applying', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 760);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ThemeSelectorWidget())),
    );
    await tester.tap(find.text('Create theme'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('theme-hex')), 'oops');
    await tester.pump();
    expect(find.text('Enter six hex digits'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('theme-hex')), '#006644');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Accent'));
    await tester.tap(find.text('Accent'));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('theme-hex')), 'EEDA88');
    await tester.tap(find.byTooltip('Preview dark mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(service.savedThemes, isEmpty);
    expect(service.currentTheme, AppTheme.tabulr);
  });

  testWidgets('save applies both picks and makes the theme editable', (
    tester,
  ) async {
    AuthService().authForTest = _Guest();
    addTearDown(() => AuthService().authForTest = null);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ThemeSelectorWidget())),
    );
    await tester.tap(find.text('Create theme'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('theme-name')),
      '  Dusk  ',
    );
    await tester.enterText(find.byKey(const ValueKey('theme-hex')), '#006644');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Accent'));
    await tester.tap(find.text('Accent'));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('theme-hex')), 'EEDA88');
    await tester.pump();
    await tester.tap(find.text('Save & apply'));
    await tester.pumpAndSettle();
    expect(service.currentTheme, AppTheme.custom);
    expect(encodeSeeds(service.activeCustom!.seeds), '006644,EEDA88');
    expect(find.byTooltip('Edit Dusk'), findsOneWidget);
    await tester.tap(find.text('Create theme'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('theme-name')), 'Ocean');
    await tester.pump();
    await tester.tap(find.text('Save & apply'));
    await tester.pumpAndSettle();
    expect(service.currentName, 'Ocean');
    await tester.tap(find.text('Dusk'));
    await tester.pumpAndSettle();
    expect(service.currentName, 'Dusk');
    await tester.tap(find.byTooltip('Edit Dusk'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('theme-name')),
      'Midnight',
    );
    await tester.pump();
    await tester.tap(find.text('Save & apply'));
    await tester.pumpAndSettle();
    expect(service.currentName, 'Midnight');
    expect(service.savedThemes.length, 2);
    await tester.tap(find.byTooltip('Edit Midnight'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete theme'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(service.currentTheme, AppTheme.tabulr);
    expect(service.savedThemes.single.name, 'Ocean');
  });

  test(
    'neutral and identical seeds keep readable text and distinct courses',
    () {
      for (final seed in [
        Colors.white,
        Colors.black,
        const Color(0xffffff00),
      ]) {
        for (final mode in Brightness.values) {
          final data = service.preview((primary: seed, accent: seed), mode);
          final ink = data.colorScheme.primary.computeLuminance() + .05;
          final surface = data.colorScheme.surface.computeLuminance() + .05;
          expect(
            ink > surface ? ink / surface : surface / ink,
            greaterThanOrEqualTo(4.5),
          );
          expect(
            data.extension<TimetableTheme>()!.accents.toSet(),
            hasLength(10),
          );
        }
      }
    },
  );
}
