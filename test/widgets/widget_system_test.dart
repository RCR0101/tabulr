import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/common/app_button.dart';
import 'package:timetable_maker/widgets/common/app_dialog.dart';
import 'package:timetable_maker/widgets/common/app_notice.dart';
import 'package:timetable_maker/widgets/common/app_search_field.dart';
import 'package:timetable_maker/widgets/common/app_sort_button.dart';
import 'package:timetable_maker/widgets/common/section_header.dart';
import 'package:timetable_maker/widgets/common/tabulr_surface.dart';
import '../helpers/preview_harness.dart';

enum _Order { code, count }

void main() {
  setUpAll(loadPreviewFont);
  for (final phone in [true, false]) {
    final size = phone ? 'phone' : 'desktop';
    testWidgets('shared controls and scrollable workspace on $size', (
      tester,
    ) async {
      usePreviewSurface(
        tester,
        phone ? const Size(640, 1740) : const Size(1640, 1420),
      );
      final changes = <_Order>[];
      final theme =
          phone
              ? ThemeService().getDarkThemeData(AppTheme.catppuccinDark)
              : ThemeService().getLightThemeData(AppTheme.amoledDark);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          builder:
              (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(phone ? 1.4 : 1),
                  disableAnimations: phone,
                ),
                child: child!,
              ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeader.page(
                    'Academic Drives',
                    subtitle: 'Papers and solutions for your courses',
                  ),
                  const AppSearchField(hint: 'Search courses'),
                  SectionHeader.group(
                    'Your courses',
                    caption: '12 courses',
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    trailing: AppSortButton<_Order>(
                      title: 'Sort courses',
                      value: _Order.code,
                      labels: const {
                        _Order.code: 'Course code',
                        _Order.count: 'Most papers',
                      },
                      onChanged: changes.add,
                    ),
                  ),
                  const TabulrSurface(
                    padding: EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SectionHeader(
                          title: 'Mathematics',
                          icon: Icons.book_outlined,
                        ),
                        AppNotice.inline(
                          'Two papers are missing.',
                          tone: NoticeTone.warning,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const AppNotice('Downloads keep the original folders.'),
                  const SizedBox(height: 12),
                  const AppNotice(
                    'Saved for offline use.',
                    tone: NoticeTone.success,
                  ),
                  const SizedBox(height: 12),
                  AppNotice(
                    'One link expired.',
                    tone: NoticeTone.error,
                    action: IconButton(
                      tooltip: 'Dismiss',
                      onPressed: () {},
                      icon: const Icon(Icons.close),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final variant in AppButtonVariant.values)
                        AppButton(
                          label: switch (variant) {
                            AppButtonVariant.primary => 'Download',
                            AppButtonVariant.secondary => 'Preview',
                            AppButtonVariant.ghost => 'Cancel',
                            AppButtonVariant.danger => 'Remove',
                          },
                          variant: variant,
                          onTap: () {},
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (Platform.environment['PREVIEW'] == '1') {
        await capturePreview(tester, 'widget_system_$size');
      }
      final title = tester.getRect(find.textContaining('Your courses'));
      final action = tester.getRect(find.text('Course code'));
      expect(action.top >= title.bottom, phone);
      await tester.tap(find.text('Course code'));
      await tester.pumpAndSettle();
      expect(find.byType(phone ? BottomSheet : Dialog), findsOneWidget);
      await tester.tap(find.text('Most papers'));
      await tester.pumpAndSettle();
      expect(changes, [_Order.count]);
      final context = tester.element(find.byType(AppSearchField));
      AppDialog.panel<void>(
        context: context,
        title: 'Overview',
        maxWidth: 560,
        maxHeight: 500,
        builder:
            (_) => ListView.builder(
              itemCount: 60,
              itemBuilder: (_, i) => ListTile(title: Text('Course $i')),
            ),
      );
      await tester.pumpAndSettle();
      final before = tester.getTopLeft(find.text('Overview'));
      await tester.drag(find.byType(ListView), const Offset(0, -430));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Overview')), before);
      expect(find.text('Course 0'), findsNothing);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Overview'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'a transient search clears and the caller keeps its own controller',
    (tester) async {
      final changes = <String>[];
      final external = TextEditingController(text: 'Initial');
      addTearDown(external.dispose);
      Widget field(TextEditingController? controller) => MaterialApp(
        home: Scaffold(
          body: AppSearchField(
            controller: controller,
            onChanged: changes.add,
            dense: true,
          ),
        ),
      );
      await tester.pumpWidget(field(external));
      await tester.pumpWidget(field(null));
      expect(find.text('Initial'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear'));
      await tester.pump();
      expect(changes, ['']);
      expect(external.text, 'Initial');
      await tester.enterText(find.byType(TextField), 'Goa');
      await tester.pumpWidget(field(external));
      expect(find.text('Initial'), findsOneWidget);
    },
  );

  testWidgets(
    'keyboard activates a button once and a busy button retains its accessible name',
    (tester) async {
      int calls = 0;
      Widget button(bool busy) => MaterialApp(
        home: Scaffold(
          body: AppButton(label: 'Save', isLoading: busy, onTap: () => calls++),
        ),
      );
      await tester.pumpWidget(button(false));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(calls, 1);
      await tester.pumpWidget(button(true));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.bySemanticsLabel('Save'), findsOneWidget);
      await tester.tap(find.byType(AppButton));
      expect(calls, 1);
    },
  );
}
