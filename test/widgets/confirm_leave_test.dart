import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/common/app_dialog.dart';

import '../helpers/preview_harness.dart';

void main() {
  setUpAll(loadPreviewFont);

  late Completer<bool> saving;
  bool? left;

  Future<void> ask(WidgetTester tester, {Size size = const Size(320, 640)}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    saving = Completer<bool>();
    left = null;
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('screen'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeService().getLightThemeData(AppTheme.githubDark),
          home: Scaffold(
            body: Builder(
              builder:
                  (context) => TextButton(
                    onPressed:
                        () async =>
                            left = await AppDialog.confirmLeave(
                              context: context,
                              message:
                                  'This timetable has changes you haven\'t saved.',
                              save: () => saving.future,
                            ),
                    child: const Text('Back'),
                  ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('leaves only once the save worked', (tester) async {
    await ask(tester);
    await choose(tester, 'Save and leave');
    expect(left, isNull, reason: 'still saving');
    saving.complete(true);
    await tester.pump();
    expect(left, isTrue);

    await ask(tester);
    await choose(tester, 'Save and leave');
    saving.complete(false);
    await tester.pump();
    expect(left, isFalse);
  });

  testWidgets('a slow save cannot close a page opened since', (tester) async {
    await ask(tester);
    await choose(tester, 'Save and leave');
    tester.state<NavigatorState>(find.byType(Navigator)).push(
      MaterialPageRoute<void>(builder: (_) => const Text('Elsewhere')),
    );
    await tester.pumpAndSettle();
    saving.complete(true);
    await tester.pump();
    expect(left, isFalse);
  });

  testWidgets('stay, tapping outside and leaving never save', (tester) async {
    await ask(tester);
    await choose(tester, 'Stay');
    expect(left, isFalse);

    await ask(tester);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(left, isFalse);

    await ask(tester);
    await choose(tester, 'Leave without saving');
    expect(left, isTrue);
  });

  for (final (name, size) in [
    ('phone', const Size(360, 640)),
    ('desktop', const Size(1100, 700)),
  ]) {
    testWidgets('confirm_leave_$name', (tester) async {
      await ask(tester, size: size);
      await capturePreview(
        tester,
        'confirm_leave_$name',
        boundaryFinder: find.byKey(const ValueKey('screen')),
      );
    });
  }

  testWidgets('a pop-up still closes after the page that opened it has gone', (tester) async {
    final page = ValueNotifier(true);
    addTearDown(page.dispose);
    Future<String?>? answer;
    await tester.pumpWidget(MaterialApp(
      home: ValueListenableBuilder(
        valueListenable: page,
        builder: (_, there, _) => there
            ? Builder(builder: (context) => TextButton(
                onPressed: () => answer = AppDialog.input(context: context, title: 'Name', initialValue: 'Plan A'),
                child: const Text('New')))
            : const SizedBox(),
      ),
    ));
    await tester.tap(find.text('New'));
    await tester.pumpAndSettle();
    page.value = false;
    await tester.pump();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(await answer, 'Plan A');
  });
}
