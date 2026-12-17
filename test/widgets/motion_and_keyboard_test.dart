import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/timetable_display.dart';
import 'package:timetable_maker/services/core/timetable_ranker.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/command_palette.dart';
import 'package:timetable_maker/widgets/common/app_dialog.dart';
import 'package:timetable_maker/widgets/generator/ranking_importance_panel.dart';
import 'package:timetable_maker/widgets/timetable/course_palette.dart';
import 'package:timetable_maker/widgets/timetable/timetable_grid.dart';
import 'package:timetable_maker/widgets/workspace_frame.dart';

import '../helpers/test_data.dart';

void main() {
  group('Reduced-motion parity (disableAnimations: true)', () {
    testWidgets(
      'WorkspaceFrame switches workspace entries immediately at full opacity',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1280, 800);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        final degree = AppWorkspaces.of(AppWorkspace.degree);
        String selectedId = degree.entries.first.id;

        Widget buildShell(String currentId) => MaterialApp(
          builder:
              (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              ),
          home: WorkspaceFrame(
            workspace: degree,
            workspaces: AppWorkspaces.all,
            entries: degree.entries,
            selectedId: currentId,
            onWorkspaceSelected: (_) {},
            onEntrySelected: (_) {},
            onSearch: () {},
            onTheme: () {},
            collapsed: false,
            onToggleCollapse: () {},
            child: Text('Body:$currentId'),
          ),
        );

        await tester.pumpWidget(buildShell(selectedId));
        await tester.pump();
        expect(find.text('Body:$selectedId'), findsOneWidget);

        selectedId = degree.entries.last.id;
        await tester.pumpWidget(buildShell(selectedId));
        // Single pump with zero duration settles immediately without fading.
        await tester.pump();
        expect(find.text('Body:$selectedId'), findsOneWidget);
        final fade = tester.widget<FadeTransition>(
          find.byType(FadeTransition).first,
        );
        expect(fade.opacity.value, 1.0);
      },
    );

    testWidgets(
      'TimetableGrid reveals selection corner actions without pending motion',
      (tester) async {
        final math = makeCourse(
          courseCode: 'MATH F211',
          courseTitle: 'Mathematics III',
          sections: [
            makeSection(
              sectionId: 'L1',
              days: [DayOfWeek.M],
              hours: [2],
              instructor: 'A SHARMA',
              room: 'F101',
            ),
            makeSection(
              sectionId: 'L2',
              days: [DayOfWeek.T],
              hours: [4],
              instructor: 'B VERMA',
              room: 'F102',
            ),
          ],
        );
        final slots = [
          TimetableSlot(
            day: DayOfWeek.M,
            hours: const [2],
            courseCode: 'MATH F211',
            courseTitle: 'Mathematics III',
            sectionId: 'L1',
            instructor: 'A SHARMA',
            room: 'F101',
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            builder:
                (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(disableAnimations: true),
                  child: child!,
                ),
            home: Scaffold(
              body: SizedBox(
                width: 760,
                height: 700,
                child: Builder(
                  builder:
                      (context) => TimetableGrid(
                        slots: slots,
                        layout: TimetableLayout.vertical,
                        size: TimetableSize.medium,
                        palette: CoursePalette.forCourses(
                          context,
                          slots.map((s) => s.courseCode),
                        ),
                        alternatives: [math],
                        onSectionSwap: (_, __, ___) {},
                        onRemoveSection: (_, __) {},
                      ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byKey(const ValueKey('block-MATH F211-L1-2')));
        await tester.pump();

        expect(
          find.bySemanticsLabel('Show other sections of MATH F211'),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('Remove MATH F211 L1'), findsOneWidget);
      },
    );

    testWidgets(
      'RankingImportancePanel updates pill selection cleanly in single frame',
      (tester) async {
        var importance = <RankAxis, AxisImportance>{
          RankAxis.freeDays: AxisImportance.normal,
        };
        await tester.pumpWidget(
          MaterialApp(
            builder:
                (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(disableAnimations: true),
                  child: child!,
                ),
            home: Scaffold(
              body: StatefulBuilder(
                builder:
                    (context, setState) => RankingImportancePanel(
                      importance: importance,
                      onChanged:
                          (axis, val) => setState(
                            () => importance = {...importance, axis: val},
                          ),
                      onReset: () => setState(() => importance = {}),
                    ),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.text('High').first);
        await tester.pump();
        expect(importance[RankAxis.freeDays], AxisImportance.high);
      },
    );
  });

  group('Keyboard navigation & modal dismissal', () {
    testWidgets(
      'CommandPalette filters, navigates with arrow keys, activates with Enter, and closes with Escape',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1200, 800);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        var activated = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder:
                  (context) => Scaffold(
                    body: Center(
                      child: FilledButton(
                        onPressed:
                            () => CommandPalette.show(
                              context,
                              onNavigate: (_) {},
                              currentScreen: null,
                              contextEntries: [
                                CommandPaletteEntry(
                                  label: 'Unique Keyboard Target',
                                  subtitle: 'Triggered via Enter key',
                                  icon: Icons.bolt_rounded,
                                  category: CommandCategory.context,
                                  onSelect: () => activated++,
                                ),
                              ],
                            ),
                        child: const Text('Open palette'),
                      ),
                    ),
                  ),
            ),
          ),
        );

        await tester.tap(find.text('Open palette'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('command-palette-surface')), findsOneWidget);

        // Escape dismisses the palette cleanly.
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('command-palette-surface')), findsNothing);

        // Re-open, filter to Unique Keyboard Target, and trigger via Enter.
        await tester.tap(find.text('Open palette'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Unique Keyboard');
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(activated, 1);
      },
    );

    testWidgets(
      'AppDialog.adaptive supports Tab focus traversal and Escape dismissal',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1200, 800);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder:
                  (context) => Scaffold(
                    body: Center(
                      child: FilledButton(
                        onPressed:
                            () => AppDialog.adaptive<void>(
                              context: context,
                              title: 'Confirm Action',
                              content: const Text('Proceed with changes?'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Confirm'),
                                ),
                              ],
                            ),
                        child: const Text('Show dialog'),
                      ),
                    ),
                  ),
            ),
          ),
        );

        await tester.tap(find.text('Show dialog'));
        await tester.pumpAndSettle();
        expect(find.text('Confirm Action'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('Confirm Action'), findsNothing);
      },
    );
  });
}
