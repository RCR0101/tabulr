import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/utils/design_constants.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/workspace_navigation_scope.dart';

/// Inside the shell the frame names the page, so the shared app bar must not
/// repeat it: "Timetables / My timetables / My timetables".
void main() {
  Future<void> pump(
    WidgetTester tester, {
    required bool mobile,
    required AppWorkspace workspace,
    String? title,
    Widget Function(BuildContext)? titleWidget,
  }) {
    final info = AppWorkspaces.of(workspace);
    return tester.pumpWidget(
      MaterialApp(
        home: WorkspaceNavigationScope(
          mobile: mobile,
          label: info.label,
          entries: info.entries,
          selectedId: info.entries.first.id,
          onEntrySelected: (_) {},
          onSearch: () {},
          tabVisibility: const AlwaysStoppedAnimation(1),
          child: Builder(
            builder:
                (context) => Scaffold(
                  appBar: AppDesign.appBar(
                    context,
                    title: title,
                    titleWidget: titleWidget?.call(context),
                  ),
                ),
          ),
        ),
      ),
    );
  }

  testWidgets('desktop: the page title goes, the header already says it', (
    tester,
  ) async {
    await pump(
      tester,
      mobile: false,
      workspace: AppWorkspace.timetables,
      title: 'Page title',
    );
    expect(find.text('Page title'), findsNothing);
  });

  testWidgets('phone with tabs: the workspace name replaces it', (
    tester,
  ) async {
    await pump(
      tester,
      mobile: true,
      workspace: AppWorkspace.help,
      titleWidget:
          (context) => AppDesign.iconTitle(
            context,
            icon: Icons.help_outline,
            title: 'Page title',
          ),
    );
    expect(find.text('Page title'), findsNothing);
    expect(find.text('Help & support'), findsOneWidget);
  });

  testWidgets('phone without tabs: the page keeps its own name', (
    tester,
  ) async {
    await pump(
      tester,
      mobile: true,
      workspace: AppWorkspace.admin,
      title: 'Exam Seating',
    );
    expect(find.text('Exam Seating'), findsOneWidget);
  });

  testWidgets('a custom title widget is a control and stays', (tester) async {
    await pump(
      tester,
      mobile: true,
      workspace: AppWorkspace.degree,
      titleWidget: (_) => const Text('Semester 2-1 ▾'),
    );
    expect(find.text('Semester 2-1 ▾'), findsOneWidget);
  });
}
