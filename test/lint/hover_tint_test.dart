import 'dart:io';
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/common/app_tappable.dart';
import 'package:timetable_maker/widgets/common/tabulr_surface.dart';

void main() {
  test('hover colour comes from the theme, not from each widget', () {
    final own = RegExp(r'\b(hoverColor|overlayColor|splashColor):');
    // The palette highlights the selected row itself, for mouse and keyboard.
    const palette = {'command_palette.dart', 'palette_results.dart'};
    bool overridesTint(File file) {
      final source = file.readAsStringSync();
      return own.hasMatch(palette.contains(file.uri.pathSegments.last)
          ? source.replaceAll('hoverColor: Colors.transparent,', '')
          : source);
    }
    final offenders = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            !f.path.endsWith('theme_service.dart') &&
            overridesTint(f))
          f.path,
    ];
    expect(offenders, isEmpty);
  });

  testWidgets('buttons, cards and tap areas share one tint', (tester) async {
    final theme = ThemeService().getLightThemeData(AppTheme.githubDark);
    final hovered = {WidgetState.hovered};
    for (final style in [
      theme.iconButtonTheme.style,
      theme.textButtonTheme.style,
      theme.outlinedButtonTheme.style,
      theme.elevatedButtonTheme.style,
      theme.menuButtonTheme.style,
      theme.segmentedButtonTheme.style,
    ]) {
      expect(style!.overlayColor!.resolve(hovered), theme.hoverColor);
    }
    expect(theme.tabBarTheme.overlayColor!.resolve(hovered), theme.hoverColor);

    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Column(
          children: [
            AppTappable(
              onTap: () {},
              borderRadius: BorderRadius.circular(16),
              child: Container(
                key: const Key('tap'),
                width: 100,
                height: 50,
                color: Colors.white,
              ),
            ),
            TabulrSurface(
              onTap: () {},
              child: const SizedBox(key: Key('card'), width: 100, height: 50),
            ),
          ],
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(700, 500));
    addTearDown(mouse.removePointer);

    BoxDecoration tint() =>
        tester
                .widget<DecoratedBox>(
                  find.descendant(
                    of: find.byType(AppTappable),
                    matching: find.byWidgetPredicate(
                      (w) =>
                          w is DecoratedBox &&
                          w.position == DecorationPosition.foreground,
                    ),
                  ),
                )
                .decoration
            as BoxDecoration;
    expect(tint().color, isNull);
    await mouse.moveTo(tester.getCenter(find.byKey(const Key('tap'))));
    await tester.pumpAndSettle();
    expect(tint().color, theme.hoverColor);
    expect(tint().borderRadius, BorderRadius.circular(16));

    await mouse.moveTo(tester.getCenter(find.byKey(const Key('card'))));
    await tester.pumpAndSettle();
    expect(tint().color, isNull);
    expect(
      Material.of(tester.element(find.byKey(const Key('card')))),
      paints..rect(color: theme.hoverColor),
    );
  });
}
