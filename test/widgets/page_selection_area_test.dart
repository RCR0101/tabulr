import 'dart:async' show runZonedGuarded;
import 'dart:math' show Random;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/page_selection_area.dart';

class _Kept extends StatefulWidget {
  const _Kept(this.text);
  final String text;
  @override
  State<_Kept> createState() => _KeptState();
}

class _KeptState extends State<_Kept> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return SizedBox(height: 50, child: Text(widget.text));
  }
}

Future<void> _selectAll(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

/// Text that leaves as its selection is cleared, as a list's does once the text
/// it held has gone.
class _Leaving extends StaticSelectionContainerDelegate {
  bool gone = false;
  @override
  SelectionGeometry getSelectionGeometry() =>
      gone ? const SelectionGeometry(status: SelectionStatus.none, hasContent: false) : super.getSelectionGeometry();
  @override
  SelectionResult handleClearSelection(ClearSelectionEvent event) {
    gone = true;
    return super.handleClearSelection(event);
  }
}

void main() {
  Future<Object?> clearWhileLeaving(WidgetTester tester, Widget Function(Widget) area) async {
    final leaving = _Leaving();
    addTearDown(leaving.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: area(ListView(children: [
      SelectionContainer(delegate: leaving, child: const SizedBox(height: 50, child: Text('CS F211'))),
      const SizedBox(height: 50, child: Text('CS F212')),
      const SizedBox(height: 50, child: Text('CS F213')),
    ])))));
    await tester.pump();
    Object? error;
    try {
      tester.state<SelectableRegionState>(find.byType(SelectableRegion)).clearSelection();
    } catch (e) {
      error = e;
    }
    await tester.pump();
    return error;
  }

  testWidgets('Flutter still crashes on clearing text that has gone', (tester) async {
    expect(await clearWhileLeaving(tester, (child) => SelectionArea(child: child)), isA<ConcurrentModificationError>());
  });

  testWidgets('clearing text that has gone works', (tester) async {
    expect(await clearWhileLeaving(tester, (child) => PageSelectionArea(child: child)), isNull);
  });

  Future<Object?> selectAnotherWhileLeaving(WidgetTester tester, Widget Function(Widget) area) async {
    final leaving = _Leaving();
    addTearDown(leaving.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: area(Row(children: [
      Expanded(child: ListView(children: [
        SelectionContainer(delegate: leaving, child: const SizedBox(height: 50, child: Text('CS F211'))),
        const SizedBox(height: 50, child: Text('CS F212')),
      ])),
      Expanded(child: ListView(children: const [Text('MATH')])),
    ])))));
    await tester.pump();
    Object? error;
    try {
      (tester.state(find.byType(SelectionContainer).first) as Selectable).dispatchSelectionEvent(
        SelectWordSelectionEvent(globalPosition: tester.getCenter(find.text('MATH'))),
      );
    } catch (e) {
      error = e;
    }
    await tester.pump();
    return error;
  }

  testWidgets('Flutter still crashes on selecting in another list', (tester) async {
    expect(await selectAnotherWhileLeaving(tester, (child) => SelectionArea(child: child)), isA<ConcurrentModificationError>());
  });

  testWidgets('selecting in another list works', (tester) async {
    expect(await selectAnotherWhileLeaving(tester, (child) => PageSelectionArea(child: child)), isNull);
  });

  // Clicks, and text that comes and goes in lists within lists, the same
  // each run. Live, this was a click in the catalog and then new results.
  Future<Set<Type>> changingPages(WidgetTester tester, Widget Function(Widget) area, Iterable<int> seeds) async {
    Widget item(Random shape, Random text, int depth) => switch (shape.nextInt(depth > 3 ? 2 : 7)) {
          0 || 1 => switch (text.nextInt(6)) { 0 => const Text(''), 1 => const SizedBox(width: 30, height: 20), _ => const Text('CS F211 some words') },
          2 || 3 || 4 => SizedBox(height: 40, width: 150, child: ListView(
              scrollDirection: Axis.horizontal,
              children: [for (var n = shape.nextInt(4); n > 0; n--) item(shape, text, depth + 1)])),
          5 => SizedBox(height: 90, width: 150, child: ListView(children: [for (var n = shape.nextInt(6); n > 0; n--) item(shape, text, depth + 1)])),
          _ => Wrap(children: [for (var n = shape.nextInt(3); n > 0; n--) item(shape, text, depth + 1)]),
        };
    final errors = <Type>{};
    final report = FlutterError.onError;
    for (final seed in seeds) {
      final random = Random(seed);
      Widget page() {
        final shape = Random(seed);
        return MaterialApp(home: Scaffold(body: area(Row(children: [
          for (var i = 0; i < 2; i++) SizedBox(width: 60, child: Text(random.nextBool() ? 'Loading' : '')),
          for (var i = 0; i < 2; i++) Expanded(child: ListView(children: [for (var n = shape.nextInt(8); n > 0; n--) item(shape, random, 1)])),
        ]))));
      }

      FlutterError.onError = (details) {
        errors.add(details.exception.runtimeType);
        report!(details);
      };
      // Flutter does part of this in microtasks, whose errors only a zone sees.
      Future<void> collect(Future<void> Function() act) async {
        await runZonedGuarded(() async {
          try {
            await act();
            await tester.pump(const Duration(milliseconds: 400));
          } on Error catch (e) {
            errors.add(e.runtimeType);
          }
        }, (e, _) => errors.add(e.runtimeType));
        tester.takeException();
      }

      await collect(() => tester.pumpWidget(page()));
      for (var i = 0; i < 3; i++) {
        final at = Offset(random.nextDouble() * 780, random.nextDouble() * 300);
        await collect(() => tester.tapAt(at, kind: PointerDeviceKind.mouse));
        await collect(() => tester.pumpWidget(page()));
      }
      await collect(() => tester.pumpWidget(const SizedBox()));
    }
    FlutterError.onError = report;
    return errors;
  }

  testWidgets('Flutter still crashes when text changes after a click', (tester) async {
    expect(await changingPages(tester, (child) => SelectionArea(child: child), [0]), contains(ConcurrentModificationError));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('text can change after a click', (tester) async {
    expect(await changingPages(tester, (child) => PageSelectionArea(child: child), Iterable.generate(120)),
      isNot(contains(ConcurrentModificationError)));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  final list = ListView(children: [
    const _Kept('first'),
    for (var i = 0; i < 80; i++) SizedBox(height: 50, child: Text('Row $i')),
  ]);

  Future<void> scrolledSelectAll(WidgetTester tester, Widget area) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: area)));
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(30, 100), kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(seconds: 1));
    await _selectAll(tester);
  }

  // When this starts failing, Flutter has fixed it and the guard can go.
  testWidgets('Flutter still crashes on select all', (tester) async {
    await scrolledSelectAll(tester, SelectionArea(child: list));
    expect(tester.takeException(), isA<TypeError>());
  });

  testWidgets('select all works with text scrolled away', (tester) async {
    await scrolledSelectAll(tester, PageSelectionArea(child: list));
    expect(tester.takeException(), isNull);
  });

  testWidgets('select all in a text field still selects its text', (tester) async {
    final text = TextEditingController(text: 'CS F211');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: PageSelectionArea(child: TextField(controller: text, autofocus: true))),
    ));
    await tester.pump();
    await _selectAll(tester);
    expect(text.selection, const TextSelection(baseOffset: 0, extentOffset: 7));
  });
}
