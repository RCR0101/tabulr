import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/theme_selector_widget.dart';

import '../helpers/preview_harness.dart';

void main() {
  setUpAll(loadPreviewFont);

  for (final (mode, brightness) in previewBrightnesses) {
    testWidgets('all appearance cards in $mode', (tester) async {
      usePreviewSurface(tester, const Size(2112, 2368));
      final themes = [AppTheme.tabulr, ...AppTheme.values.where((t) => t != AppTheme.tabulr)];
      ThemeData data(AppTheme theme) => brightness == Brightness.dark
          ? ThemeService().getDarkThemeData(theme)
          : ThemeService().getLightThemeData(theme);

      const key = ValueKey('palettes');
      await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: data(AppTheme.tabulr),
        home: Scaffold(body: GridView.count(
          padding: const EdgeInsets.all(32),
          crossAxisCount: 3,
          mainAxisSpacing: 16,
          crossAxisSpacing: 16,
          mainAxisExtent: 172,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('TABULR    /    APPEARANCE', style: data(AppTheme.tabulr).textTheme.labelLarge),
                const SizedBox(height: 12),
                Text(brightness == Brightness.dark ? 'Dark themes' : 'Light themes',
                    style: data(AppTheme.tabulr).textTheme.headlineLarge),
              ],
            ),
            for (final theme in themes)
              ThemePreviewCard(
                theme: theme,
                themeData: data(theme),
                effectiveBrightness: brightness,
                isSelected: theme == AppTheme.tabulr,
                onTap: () {},
              ),
          ],
        )),
      )));
      await tester.pumpAndSettle();
      expect(find.byType(ThemePreviewCard), findsNWidgets(AppTheme.values.length));
      await capturePreview(tester, 'palettes_$mode', boundaryFinder: find.byKey(key));
    });
  }
}
