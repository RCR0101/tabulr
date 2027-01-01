import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/workspace_frame.dart';
import 'package:timetable_maker/widgets/workspace_navigation_scope.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    AppWorkspace which,
    double width, {
    bool collapsed = false,
    double text = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 900);
    addTearDown(tester.view.reset);
    final workspace = AppWorkspaces.of(which);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: WorkspaceFrame(
          workspace: workspace,
          workspaces: AppWorkspaces.all,
          entries: workspace.entries,
          selectedId: workspace.entries.first.id,
          onWorkspaceSelected: (_) {},
          onEntrySelected: (_) {},
          onSearch: () {},
          onTheme: () {},
          account: const SizedBox(width: 48, height: 48),
          collapsed: collapsed,
          onToggleCollapse: () {},
          child: const SizedBox(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('tabs sit beside the title, or under it when there is no room', (
    tester,
  ) async {
    await show(tester, AppWorkspace.timetables, 1440);
    final title = find.text('Timetables').last;
    final tab = find.text('Sample Timetables');
    expect(tester.getCenter(tab).dy, moreOrLessEquals(tester.getCenter(title).dy, epsilon: 2));
    expect(tester.getTopLeft(tab).dx, greaterThan(tester.getTopRight(title).dx));

    await show(tester, AppWorkspace.degree, 1000);
    expect(
      tester.getTopLeft(find.byType(WorkspaceTabs)).dy,
      greaterThan(tester.getBottomLeft(find.text('Degree').last).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('no area overflows or hides a tab it could have shown', (
    tester,
  ) async {
    for (final width in [820.0, 1000.0, 1280.0, 1440.0]) {
      for (final text in [1.0, 1.35, 2.0]) {
        for (final area in AppWorkspaces.all) {
          await show(tester, area.workspace, width, text: text);
          expect(tester.takeException(), isNull, reason: '${area.label} $width $text');
          final tabs = find.byType(WorkspaceTabs);
          if (tabs.evaluate().isEmpty) continue;
          final strip = tester.state<ScrollableState>(
            find.descendant(of: tabs, matching: find.byType(Scrollable)),
          );
          final besideTitle = tester.getTopLeft(tabs).dy < 20;
          if (besideTitle) {
            expect(strip.position.maxScrollExtent, 0, reason: '${area.label} $width $text');
          }
        }
      }
    }
  });

  testWidgets('the sidebar credit opens LinkedIn, and goes when it is narrow', (
    tester,
  ) async {
    final opened = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        opened.add((call.arguments as Map)['url'] as String);
        return true;
      },
    );
    await show(tester, AppWorkspace.timetables, 1440);
    expect(find.text('Created by'), findsOneWidget);
    await tester.tap(find.text('Aryan Dalmia'));
    expect(opened, ['https://linkedin.com/in/aryan-dalmia']);

    await show(tester, AppWorkspace.timetables, 1440, collapsed: true);
    expect(find.text('Aryan Dalmia').hitTestable(), findsNothing);
  });
}
