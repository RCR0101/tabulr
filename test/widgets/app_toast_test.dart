import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';
import 'package:timetable_maker/widgets/common/app_toast.dart';

import '../helpers/preview_harness.dart';

void main() {
  setUpAll(loadPreviewFont);

  Future<void> page(WidgetTester tester, {Brightness brightness = Brightness.light, Key? key}) async {
    addTearDown(() {
      AppToast.dismiss();
      ToastService.presenter = null;
      ToastService.dismisser = null;
    });
    await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.light
          ? ThemeService().getLightThemeData(AppTheme.tabulr)
          : ThemeService().getDarkThemeData(AppTheme.tabulr),
      home: Builder(builder: (context) {
        WidgetsBinding.instance.addPostFrameCallback((_) => AppToast.init(context));
        return const Scaffold();
      }),
    )));
    await tester.pump();
  }

  testWidgets('each stays as long as it takes to read, and always leaves', (tester) async {
    await page(tester);
    ToastService.showSuccess('Semester saved');
    await tester.pumpAndSettle();
    expect(find.text('Semester saved'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pumpAndSettle();
    expect(find.text('Semester saved'), findsNothing);

    ToastService.showError('Could not save event. Try again.');
    await tester.pump(const Duration(seconds: 4));
    expect(find.textContaining('Could not save'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not save'), findsNothing);

    for (final type in ToastType.values) {
      for (final action in [true, false]) {
        expect(AppToast.durationFor('word ' * 200, type, hasAction: action),
            Duration(seconds: type == ToastType.warning && action ? 10 : 7));
      }
    }
  });

  testWidgets('of several at once the last one shows, for its own time', (tester) async {
    await page(tester);
    ToastService.showInfo('First');
    await tester.pump(const Duration(milliseconds: 50));
    ToastService.showInfo('Second');
    ToastService.showInfo('Third');
    await tester.pumpAndSettle();
    expect(find.text('Third'), findsOneWidget);
    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Third'), findsNothing);
  });

  testWidgets('it waits under a mouse, and a swipe or its button puts it away', (tester) async {
    await page(tester);
    var undone = 0;
    void removed() => ToastService.showInfo('Removed CS F211 L1', actionLabel: 'Undo', onAction: () => undone++);
    removed();
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.text('Removed CS F211 L1')));
    await tester.pump(const Duration(seconds: 20));
    expect(find.text('Removed CS F211 L1'), findsOneWidget);
    await mouse.moveTo(Offset.zero);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Removed CS F211 L1'), findsNothing);
    await mouse.removePointer();

    removed();
    await tester.pumpAndSettle();
    await tester.fling(find.text('Removed CS F211 L1'), const Offset(200, 0), 800);
    await tester.pumpAndSettle();
    expect(find.text('Removed CS F211 L1'), findsNothing);
    expect(undone, 0);

    removed();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(undone, 1);
    expect(find.text('Removed CS F211 L1'), findsNothing);
  });

  testWidgets('a new page after the old one closed still gets its messages', (tester) async {
    await page(tester);
    ToastService.showInfo('Old');
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await page(tester);
    ToastService.showInfo('New');
    await tester.pumpAndSettle();
    expect(find.text('New'), findsOneWidget);
    expect(find.text('Old'), findsNothing);
  });

  for (final (name, brightness) in previewBrightnesses) {
    testWidgets('looks - $name', (tester) async {
      usePreviewSurface(tester, const Size(780, 700));
      const key = ValueKey('p');
      await page(tester, brightness: brightness, key: key);
      for (final (kind, say) in [
        ('success', () => ToastService.showSuccess('Semester saved')),
        ('undo', () => ToastService.showInfo('Removed CS F211 L1', actionLabel: 'Undo', onAction: () {})),
        ('warning', () => ToastService.showWarning('Course data was updated: 5 sections in your timetable changed.', actionLabel: 'Show details', onAction: () {})),
        ('error', () => ToastService.showError('Could not save event. Try again.')),
      ]) {
        say();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await capturePreview(tester, 'toast_${kind}_$name', boundaryFinder: find.byKey(key));
      }
    });
  }

  testWidgets('one that would come back can be turned off for good', (tester) async {
    usePreviewSurface(tester, const Size(780, 700));
    const key = ValueKey('never');
    await page(tester, key: key);
    var never = 0, reviewed = 0;
    void say() => ToastService.showWarning(
      'This timetable has changes that weren’t saved, from today at 4:12 PM.',
      actionLabel: 'Review', onAction: () => reviewed++, onNever: () => never++);
    say();
    await tester.pumpAndSettle();
    await capturePreview(tester, 'toast_never', boundaryFinder: find.byKey(key));
    await tester.tap(find.text('Don’t show again'));
    await tester.pumpAndSettle();
    expect((never, reviewed), (1, 0));
    expect(find.textContaining('weren’t saved'), findsNothing);
    say();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    expect((never, reviewed), (1, 1));
    expect(tester.takeException(), isNull);
  });
}
