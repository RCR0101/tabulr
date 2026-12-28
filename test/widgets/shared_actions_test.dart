import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/design_constants.dart';
import 'package:timetable_maker/widgets/common/app_action_row.dart';
import 'package:timetable_maker/widgets/common/app_button_styles.dart';
import 'package:timetable_maker/widgets/common/app_notice_bar.dart';
import 'package:timetable_maker/widgets/common/tabulr_surface.dart';

import '../helpers/preview_harness.dart';

void main() {
  setUpAll(loadPreviewFont);

  testWidgets('nested row actions have separate keyboard and pointer targets', (
    tester,
  ) async {
    final actions = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TabulrSurface(
            child: AppActionRow(
              onTap: () => actions.add('open'),
              child: Row(
                children: [
                  const Expanded(child: Text('Mathematics')),
                  AppRemoveButton(
                    tooltip: 'Remove MATH F112',
                    onPressed: () => actions.add('remove'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Remove MATH F112'));
    expect(actions, ['remove']);
    await tester.tapAt(
      tester.getTopLeft(find.byType(AppActionRow)) + const Offset(24, 3),
    );
    expect(actions, ['remove', 'open']);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(actions, ['remove', 'open', 'open']);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(actions, ['remove', 'open', 'open', 'remove']);
  });

  for (final narrow in [false, true]) {
    testWidgets('notice choices remain usable with narrow layout $narrow', (
      tester,
    ) async {
      final actions = <String>[];
      usePreviewSurface(tester, Size(narrow ? 640 : 1800, 1100));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                textScaler: TextScaler.linear(narrow ? 1.8 : 1),
              ),
              child: AppNoticeBar(
                message: 'Check your choices with your academic advisor.',
                icon: Icons.info_outline,
                onDismiss: () => actions.add('once'),
                onDisable: () => actions.add('always'),
                atBottom: narrow,
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      for (final label in ['OK', "Don't show again"]) {
        final button = find.widgetWithText(TextButton, label);
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        await tester.tap(button);
        await tester.pumpAndSettle();
      }
      expect(actions, ['once', 'always']);
    });
  }

  for (final theme in [AppTheme.amoledDark, AppTheme.catppuccinDark]) {
    testWidgets('choice ink, selection and block geometry in ${theme.name}', (
      tester,
    ) async {
      var selected = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeService().getDarkThemeData(theme),
          home: Scaffold(
            body: StatefulBuilder(
              builder:
                  (_, update) => AppChoiceButton.dense(
                    label: 'Mon',
                    selected: selected,
                    onTap: () => update(() => selected = !selected),
                  ),
            ),
          ),
        ),
      );
      final choice = find.byType(AppChoiceButton);
      final context = tester.element(choice);
      final material = tester.widget<Material>(
        find.descendant(of: choice, matching: find.byType(Material)),
      );
      final tap = tester.widget<InkWell>(
        find.descendant(of: choice, matching: find.byType(InkWell)),
      );
      expect(
        (material.shape! as RoundedRectangleBorder).borderRadius,
        AppDesign.chipBorderRadius(context),
      );
      expect(tap.borderRadius, AppDesign.chipBorderRadius(context));
      expect(
        AppDesign.blockBorderRadius(context, height: 32).topLeft.x,
        lessThanOrEqualTo(6),
      );
      expect(
        AppDesign.blockBorderRadius(context, height: 80),
        AppDesign.blockBorderRadius(context),
      );
      await tester.tap(find.text('Mon'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<AppActionRow>(find.byType(AppActionRow)).selected,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
