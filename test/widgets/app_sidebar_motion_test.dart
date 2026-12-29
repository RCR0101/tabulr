import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/tutorial_service.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/workspace_frame.dart';

void main() {
  // The short one is a small laptop, where the sidebar only just doesn't fit.
  for (final height in [900.0, 600.0]) {
  testWidgets(
    'desktop sidebar animates between expanded and collapsed widths, $height tall',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(1400, height);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      var collapsed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              final workspace = AppWorkspaces.of(AppWorkspace.calendar);
              return WorkspaceFrame(
                workspace: workspace,
                workspaces: AppWorkspaces.all,
                entries: workspace.entries,
                selectedId: workspace.entries.first.id,
                onWorkspaceSelected: (_) {},
                onEntrySelected: (_) {},
                onSearch: () {},
                onTheme: () {},
                collapsed: collapsed,
                onToggleCollapse: () => setState(() => collapsed = !collapsed),
                child: const SizedBox(),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Collapse sidebar'));
      await tester.pump();

      final sidebar = find.byKey(TutorialKeys.sidebarNav);
      final icon = find.descendant(of: sidebar, matching: find.byIcon(Icons.palette_outlined));
      final at = tester.getTopLeft(icon).dx;
      expect(tester.getSize(sidebar).width, 232);
      await tester.tap(find.text('Collapse sidebar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final midpoint = tester.getSize(sidebar).width;
      expect(midpoint, greaterThan(76));
      expect(midpoint, lessThan(232));
      expect(tester.getTopLeft(icon).dx, at, reason: 'icons stay put');
      expect(tester.takeException(), isNull, reason: 'half way');
      await tester.pumpAndSettle();
      expect(tester.getSize(sidebar).width, 76);
      expect(tester.getTopLeft(icon).dx, at);
      expect(tester.getCenter(icon).dx, moreOrLessEquals(37.5, epsilon: 1));
      await tester.tap(find.byTooltip('Expand sidebar'));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();
      expect(tester.getSize(sidebar).width, 232);
      expect(tester.takeException(), isNull);
    },
  );
  }
}
